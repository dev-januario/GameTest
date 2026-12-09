extends SceneTree
## Mede FPS médio e draw calls do cenário experimental em três vistas.
##
## Uso:
##   godot --path . --script tools/measure_performance.gd -- --out=/tmp/perf
##
## Não altera nada: instancia o jogo, posiciona o jogador e amostra
## Performance.MONITOR_TIME_FPS / RENDER_TOTAL_DRAW_CALLS_IN_FRAME.

var _prefix: String = "/tmp/perf"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_prefix = arg.trim_prefix("--out=")

	# Desativa vsync e limite de FPS para medir o HEADROOM real (senão a
	# medição fica presa em 60 FPS e não revela a capacidade da máquina).
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 120:
		await process_frame
	# Reaplica após o mundo configurar (GraphicsSettings define max_fps).
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	# Preset opcional (--preset=high|balanced|economy) para comparar qualidade.
	var preset_arg := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="):
			preset_arg = arg.trim_prefix("--preset=")
	var city := main.get_node("World/CityWorld") as CityWorld
	if preset_arg != "" and city is ScenarioWorld and (city as ScenarioWorld).graphics != null:
		var gs: GraphicsSettings = (city as ScenarioWorld).graphics
		match preset_arg:
			"high": gs.set_preset(GraphicsSettings.Preset.HIGH, false)
			"economy": gs.set_preset(GraphicsSettings.Preset.ECONOMY, false)
			_: gs.set_preset(GraphicsSettings.Preset.BALANCED, false)
		for i in 30:
			await process_frame
	var player := main.get_node("Player") as CharacterBody3D

	# 1) Spawn (visão de terceira pessoa na calçada).
	player.global_position = city.spawn_point() + Vector3(0, 1.0, 0)
	await _sample("spawn")

	# 2) Cruzamento (pior caso de detalhe: semáforos, placas, marcações).
	player.global_position = Vector3(4.0, 0.9, 22.0)
	await _sample("cross")

	# 3) Vista aérea do bairro inteiro.
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 600.0
	root.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(38.0, 55.0, 38.0)
	cam.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)
	await _sample("aerial")

	quit(0)


func _sample(label: String) -> void:
	for i in 60:
		await process_frame
	var fps_samples: Array[float] = []
	var draws_total := 0.0
	var prims_total := 0.0
	var samples := 90
	for i in samples:
		await process_frame
		fps_samples.append(Performance.get_monitor(Performance.TIME_FPS))
		draws_total += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims_total += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	# MEDIANA (robusta a picos de carga externa da máquina) + p10 (pior caso).
	fps_samples.sort()
	var median := fps_samples[fps_samples.size() / 2]
	var p10 := fps_samples[int(float(fps_samples.size()) * 0.10)]
	var draws := draws_total / float(samples)
	var prims := prims_total / float(samples)
	print("PERF %-8s fps=%.1f (mediana) p10=%.1f draws=%.0f prims=%.0f" % [
		label, median, p10, draws, prims])
