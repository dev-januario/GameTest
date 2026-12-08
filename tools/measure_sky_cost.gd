extends SceneTree
## Mede o CUSTO DO CÉU em ms de GPU, isolando o shader.
##
## Estratégia: renderiza a MESMA cena várias vezes com o céu visível vs.
## substituído por uma cor chapada, e compara o tempo por frame. A diferença é
## o custo do shader de céu (nuvens + Sol + Lua + estrelas).
##
## Também mede o custo por PRESET (Econômico/Equilibrado/Alto), que é o que o
## spec pede: "1 camada sem luz / 2 camadas 1 amostra / 2 camadas 2 amostras".

var _main: Node
var _world: ScenarioWorld


func _initialize() -> void:
	# VSYNC DESLIGADO: com vsync o tempo por frame trava em 16.67 ms (60 Hz) e
	# TODOS os presets medem igual — a medição não diz nada sobre o custo real.
	# Também removemos o limite de FPS do preset para medir o custo livre.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 2400:
		await process_frame
		guard += 1
		_world = _main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null and _world.atmosphere != null:
			break
	var loading := _main.get_node_or_null("LoadingScreen")
	if loading and loading.has_method("force_finish"):
		loading.call("force_finish")
	_world.day_night.auto_advance = false
	_world.atmosphere.set_manual(true)
	_world.day_night.set_hour(12.0)
	_world.atmosphere.set_weather("partly_cloudy", true)

	# Câmera apontada para o céu: maximiza a área de céu no quadro (pior caso).
	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 2000.0
	_main.add_child(cam)
	cam.global_position = Vector3(0.0, 60.0, 0.0)
	cam.rotation = Vector3(deg_to_rad(35.0), 0.0, 0.0)
	cam.make_current()

	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	var env: Environment = we.environment if we != null else null

	print("[GPU] preset          ms/frame   FPS   camadas  luz")
	for preset in [GraphicsSettings.Preset.ECONOMY,
			GraphicsSettings.Preset.BALANCED, GraphicsSettings.Preset.HIGH]:
		_world.graphics.set_preset(preset, false)
		Engine.max_fps = 0
		for i in 30:
			await process_frame
		var ms := await _time_frames(60)
		var q: Vector2 = _world.atmosphere.cloud_quality()
		print("[GPU] %-15s %7.3f  %5.1f   %d        %d"
			% [GraphicsSettings.PRESET_NAMES[preset], ms,
			1000.0 / maxf(ms, 0.001), int(q.x), int(q.y)])

	# Custo ISOLADO das nuvens: mesma cena, só muda `cloud_layers`.
	#
	# A tentativa anterior (céu procedural vs. BG_COLOR) não funciona: o
	# BG_COLOR continua exigindo o passe de céu, então a diferença media ruído.
	# Desligar as CAMADAS é o experimento correto — tudo o mais fica igual.
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)
	Engine.max_fps = 0
	print("\n[GPU] custo isolado das nuvens (mesma cena, só as camadas mudam):")
	var times := {}
	for layers in [0.0, 1.0, 2.0]:
		for samples in [0.0, 1.0, 2.0]:
			_world.atmosphere.set_cloud_quality(layers, samples)
			for i in 25:
				await process_frame
			var ms := await _time_frames(70)
			times["%.0f/%.0f" % [layers, samples]] = ms
			print("[GPU]   camadas=%d luz=%d : %.3f ms  (%.0f FPS)"
				% [int(layers), int(samples), ms, 1000.0 / maxf(ms, 0.001)])

	var base: float = times["0/0"]
	print("\n[GPU] delta sobre 'sem nuvem' (%.3f ms):" % base)
	for k in ["1/0", "2/0", "2/1", "2/2"]:
		if times.has(k):
			print("[GPU]   camadas/luz %-4s : %+.3f ms" % [k, float(times[k]) - base])
	_world.atmosphere.set_cloud_quality(2.0, 1.0)
	quit(0)


## Tempo médio por frame medido com o relógio do processo (inclui vsync/GPU).
func _time_frames(n: int) -> float:
	# Aquece para o driver estabilizar.
	for i in 5:
		await process_frame
	var t0 := Time.get_ticks_usec()
	for i in n:
		await process_frame
	var t1 := Time.get_ticks_usec()
	return float(t1 - t0) / 1000.0 / float(n)