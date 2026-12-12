extends SceneTree
## Capturas da PINTURA DO CRUZAMENTO (change `add-crosswalks-and-box-junction`):
##
##   elevada_noite     de cima de uma esquina, a ~7 m, de noite (como a foto de
##                     referencia): faixas e area de conflito
##   elevada_dia       idem, de dia
##   topo              de topo, o cruzamento inteiro
##   faixa_rua         na altura do jogador, diante da faixa da rua
##   faixa_avenida     na altura do jogador, diante de uma faixa da avenida
##   chuva             vista elevada de dia, na chuva
##
## Uso (precisa de display; nao funciona em --headless):
##   godot --path . --script tools/capture_intersection_markings.gd -- --out=docs/capturas/cruzamento/ --tag=antes

var _out := "docs/capturas/cruzamento/"
var _tag := "atual"
var _world: ScenarioWorld


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--tag="):
			_tag = arg.trim_prefix("--tag=")
	if not _out.ends_with("/"):
		_out += "/"
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		_world = main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null and _world.atmosphere != null \
				and _world.day_night != null:
			break
	if _world == null or _world.atmosphere == null:
		printerr("Mundo/atmosfera nao prontos")
		quit(1)
		return
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	var hud := main.get_node_or_null("HUD")
	if hud != null:
		hud.visible = false
	_world.atmosphere.set_manual(true)

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	await _weather("clear", 10.5)
	await _shot(cam, Vector3(0.0, 7.0, 24.0), Vector3(0.0, 0.0, 6.0), "elevada_dia")
	await _top(cam, Vector3(0.0, 40.0, 0.0), 42.0, "topo")
	await _shot(cam, Vector3(-3.0, 1.42, 22.0), Vector3(0.0, 0.0, 15.0), "faixa_rua")
	await _shot(cam, Vector3(14.0, 1.42, 15.0), Vector3(9.4, 0.0, 8.0), "faixa_avenida")

	await _weather("rain", 12.5)
	await _shot(cam, Vector3(0.0, 7.0, 24.0), Vector3(0.0, 0.0, 6.0), "chuva")

	await _weather("night_clear", 22.0)
	await _shot(cam, Vector3(0.0, 7.0, 24.0), Vector3(0.0, 0.0, 6.0), "elevada_noite")
	quit(0)


func _weather(id: String, hour: float) -> void:
	_world.atmosphere.set_weather(id, true)
	_world.day_night.set_hour(hour)
	for i in 150:
		await process_frame
	_world.atmosphere.apply_now()


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 10:
		await process_frame
	await _save(name)


func _top(cam: Camera3D, pos: Vector3, size: float, name: String) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	cam.global_position = pos
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 10:
		await process_frame
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "%s%s_%s.png" % [_out, name, _tag]
	print("shot: ", path, " err=", img.save_png(path))
