extends SceneTree
## Capturas da SINALIZACAO DA CICLOVIA (change `add-bike-lane-markings`):
##
##   ao_longo          ao longo da faixa norte, na altura do jogador (1,42 m),
##                     como a foto de referencia
##   ao_longo_sul      idem na faixa sul, olhando para o cruzamento
##   rasante           ao longo da faixa, com a camera a 0,30 m
##   topo_cruzamento   de topo, a faixa atravessando o cruzamento
##   topo_detalhe      de topo, perto (linhas e tracejado)
##   chuva             ao longo da faixa, de dia na chuva
##   noite_chuva       ao longo da faixa, de noite na chuva
##
## Uso (precisa de display; nao funciona em --headless):
##   godot --path . --script tools/capture_bike_markings.gd -- --out=docs/capturas/ciclovia/ --tag=antes

var _out := "docs/capturas/ciclovia/"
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

	var zc := (ScenarioPlan.bike_paint_inner() + ScenarioPlan.AVE_BIKE_OUTER) * 0.5
	await _weather("clear", 10.5)
	await _shot(cam, Vector3(30.0, 1.42, zc), Vector3(10.0, 0.0, zc), "ao_longo")
	await _shot(cam, Vector3(-24.0, 1.42, -zc), Vector3(0.0, 0.0, -zc), "ao_longo_sul")
	await _shot(cam, Vector3(30.0, 0.30, zc), Vector3(20.0, 0.0, zc), "rasante")
	await _top(cam, Vector3(0.0, 30.0, 0.0), 16.0, "topo_cruzamento")
	await _top(cam, Vector3(14.0, 30.0, zc), 3.0, "topo_detalhe")

	await _weather("rain", 12.5)
	await _shot(cam, Vector3(30.0, 1.42, zc), Vector3(10.0, 0.0, zc), "chuva")

	await _weather("night_rain", 22.0)
	await _shot(cam, Vector3(30.0, 1.42, zc), Vector3(10.0, 0.0, zc), "noite_chuva")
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
