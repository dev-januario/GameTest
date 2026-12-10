extends SceneTree
## Perfil fino da RAMPA DE GARAGEM (tarefa 4.2).
##
## Amostra a altura da superficie de topo ao longo de X, atravessando a borda
## calcada (x=8.00) -> lote, na linha da rampa. Reporta onde aparece `path` e
## qual o degrau em relacao ao topo da calcada (CURB_H).
##
## Uso:
##   godot --path . --headless --script tools/probe_ramp.gd

var _keys := ["curb", "sidewalk", "asphalt", "ground", "path", "terrain_0",
	"terrain_1", "terrain_2", "terrain_3"]


func _initialize() -> void:
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame
	var world := main.get_node_or_null("World/CityWorld")
	if world == null:
		world = main.get_node_or_null("World/ScenarioWorld")
	var scenario_root: Node3D = world.scenario_root
	var curb_h := ScenarioPlan.CURB_H

	print("=== Rampa de garagem: perfil ao longo de X (z=20) ===")
	print("CURB_H = %.3f" % curb_h)
	var prev_key := ""
	var worst_step := 0.0
	var worst_at := 0.0
	var prev_y := 0.0
	var x := 7.60
	while x <= 9.20:
		var top := _top_surface_at(scenario_root, Vector2(x, 20.0))
		var key := String(top.get("key", ""))
		var y := float(top.get("y", -99.0))
		var mark := ""
		if prev_key != "" and key != prev_key:
			mark = "  <-- muda para %s" % key
			worst_step = maxf(worst_step, absf(y - prev_y))
			if absf(y - prev_y) >= worst_step:
				worst_at = x
		if absf(x - 8.0) < 0.06 or mark != "" or fmod(x * 10.0, 2.0) < 0.001:
			print("  x=%.2f  %-10s y=%.4f (topo-calcada=%+.4f)%s"
				% [x, key, y, y - curb_h, mark])
		prev_key = key
		prev_y = y
		x += 0.02

	print("")
	print("maior degrau entre materiais: %.4f m (em x=%.2f)" % [worst_step, worst_at])
	var ok := worst_step <= 0.005
	print("RESULTADO: ", "OK" if ok else "FALHOU (degrau > 5 mm)")
	quit(0 if ok else 1)


func _top_surface_at(scenario_root: Node3D, p: Vector2) -> Dictionary:
	var best := {}
	var best_y := -1e9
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
				if y > best_y:
					best_y = y
					best = {"y": y, "key": key}
	return best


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