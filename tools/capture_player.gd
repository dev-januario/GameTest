extends SceneTree
## Captura close-ups do personagem e do ambiente para inspeção visual (antes/depois).
## Uso: godot --path . --script tools/capture_player.gd -- --out=/tmp/plr

var _out: String = "/tmp/plr"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var world: ScenarioWorld = null
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		world = main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if world != null and world.data != null and world.atmosphere != null:
			break
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	world.day_night.auto_advance = false
	world.atmosphere.set_manual(true)
	world.day_night.set_hour(11.0)
	world.atmosphere.set_weather(WeatherTypes.CLEAR, true)

	var player := main.get_node_or_null("Player") as Node3D
	# Move o jogador para o centro do cruzamento (área aberta, sem árvores).
	player.global_position = Vector3(0.0, 0.9, 10.0)
	for i in 30:
		await physics_frame
	var spawn := player.global_position

	# Câmera de close-up frontal do personagem.
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.far = 200.0
	main.add_child(cam)
	cam.make_current()

	for i in 20:
		await process_frame

	# 1) Frente do personagem (close) — câmera entre o jogador e o sul.
	cam.global_position = spawn + Vector3(0, 1.15, 2.6)
	cam.look_at(spawn + Vector3(0, 0.95, 0), Vector3.UP)
	for i in 8:
		await process_frame
	await _shot("player_front")

	# 2) Lado.
	cam.global_position = spawn + Vector3(2.6, 1.15, 0)
	cam.look_at(spawn + Vector3(0, 0.95, 0), Vector3.UP)
	for i in 8:
		await process_frame
	await _shot("player_side")

	# 3) Árvore do canteiro central (x=21, z=0) — vista lateral limpa.
	cam.global_position = Vector3(17.0, 4.5, 6.0)
	cam.look_at(Vector3(21, 3.5, 0), Vector3.UP)
	for i in 8:
		await process_frame
	await _shot("tree")

	# 4) Poste aceso à noite — visão de rua ao longo da avenida (luzes à vista).
	world.day_night.set_hour(22.0)
	world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	cam.global_position = Vector3(-8.0, 2.2, 12.0)
	cam.look_at(Vector3(30.0, 3.0, 12.0), Vector3.UP)
	for i in 40:
		await process_frame
	await _shot("lamp_night")

	quit(0)


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := "%s_%s.png" % [_out, tag]
	img.save_png(path)
	print("Screenshot: ", path)