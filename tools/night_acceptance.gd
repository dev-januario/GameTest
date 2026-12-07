extends SceneTree
## MEDIÇÃO DE ACEITAÇÃO (antes/depois) da iluminação noturna.
##
## Reporta, para um conjunto fixo de vistas e condições:
##   • luminância média do CHÃO (0..1 do frame final);
##   • luminância do chão LONGE de postes (ponto a >14 m de qualquer luminária);
##   • luminância do chão DENTRO de uma poça de poste;
##   • serrilha/faixas (2ª derivada do perfil de linhas, normalizada);
##   • contagem de luzes acesas e de luzes com sombra.
##
## Uso:
##   godot --path . --script tools/night_acceptance.gd -- --out=/tmp/na_before
##
## Gera também PNGs de cada vista para inspeção.

var _out: String = "/tmp/na"
var _main: Node
var _world: ScenarioWorld
var _lights: ScenarioLights
var _cam: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)

	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 2400:
		await process_frame
		guard += 1
		_world = _main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null and _world.atmosphere != null:
			break
	if _world == null:
		printerr("[NA] mundo não pronto")
		quit(1)
		return
	var loading := _main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	_world.day_night.auto_advance = false
	_world.atmosphere.set_manual(true)
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)
	_lights = _world.get_node_or_null("ScenarioLights") as ScenarioLights

	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
		var pcam := _find_cam(player)
		if pcam != null:
			pcam.current = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_cam.far = 300.0
	_main.add_child(_cam)

	# Vistas fixas: (posição, alvo, rótulo).
	var views := [
		{"p": Vector3(1.5, 1.6, 13.0), "l": Vector3(1.5, 0.85, -22.0), "t": "cruzamento_norte"},
		{"p": Vector3(0.0, 1.6, 30.0), "l": Vector3(0.0, 0.8, -30.0), "t": "rua_ao_cruzamento"},
		{"p": Vector3(24.0, 1.6, 8.5), "l": Vector3(48.0, 1.2, 8.5), "t": "avenida_leste"},
		{"p": Vector3(-24.0, 1.6, -8.5), "l": Vector3(-48.0, 1.2, -8.5), "t": "avenida_oeste"},
		{"p": Vector3(2.0, 1.6, 34.0), "l": Vector3(2.0, 1.2, 44.0), "t": "rua_sul"},
	]
	var conditions := [
		{"h": 19.0, "w": "clear", "phase": 0.5, "t": "crepusculo_cheia"},
		{"h": 21.0, "w": "night_clear", "phase": 0.5, "t": "21h_cheia"},
		{"h": 21.0, "w": "night_clear", "phase": 0.0, "t": "21h_nova"},
		{"h": 0.0, "w": "night_clear", "phase": CelestialSystem.CRESCENT_PHASE, "t": "00h_crescente"},
		{"h": 5.0, "w": "night_clear", "phase": 0.5, "t": "05h_cheia"},
		{"h": 21.0, "w": "night_rain", "phase": 0.5, "t": "21h_chuva"},
	]
	for cond in conditions:
		_world.day_night.set_hour(float(cond["h"]))
		_world.atmosphere.set_weather(String(cond["w"]), true)
		_world.atmosphere.set_moon_phase(float(cond["phase"]))
		for i in 24:
			_cam.make_current()
			await process_frame
		var total := 0.0
		var far := 0.0
		var far_n := 0
		var pool := 0.0
		var pool_n := 0
		var band := 0.0
		for v in views:
			_cam.global_position = v["p"]
			_cam.look_at(v["l"], Vector3.UP)
			for i in 10:
				_cam.make_current()
				await process_frame
			_cam.make_current()
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [_out, String(cond["t"]), String(v["t"])])
			var r := _sample(img, v["p"], v["l"])
			total += r["mean"]
			band += r["band"]
			far += r["far"]
			far_n += r["far_n"]
			pool += r["pool"]
			pool_n += r["pool_n"]
		var n := float(views.size())
		var lit := 0
		var shadowed := 0
		for l in _lights._lights:
			if l.visible and l.light_energy > 0.01:
				lit += 1
			if l.shadow_enabled:
				shadowed += 1
		print("[NA] %-18s luma_chao=%.4f  longe_poste=%.4f  na_poca=%.4f  faixas=%.4f  luzes=%d sombras=%d" % [
			String(cond["t"]), total / n, far / float(maxi(far_n, 1)),
			pool / float(maxi(pool_n, 1)), band / n, lit, shadowed])
	print("[NA] done -> ", _out)
	quit(0)


## Amostra o chão em pixels: média da região central-baixa, luminância em
## pontos longe/perto de postes (por unproject) e energia de faixas.
func _sample(img: Image, cam_pos: Vector3, look: Vector3) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	# Região central-baixa (chão).
	var lum := 0.0
	var n := 0
	for y in range(int(h * 0.52), int(h * 0.95), 3):
		for x in range(int(w * 0.30), int(w * 0.70), 3):
			var c := img.get_pixel(x, y)
			lum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	var mean := lum / float(maxi(n, 1))
	# Faixas: 2ª derivada do perfil de linhas.
	var prof: Array[float] = []
	for y in range(int(h * 0.45), int(h * 0.95)):
		var s := 0.0
		var m := 0
		for x in range(int(w * 0.30), int(w * 0.70), 2):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			m += 1
		prof.append(s / float(m))
	var b := 0.0
	for i in range(1, prof.size() - 1):
		b += absf(prof[i - 1] - 2.0 * prof[i] + prof[i + 1])
	b /= float(maxi(prof.size() - 2, 1))
	# Pontos de chão amostrados ao longo do raio de visão.
	var far_acc := 0.0
	var far_n := 0
	var pool_acc := 0.0
	var pool_n := 0
	var dir := (look - cam_pos).normalized()
	for d in range(4, 46, 2):
		var p := cam_pos + dir * float(d)
		p.y = 0.03
		# Distância ao poste mais próximo (só luminárias reais).
		var best := 1e9
		for head in _lights._heads:
			best = minf(best, Vector2(p.x - head.x, p.z - head.z).length())
		var sp := _cam.unproject_position(p)
		if sp.x < 0 or sp.y < 0 or sp.x >= w - 1 or sp.y >= h - 1:
			continue
		var c := img.get_pixel(int(sp.x), int(sp.y))
		var v := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
		if best > 14.0:
			far_acc += v
			far_n += 1
		elif best < 6.0:
			pool_acc += v
			pool_n += 1
	return {"mean": mean, "band": b, "far": far_acc, "far_n": far_n,
		"pool": pool_acc, "pool_n": pool_n}


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null