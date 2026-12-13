extends SceneTree
## Capturas dos SEMÁFOROS POSICIONADOS no cenário (change
## `add-traffic-signal-placement`, D10).
##
## Plano de três estágios (ciclo 91 s): A (avenida) verde em 0–30 s,
## B (rua norte) verde em 37–57 s, C (rua sul) verde em 64–84 s. O relógio do
## cruzamento é pausado e fixado em cada instante antes da foto.
##
##   motorista_*   na altura do motorista (1,2 m), antes da linha de retenção,
##                 olhando o semáforo da sua aproximação do outro lado
##   pedestre_*    na esquina sudeste, na altura dos olhos
##   elevada_*     vista alta do cruzamento, de uma esquina
##   close_*       de frente para uma cabeça (lentes e temporizador)
##   topo_*        o cruzamento inteiro de cima (ortográfica)
##   noite_*       vistas de motorista e de pedestre à noite
##
## Uso (precisa de display; não funciona em --headless):
##   godot --path . --script tools/capture_traffic_signal_placement.gd -- --out=docs/capturas/semaforos_posicionados/

const T_A_GREEN := 10.0
const T_B_GREEN := 45.0
const T_C_GREEN := 70.0

var _out := "docs/capturas/semaforos_posicionados/"
var _world: ScenarioWorld
var _ctl: TrafficSignalController


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not _out.ends_with("/"):
		_out += "/"
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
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
		printerr("Mundo/atmosfera não prontos")
		quit(1)
		return
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	var hud := main.get_node_or_null("HUD")
	if hud != null:
		hud.visible = false
	_world.atmosphere.set_manual(true)
	_ctl = _world.scenario_root.get_node_or_null("TrafficSignals/Controller") as TrafficSignalController
	if _ctl == null:
		printerr("Controlador dos semáforos não encontrado")
		quit(1)
		return
	_ctl.paused = true

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	await _weather("clear", 10.5)
	await _shot(cam, T_A_GREEN, Vector3(26.0, 1.2, -9.1), Vector3(-12.0, 4.6, -9.1), "motorista_avenida_oeste_A_verde")
	await _shot(cam, T_A_GREEN, Vector3(-26.0, 1.2, 9.1), Vector3(12.0, 4.6, 9.1), "motorista_avenida_leste_A_verde")
	await _shot(cam, T_B_GREEN, Vector3(-1.5, 1.2, -26.0), Vector3(-1.5, 4.6, 0.0), "motorista_rua_norte_B_verde")
	await _shot(cam, T_C_GREEN, Vector3(1.5, 1.2, 26.0), Vector3(1.5, 4.6, 0.0), "motorista_rua_sul_C_verde")
	await _shot(cam, T_A_GREEN, Vector3(-1.5, 1.2, -26.0), Vector3(-1.5, 4.6, 0.0), "motorista_rua_norte_A_verde")
	await _shot(cam, T_A_GREEN, Vector3(9.6, 1.6, 17.2), Vector3(2.0, 4.8, 2.0), "pedestre_esquina_A_verde")
	await _shot(cam, T_B_GREEN, Vector3(9.6, 1.6, 17.2), Vector3(2.0, 4.8, 2.0), "pedestre_esquina_B_verde")
	await _shot(cam, T_A_GREEN, Vector3(18.0, 9.0, 22.0), Vector3(0.0, 3.0, 0.0), "elevada_A_verde")
	# Closes de frente (lentes e temporizador na malha mesclada).
	await _shot(cam, T_A_GREEN + 13.0, Vector3(-6.5, 6.4, -9.9), Vector3(-12.0, 6.4, -9.9), "close_avenida_oeste_A_verde")
	await _shot(cam, T_B_GREEN, Vector3(2.6, 6.4, 5.5), Vector3(2.6, 6.4, 0.0), "close_rua_sul_C_vermelho")
	await _top(cam, T_A_GREEN, "topo_A_verde")
	await _top(cam, T_B_GREEN, "topo_B_verde")

	await _weather("night_clear", 22.0)
	await _shot(cam, T_A_GREEN, Vector3(26.0, 1.2, -9.1), Vector3(-12.0, 4.6, -9.1), "noite_motorista_avenida_oeste_A_verde")
	await _shot(cam, T_B_GREEN, Vector3(-1.5, 1.2, -26.0), Vector3(-1.5, 4.6, 0.0), "noite_motorista_rua_norte_B_verde")
	await _shot(cam, T_C_GREEN, Vector3(1.5, 1.2, 26.0), Vector3(1.5, 4.6, 0.0), "noite_motorista_rua_sul_C_verde")
	await _shot(cam, T_B_GREEN, Vector3(9.6, 1.6, 17.2), Vector3(2.0, 4.8, 2.0), "noite_pedestre_esquina_B_verde")
	quit(0)


func _weather(id: String, hour: float) -> void:
	_world.atmosphere.set_weather(id, true)
	_world.day_night.set_hour(hour)
	for i in 150:
		await process_frame
	_world.atmosphere.apply_now()


func _shot(cam: Camera3D, t: float, pos: Vector3, look: Vector3, shot: String) -> void:
	_ctl.set_time(t)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 10:
		await process_frame
	await _save(shot)


func _top(cam: Camera3D, t: float, shot: String) -> void:
	_ctl.set_time(t)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 40.0
	cam.global_position = Vector3(0.0, 40.0, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 10:
		await process_frame
	await _save(shot)


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out + shot + ".png"
	print("shot: ", path, " err=", img.save_png(path))
