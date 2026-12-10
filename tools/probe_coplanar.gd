extends SceneTree
## Sonda pontual de COPLANARIDADE por AREA (tarefas 4.1-4.4).
##
## Cada ponto de sonda e amostrado em 5 posicoes: o centro e 4 deslocamentos
## IRRACIONAIS. Isso elimina o falso positivo de "ponto exatamente sobre a
## aresta/diagonal compartilhada", que faz duas superficies adjacentes (ou os dois
## triangulos de um mesmo quad) aparecerem como coplanares sem haver area
## sobreposta. Sobreposicao REAL persiste em todas as sub-amostras.
##
## Uso:
##   godot --path . --headless --script tools/probe_coplanar.gd

const PROBES := {
	"cross_c": Vector2(0.0, 0.0),
	"cross_n": Vector2(0.0, 3.0),
	"cross_s": Vector2(0.0, -3.0),
	"cross_e": Vector2(3.0, 0.0),
	"cross_w": Vector2(-3.0, 0.0),
	"cross_ne": Vector2(4.0, 4.0),
	"cross_nw": Vector2(-4.0, 4.0),
	"cross_se": Vector2(4.0, -4.0),
	"cross_sw": Vector2(-4.0, -4.0),
	"seam_z45_90": Vector2(7.0, 45.90),
	"seam_z45_99": Vector2(7.0, 45.99),
	"seam_z46_00": Vector2(7.0, 46.00),
	"seam_z46_01": Vector2(7.0, 46.01),
	"seam_z46_10": Vector2(7.0, 46.10),
	"ramp_x7_90": Vector2(7.90, 20.0),
	"ramp_x8_00": Vector2(8.00, 20.0),
	"ramp_x8_10": Vector2(8.10, 20.0),
	"ramp_x8_50": Vector2(8.50, 20.0),
	"ramp_x9_00": Vector2(9.00, 20.0),
	"corner_7_15": Vector2(7.0, 15.0),
	"corner_6_5_14_5": Vector2(6.5, 14.5),
	"corner_7_5_15_5": Vector2(7.5, 15.5),
}

## Deslocamentos irracionais (evitam arestas e diagonais exatas).
const OFFSETS := [
	Vector2(0.0, 0.0),
	Vector2(0.0131, 0.0073),
	Vector2(-0.0179, 0.0117),
	Vector2(0.0091, -0.0143),
	Vector2(-0.0127, -0.0089),
]

var _keys := ["curb", "sidewalk", "asphalt", "asphalt_avenue", "ground",
	"median", "median_walk", "bike", "plaza", "path", "drain_void",
	"terrain_0", "terrain_1", "terrain_2", "terrain_3"]


func _initialize() -> void:
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame
	var world := main.get_node_or_null("World/CityWorld")
	if world == null:
		world = main.get_node_or_null("World/ScenarioWorld")
	var scenario_root: Node3D = world.scenario_root

	var defects := 0
	for name in PROBES.keys():
		var base: Vector2 = PROBES[name]
		var found := {}
		var sample_desc := ""
		for off in OFFSETS:
			var layers := _surfaces_at(scenario_root, base + off)
			var desc := ""
			for l in layers:
				desc += "%s@%.4f " % [l["key"], float(l["y"])]
			sample_desc += "\n      %s -> %s" % [str(off), desc]
			for i in layers.size():
				for j in range(i + 1, layers.size()):
					if absf(float(layers[i]["y"]) - float(layers[j]["y"])) <= 0.0005:
						var k := "%s/%s@%.4f" % [layers[i]["key"],
							layers[j]["key"], float(layers[i]["y"])]
						found[k] = int(found.get(k, 0)) + 1
		# Defeito de AREA: o par aparece em TODAS as 5 sub-amostras.
		var area_pairs: Array = []
		for k in found.keys():
			if int(found[k]) == OFFSETS.size():
				area_pairs.append(k)
		if area_pairs.is_empty():
			print("%-16s OK" % name)
		else:
			defects += area_pairs.size()
			print("%-16s SOBREPOSICAO DE AREA: %s" % [name, area_pairs])
			print(sample_desc)

	print("")
	print("TOTAL de sobreposicoes de area: ", defects)
	print("RESULTADO: ", "OK" if defects == 0 else "FALHOU")
	quit(0 if defects == 0 else 1)


func _surfaces_at(scenario_root: Node3D, p: Vector2) -> Array:
	var hits: Array = []
	for n in scenario_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var key := String(mi.name).trim_prefix("M_")
		if not (key in _keys):
			continue
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var i := 0
			while i + 2 < verts.size():
				var y := _tri_y(verts[i], verts[i + 1], verts[i + 2], p)
				i += 3
				if y > -1e8:
					hits.append({"y": y, "key": key})
	hits.sort_custom(func(a, b): return float(a["y"]) > float(b["y"]))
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