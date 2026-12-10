extends SceneTree
## Sonda da EMENDA reta<->arco (tarefas 2.2 e 3.1).
##
## Nos 4 pontos de tangencia de cada esquina (2 por esquina: fim da guia da rua
## e fim da guia da avenida), compara a secao transversal do ultimo corte do
## trecho RETO com a primeira secao do ARCO. Ambas vem de `_curb_section()`, entao
## devem ser identicas.
##
## Uso:
##   godot --path . --headless --script tools/probe_curb_tangency.gd

func _initialize() -> void:
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	var world := main.get_node_or_null("World/CityWorld")
	if world == null:
		world = main.get_node_or_null("World/ScenarioWorld")
	var scenario_root: Node3D = world.scenario_root

	var worst := 0.0
	var worst_where := ""
	var checked := 0

	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var center: Vector2 = arc["center"]
			var pts: PackedVector2Array = arc["points"]

			for end_i in [0, pts.size() - 1]:
				var t: Vector2 = pts[end_i]
				var outward := ScenarioPlan.corner_outward(center, t)
				var phi := atan2(outward.y, outward.x)
				var got := _profile_at(scenario_root, center, phi)
				if got.is_empty():
					print("  [aviso] sem vertices na tangencia %d_%d end=%d"
						% [int(sx), int(sz), end_i])
					continue
				for pr in ScenarioPlan.curb_profile():
					var sv := float(pr["s"])
					var yv := float(pr["y"])
					var w := t + outward * sv
					var expect := Vector3(w.x, yv, w.y)
					var best := INF
					for g in got:
						best = minf(best, g.distance_to(expect))
					worst = maxf(worst, best)
					if best >= worst:
						worst_where = "%d_%d end=%d s=%.2f" % [
							int(sx), int(sz), end_i, sv]
				checked += 1

	print("=== Emenda reta<->arco (4 esquinas x 2 tangencias) ===")
	print("tangencias verificadas: ", checked)
	print("pior desvio de secao: %.6f mm  (%s)" % [worst * 1000.0, worst_where])
	var ok := checked == 8 and worst <= 0.0005
	print("RESULTADO: ", "OK" if ok else "FALHOU")
	quit(0 if ok else 1)


func _profile_at(scenario_root: Node3D, center: Vector2, phi: float) -> PackedVector3Array:
	var mi := scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	if mi == null or mi.mesh == null:
		return PackedVector3Array()
	var out := PackedVector3Array()
	var seen := {}
	var r_min := ScenarioPlan.CORNER_RADIUS - 0.25
	var r_max := ScenarioPlan.CORNER_RADIUS + 0.40
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v in verts:
			var d := Vector2(v.x, v.z).distance_to(center)
			if d < r_min or d > r_max:
				continue
			var ang := atan2(center.y - v.z, center.x - v.x)
			if absf(ang - phi) > 0.004:
				continue
			var key := "%d|%d|%d" % [roundi(v.x * 1e6), roundi(v.y * 1e6),
				roundi(v.z * 1e6)]
			if seen.has(key):
				continue
			seen[key] = true
			out.append(v)
	return out