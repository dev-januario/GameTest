extends SceneTree
## Capturas de ACABAMENTO em chuva, noite chuvosa e camera rasante, para a
## change `fix-bike-lane-edge-and-wet-curb-details`:
##
##   chuva_praca_canto*     pelicula de agua da guia da rua no canto em
##                          meia-esquadria com a praca (perto e de topo)
##   noite_chuva_esquina    reflexo dos postes no arco de uma esquina da rua
##   noite_chuva_canteiro   reflexo no canto arredondado da ponta do canteiro
##   chuva_canteiro         canto da ponta do canteiro na chuva, de dia
##   ciclovia_ext_hX        borda EXTERNA da ciclovia vista da pista da avenida,
##                          com a camera a X m do chao (faixa da camera do jogador)
##
## Uso (precisa de display; nao funciona em --headless):
##   godot --path . --script tools/capture_wet_edges.gd -- --out=docs/capturas/acabamento/ --tag=antes

var _out := "docs/capturas/acabamento/"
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

	# --- Dia, tempo seco: borda externa da ciclovia em alturas de camera. ---
	await _weather("clear", 12.5)
	for h in [0.3, 1.0, 1.42]:
		await _shot(cam, Vector3(20.0, h, 6.5), Vector3(23.0, 0.0, 4.6),
			"ciclovia_ext_h%03d" % int(round(h * 100.0)))

	# --- Dia, chuva: pelicula no canto da praca e canto do canteiro. ---
	await _weather("rain", 12.5)
	await _shot(cam, Vector3(4.6, 0.45, 44.6), Vector3(5.85, 0.0, 45.85),
		"chuva_praca_canto")
	await _top(cam, Vector3(5.8, 30.0, 45.9), 1.6, "chuva_praca_canto_topo")
	await _shot(cam, Vector3(4.0, 1.2, 5.0), Vector3(7.0, 0.05, 2.4), "chuva_canteiro")

	# --- Noite chuvosa: reflexo nos arcos. ---
	await _weather("night_rain", 22.0)
	await _shot(cam, Vector3(2.5, 1.4, 12.0), Vector3(7.0, 0.1, 15.5),
		"noite_chuva_esquina")
	await _shot(cam, Vector3(4.0, 1.2, 5.0), Vector3(7.0, 0.05, 2.4),
		"noite_chuva_canteiro")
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
