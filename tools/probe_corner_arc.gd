extends SceneTree
## Sonda de continuidade do ARCO da esquina (tarefas 2.1, 2.2 e 2.4).
##
## Amostra pontos ENTRE as estacoes do arco (nao so nas estacoes) em duas faixas
## e verifica o contrato de continuidade:
##
##  1. INTERIOR do concreto (pano de sarjeta, face, chanfro, topo): o topo TEM
##     de ser `curb`. Se a secao fosse recalculada por segmento, a cunha aberta
##     entre segmentos vizinhos deixaria ASFALTO vazando sobre a sarjeta.
##  2. EMENDAS do perfil (borda externa da sarjeta = borda do asfalto; borda
##     interna do topo = borda da laje): ali a posse transfere legitimamente ao
##     vizinho. Exige-se que EXISTA superficie e que nao seja grama/terreno.
##  3. Nenhum ponto, em nenhuma faixa, pode ter grama/terreno no topo.
##
## Por que medir "topo != curb" e nao "topo == grama": com o perfil recalculado
## por segmento, a cunha e coberta POR CIMA pelo fillet de asfalto (y=0.020),
## acima do pano de sarjeta (y=0.002). O sintoma nao e grama, e asfalto sobre a
## sarjeta. Medir so "grama" da falso negativo.
##
## Uso:
##   godot --path . --headless --script tools/probe_corner_arc.gd

## Subamostras POR SEGMENTO (entre estacoes), alem das estacoes.
const SUB := 7

## Offsets `s` ESTRITAMENTE dentro do concreto (nao tocam as emendas).
const INTERIOR_S := [-0.30, -0.24, -0.18, -0.12, -0.06, -0.02, 0.05, 0.11, 0.17]

## Offsets `s` nas EMENDAS do perfil (asfalto|sarjeta e topo|calcada).
const SEAM_S := [-0.35, 0.20]

var _grass_keys := ["ground", "terrain_0", "terrain_1", "terrain_2", "terrain_3",
	"grass"]


func _initialize() -> void:
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	var world := main.get_node_or_null("World/CityWorld")
	if world == null:
		world = main.get_node_or_null("World/ScenarioWorld")
	var scenario_root: Node3D = world.scenario_root

	var int_total := 0
	var int_bad := 0
	var int_by_key := {}
	var seam_total := 0
	var seam_empty := 0
	var seam_grass := 0
	var seam_by_key := {}
	var grass_any := 0

	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var center: Vector2 = arc["center"]
			var pts: PackedVector2Array = arc["points"]
			for i in range(pts.size() - 1):
				var pa := pts[i]
				var pb := pts[i + 1]
				for s_i in range(SUB + 1):
					var st := pa.lerp(pb, float(s_i) / float(SUB))
					var outward := ScenarioPlan.corner_outward(center, st)
					for sv in INTERIOR_S:
						var key := _top_key(scenario_root, st + outward * float(sv))
						int_total += 1
						if key != "curb":
							int_bad += 1
							int_by_key[key] = int(int_by_key.get(key, 0)) + 1
						if _grass_keys.has(key):
							grass_any += 1
					for sv2 in SEAM_S:
						var key2 := _top_key(scenario_root, st + outward * float(sv2))
						seam_total += 1
						if key2 == "":
							seam_empty += 1
						elif _grass_keys.has(key2):
							seam_grass += 1
							grass_any += 1
						seam_by_key[key2] = int(seam_by_key.get(key2, 0)) + 1

	print("=== Continuidade do arco (amostras ENTRE estacoes) ===")
	print("subamostras/segmento: ", SUB, " | interior: ", INTERIOR_S.size(),
		" | emendas: ", SEAM_S.size())
	print("[1] INTERIOR concreto: nao-curb %d/%d" % [int_bad, int_total])
	if not int_by_key.is_empty():
		print("      por material: ", int_by_key)
	print("[2] EMENDAS: sem superficie %d/%d | grama %d/%d"
		% [seam_empty, seam_total, seam_grass, seam_total])
	if not seam_by_key.is_empty():
		print("      por material: ", seam_by_key)
	print("[3] GRAMA em qualquer faixa: %d" % grass_any)

	var ok := int_bad == 0 and seam_empty == 0 and seam_grass == 0
	print("RESULTADO: ", "OK" if ok else "FALHOU")
	quit(0 if ok else 1)


func _top_key(scenario_root: Node3D, p: Vector2) -> String:
	var layers := _surfaces_at(scenario_root, p)
	return String(layers[0].get("key", "")) if not layers.is_empty() else ""


func _surfaces_at(scenario_root: Node3D, p: Vector2) -> Array:
	var hits: Array = []
	for n in scenario_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var key := String(mi.name).trim_prefix("M_")
		if not (key in ["curb", "sidewalk", "asphalt", "asphalt_avenue", "ground",
				"median", "median_walk", "bike", "plaza", "path", "drain_void",
				"terrain_0", "terrain_1", "terrain_2", "terrain_3"]):
			continue
		var mesh := mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var i := 0
			while i + 2 < verts.size():
				var a := verts[i]
				var b := verts[i + 1]
				var c := verts[i + 2]
				i += 3
				var y := _tri_y(a, b, c, p)
				if y > -1e8:
					hits.append({"y": y, "key": key})
	hits.sort_custom(func(x, z): return float(x["y"]) > float(z["y"]))
	return hits


func _tri_y(a: Vector3, b: Vector3, c: Vector3, p: Vector2) -> float:
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-12:
		return -1e9
	var u := ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / d
	var v := ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / d
	var w := 1.0 - u - v
	if u < -1e-5 or v < -1e-5 or w < -1e-5:
		return -1e9
	return u * a.y + v * b.y + w * c.y