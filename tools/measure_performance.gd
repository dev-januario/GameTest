extends SceneTree
## Mede FPS médio e contagem de draw calls em três situações de jogo.
##
## Uso:
##   godot --path . --script tools/measure_performance.gd -- --out=/tmp/perf
##
## Não altera nada: só instancia o jogo, posiciona o jogador e amostra
## Performance.MONITOR_TIME_FPS / RENDER_TOTAL_DRAW_CALLS_IN_FRAME.

var _prefix: String = "/tmp/perf"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_prefix = arg.trim_prefix("--out=")

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 120:
		await process_frame

	var city := main.get_node("World/CityWorld") as CityWorld
	var player := main.get_node("Player") as CharacterBody3D

	# 1) Spawn (visão de terceira pessoa, cidade ao redor).
	player.global_position = city.spawn_point() + Vector3(0, 1.0, 0)
	await _sample("spawn")

	# 2) Rua movimentada (tráfego + pedestres + mobiliário detalhado).
	var road := {}
	for r in city.data.roads:
		if bool(r.get("elevated", false)) or bool(r.get("bridge", false)):
			continue
		if int(r.get("class", 0)) > CityTypes.RoadClass.AVENUE:
			continue
		if (r["a"] as Vector2).distance_to(r["b"] as Vector2) < 60.0:
			continue
		road = r
		break
	if road.size() > 0:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var mid := a.lerp(b, 0.5)
		player.global_position = Vector3(mid.x, city.data.height_at(mid) + 1.0, mid.y)
		await _sample("street")

	# 3) Vista aérea da cidade (pior caso de geometria visível).
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 6000.0
	root.add_child(cam)
	cam.current = true
	var center := city.data.bounds().get_center()
	cam.global_position = Vector3(center.x - 900.0, 520.0, center.y + 900.0)
	cam.look_at(Vector3(center.x, 0.0, center.y), Vector3.UP)
	await _sample("aerial")

	quit(0)


func _sample(label: String) -> void:
	# Descarta os primeiros frames (shader compilation, streaming).
	for i in 90:
		await process_frame
	var fps_total := 0.0
	var draws_total := 0.0
	var prims_total := 0.0
	var samples := 60
	for i in samples:
		await process_frame
		fps_total += Performance.get_monitor(Performance.TIME_FPS)
		draws_total += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims_total += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var fps := fps_total / float(samples)
	var draws := draws_total / float(samples)
	var prims := prims_total / float(samples)
	print("PERF %-8s fps=%6.1f draws=%6.0f prims=%9.0f" % [label, fps, draws, prims])