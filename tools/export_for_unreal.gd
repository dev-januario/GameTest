extends SceneTree
## Asset bakery — exporta os ativos REUTILIZÁVEIS do projeto Godot para a
## migração Unreal Engine 5.7.
##
## Uso:
##   godot --headless --path . --script tools/export_for_unreal.gd -- \
##          --out=../GameTest-UE/RawAssets
##
## Produz, de forma determinística e somente-leitura sobre o projeto Godot:
##   1. textures/*.png   — texturas procedurais de TextureFactory (asfalto,
##                         calçada, grama, areia, telha, concreto, madeira,
##                         folhagem, tecido, pele, metal) em resolução nativa.
##   2. moon/*.png       — texturas NASA LRO da Lua (copiadas, não regeradas).
##   3. geometry/scenario.glb — geometria MESCLADA do bairro (avenida, rua,
##                         calçadas, lotes, casas, edifícios) para referência
##                         de escala/paridade no UE (não é a implementação
##                         final — a reconstrução no UE é nativa).
##   4. config/*.json    — TODOS os valores exportados dos .tres (movimento,
##                         câmera, tempo, atmosfera, cidade) como fonte única
##                         de verdade para os DataAssets do UE.
##   5. manifest.json    — inventário do que foi exportado + contagens, para
##                         que a paridade seja verificável.
##
## Nada aqui escreve dentro de res://.

var _out: String = "../GameTest-UE/RawAssets"
var _manifest: Dictionary = {
	"generated_by": "tools/export_for_unreal.gd",
	"godot_version": Engine.get_version_info().get("string", "?"),
	"textures": {},
	"moon": {},
	"geometry": {},
	"config": {},
	"errors": [],
}


func _initialize() -> void:
	# `_initialize` não pode aguardar corrotinas: o trabalho pesado (geometria
	# precisa de frames) roda num método adiado que pode usar `await`.
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")

	var base := ProjectSettings.globalize_path("res://")
	var out_abs := base.path_join(_out).simplify_path()
	_out = out_abs

	for sub in ["textures", "moon", "geometry", "config"]:
		DirAccess.make_dir_recursive_absolute(_out.path_join(sub))

	_export_textures()
	_export_moon()
	await _export_geometry()
	_export_configs()

	_write_json(_out.path_join("manifest.json"), _manifest)

	print("\n=== EXPORTAÇÃO CONCLUÍDA ===")
	print("destino: ", _out)
	print("texturas: ", _manifest["textures"].size())
	print("lua:      ", _manifest["moon"].size())
	print("configs:  ", _manifest["config"].size())
	print("erros:    ", _manifest["errors"].size())
	for e in _manifest["errors"]:
		print("  [ERRO] ", e)
	quit(0 if _manifest["errors"].is_empty() else 1)


# ---------------------------------------------------------------- Texturas --

func _export_textures() -> void:
	# Mapa nome → Callable estático da TextureFactory.
	var jobs := {
		"asphalt": TextureFactory.asphalt,
		"sidewalk": TextureFactory.sidewalk,
		"grass": TextureFactory.grass,
		"sand": TextureFactory.sand,
		"roof_tile": TextureFactory.roof_tile,
		"concrete": TextureFactory.concrete,
		"wood": TextureFactory.wood,
		"foliage": TextureFactory.foliage,
		"fabric": TextureFactory.fabric,
		"skin": TextureFactory.skin,
		"metal": TextureFactory.metal,
	}
	for tex_name in jobs:
		var callable: Callable = jobs[tex_name]
		var tex: Texture2D = callable.call()
		if tex == null:
			_manifest["errors"].append("textura nula: " + tex_name)
			continue
		var img: Image = tex.get_image()
		if img == null:
			_manifest["errors"].append("imagem nula: " + tex_name)
			continue
		var rel := "textures/%s.png" % tex_name
		var err := img.save_png(_out.path_join(rel))
		if err != OK:
			_manifest["errors"].append("falha ao salvar %s (err %d)" % [tex_name, err])
			continue
		_manifest["textures"][tex_name] = {
			"file": rel,
			"width": img.get_width(),
			"height": img.get_height(),
			"format": img.get_format(),
			"bytes": FileAccess.get_file_as_bytes(_out.path_join(rel)).size(),
		}


# --------------------------------------------------------------------- Lua --

func _export_moon() -> void:
	var sources := {
		"moon_albedo": "res://resources/moon/moon_albedo.png",
		"moon_albedo_2k": "res://resources/moon/moon_albedo_2k.png",
		"moon_height": "res://resources/moon/moon_height.png",
		"moon_height_2k": "res://resources/moon/moon_height_2k.png",
	}
	for key in sources:
		var src: String = sources[key]
		if not FileAccess.file_exists(src):
			_manifest["errors"].append("lua ausente: " + src)
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(src))
		if img == null:
			_manifest["errors"].append("lua ilegível: " + src)
			continue
		var rel := "moon/%s.png" % key
		var err := img.save_png(_out.path_join(rel))
		if err != OK:
			_manifest["errors"].append("falha ao salvar lua %s (err %d)" % [key, err])
			continue
		_manifest["moon"][key] = {
			"file": rel,
			"width": img.get_width(),
			"height": img.get_height(),
		}


# ---------------------------------------------------------------- Geometria --

func _export_geometry() -> void:
	var main_scene: PackedScene = load("res://scenes/main/Main.tscn")
	if main_scene == null:
		_manifest["errors"].append("Main.tscn não carregou")
		return
	var main: Node = main_scene.instantiate()
	root.add_child(main)
	# Deixa o cenário gerar (builder é síncrono no _ready, mas damos folga).
	for i in 4:
		await process_frame

	var scenario: Node = main.get_node_or_null("World/ScenarioWorld")
	if scenario == null:
		scenario = main.get_node_or_null("World/CityWorld")
	if scenario == null:
		_manifest["errors"].append("ScenarioWorld não encontrado em Main")
		main.queue_free()
		return

	# Exclui o jogador/HUD: exportamos apenas o cenário estático.
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(scenario, state)
	if err != OK:
		_manifest["errors"].append("append_from_scene falhou (err %d)" % err)
		main.queue_free()
		return
	var rel := "geometry/scenario.glb"
	var werr := doc.write_to_filesystem(state, _out.path_join(rel))
	if werr != OK:
		_manifest["errors"].append("write glb falhou (err %d)" % werr)
	else:
		_manifest["geometry"]["scenario"] = {
			"file": rel,
			"bytes": FileAccess.get_file_as_bytes(_out.path_join(rel)).size(),
			"source": "World/ScenarioWorld (malha mesclada por material)",
			"note": "referência de escala/paridade; a reconstrução no UE é nativa",
		}

	# Contagem de nós de desenho para o registro de paridade.
	var mesh_count := 0
	var tri_count := 0
	var stack: Array[Node] = [scenario]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			mesh_count += 1
			var m: Mesh = (n as MeshInstance3D).mesh
			if m != null:
				for s in m.get_surface_count():
					var arr := m.surface_get_arrays(s)
					var idx = arr[Mesh.ARRAY_INDEX]
					if idx != null:
						tri_count += int(idx.size()) / 3
					else:
						var v = arr[Mesh.ARRAY_VERTEX]
						if v != null:
							tri_count += int(v.size()) / 3
	_manifest["geometry"]["stats"] = {"mesh_instances": mesh_count, "triangles": tri_count}
	main.queue_free()


# ------------------------------------------------------------------ Configs --

func _export_configs() -> void:
	var tres := {
		"movement_config": "res://resources/movement_config.tres",
		"camera_profiles": "res://resources/camera_profiles.tres",
		"time_config": "res://resources/time_config.tres",
		"atmosphere_config": "res://resources/atmosphere_config.tres",
		"city_config": "res://resources/city/city_config.tres",
	}
	for key in tres:
		var path: String = tres[key]
		if not ResourceLoader.exists(path):
			_manifest["errors"].append("config ausente: " + path)
			continue
		var res: Resource = load(path)
		if res == null:
			_manifest["errors"].append("config ilegível: " + path)
			continue
		var data := _dump_resource(res)
		var rel := "config/%s.json" % key
		_write_json(_out.path_join(rel), data)
		_manifest["config"][key] = {"file": rel, "properties": data.size()}

	# Catálogo de clima (dicionário estático, não é Resource).
	var weather := WeatherTypes.presets()
	var wrel := "config/weather_presets.json"
	_write_json(_out.path_join(wrel), _to_plain(weather))
	_manifest["config"]["weather_presets"] = {
		"file": wrel,
		"properties": weather.size(),
	}


## Serializa as propriedades exportadas de um Resource, resolvendo sub-recursos
## (ex.: CameraProfileSet → CameraProfile) recursivamente.
func _dump_resource(res: Resource, depth: int = 0) -> Dictionary:
	var out := {}
	for prop in res.get_property_list():
		if not (prop["usage"] & PROPERTY_USAGE_STORAGE):
			continue
		if prop["type"] == TYPE_NIL:
			continue
		var name: String = prop["name"]
		if name.begins_with("resource_") or name == "script":
			continue
		var value = res.get(name)
		if value is Resource and depth < 4:
			out[name] = _dump_resource(value, depth + 1)
		else:
			out[name] = _to_plain(value)
	return out


func _to_plain(value):
	match typeof(value):
		TYPE_COLOR:
			var c: Color = value
			return {"r": c.r, "g": c.g, "b": c.b, "a": c.a}
		TYPE_VECTOR2:
			var v2: Vector2 = value
			return {"x": v2.x, "y": v2.y}
		TYPE_VECTOR3:
			var v3: Vector3 = value
			return {"x": v3.x, "y": v3.y, "z": v3.z}
		TYPE_DICTIONARY:
			var d := {}
			for k in value:
				d[str(k)] = _to_plain(value[k])
			return d
		TYPE_ARRAY:
			var a := []
			for item in value:
				a.append(_to_plain(item))
			return a
		TYPE_OBJECT:
			return "<object:%s>" % (value.get_class() if value != null else "null")
		_:
			return value


func _write_json(path: String, data) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_manifest["errors"].append("não pude escrever " + path)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()