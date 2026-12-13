extends SceneTree
## Capturas da SINALIZACAO DA RUA LIGADA A AVENIDA (change
## `add-avenue-street-class-markings`):
##
##   spawn          na altura do jogador no spawn, olhando o braco z > 0 em
##                  direcao a avenida (como a foto de referencia)
##   topo_norte     de topo, o braco z > 0 inteiro, do cruzamento a praca
##   topo_sul       de topo, o braco z < 0 inteiro
##   rasante        baixo, sobre a linha de retencao
##   chuva          vista do spawn, de dia na chuva
##   noite_chuva    vista do spawn, de noite na chuva
##
## Uso (precisa de display; nao funciona em --headless):
##   godot --path . --script tools/capture_street_markings.gd -- --out=docs/capturas/rua/ --tag=antes

var _out := "docs/capturas/rua/"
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
	# A camera fica onde o jogador nasce: esconde o modelo dele.
	for n in main.find_children("*", "", true, false):
		if String(n.name).begins_with("Player") and n is Node3D:
			(n as Node3D).visible = false
	_world.atmosphere.set_manual(true)

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	var eye := Vector3(7.0, 1.77, 26.0)
	var look := Vector3(1.5, 0.0, 14.0)
	await _weather("clear", 10.5)
	await _shot(cam, eye, look, "spawn")
	await _top(cam, Vector3(0.0, 40.0, 31.0), 34.0, "topo_norte")
	await _top(cam, Vector3(0.0, 40.0, -31.0), 34.0, "topo_sul")
	await _shot(cam, Vector3(4.5, 0.6, 25.0), Vector3(2.0, 0.0, 20.0), "rasante")

	await _weather("rain", 12.5)
	await _shot(cam, eye, look, "chuva")

	await _weather("night_rain", 22.0)
	await _shot(cam, eye, look, "noite_chuva")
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
