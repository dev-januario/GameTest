extends SceneTree
## Capturas da VITRINE DOS SEMÁFOROS (change `add-traffic-signal-models`).
##
## Fixa o relógio do controlador em instantes representativos do ciclo de três
## estágios (A 30 / B 20 / C 20, amarelo 5, vermelho geral 2 -> ciclo 91 s;
## add-traffic-signal-placement) e fotografa:
##
##   modelos_*        os dois modelos lado a lado (A = avenida, B = rua) em
##                    A verde, A amarelo, vermelho geral, B verde, B amarelo
##   close_*          close de cada modelo (lentes, palas, temporizador)
##   cruzamento_*     o cruzamento de teste visto de cima e pelo motorista
##   noite_*          as mesmas vistas à noite
##
## Uso (precisa de display; não funciona em --headless):
##   godot --path . --script tools/capture_traffic_signals.gd -- --out=docs/capturas/semaforos/

const SCENE := "res://scenes/testing/TrafficSignalShowcase.tscn"

var _out := "docs/capturas/semaforos/"
var _show: Node3D
var _cam: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not _out.ends_with("/"):
		_out += "/"
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_size(Vector2i(1280, 720))

	_show = load(SCENE).instantiate() as Node3D
	root.add_child(_show)
	for i in 10:
		await process_frame
	var ctl: TrafficSignalController = _show.controller
	ctl.paused = true
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_show.add_child(_cam)

	# Dia.
	_show.set_night(false)
	await _models(10.0, "modelos_1_A_verde")
	await _models(32.0, "modelos_2_A_amarelo")
	await _models(36.0, "modelos_3_vermelho_geral")
	await _models(50.0, "modelos_4_B_verde")
	await _models(59.0, "modelos_5_B_amarelo")
	await _close(10.0, Vector3(-4.5, 6.4, 0.0), "close_avenida_A_verde")
	await _close(50.0, Vector3(-4.5, 6.4, 0.0), "close_avenida_A_vermelho")
	await _close(50.0, Vector3(2.5, 6.4, 0.0), "close_rua_B_verde")
	await _close(32.0, Vector3(2.5, 6.4, 0.0), "close_rua_B_vermelho")
	await _named(10.0, 1, "cruzamento_topo_A_verde")
	await _named(50.0, 1, "cruzamento_topo_B_verde")
	await _named(10.0, 2, "cruzamento_motorista_avenida_A_verde")
	await _named(50.0, 3, "cruzamento_motorista_rua_B_verde")

	# Noite.
	_show.set_night(true)
	await _models(10.0, "noite_modelos_A_verde")
	await _models(50.0, "noite_modelos_B_verde")
	await _close(32.0, Vector3(-4.5, 6.4, 0.0), "noite_close_avenida_A_amarelo")
	await _named(10.0, 2, "noite_cruzamento_motorista_avenida_A_verde")
	quit(0)


func _models(t: float, shot: String) -> void:
	await _named(t, 0, shot)


## Câmera da própria vitrine (`index`).
func _named(t: float, index: int, shot: String) -> void:
	_show.controller.set_time(t)
	_show.set_camera(index)
	await _save(shot)


## Close de frente, um pouco à direita para pegar o temporizador e a pala.
func _close(t: float, head_center: Vector3, shot: String) -> void:
	_show.controller.set_time(t)
	var target := head_center + Vector3(0.9, 0.0, 0.0)
	_cam.look_at_from_position(target + Vector3(-0.8, 0.2, 4.5), target, Vector3.UP)
	_cam.current = true
	await _save(shot)


func _save(shot: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out + shot + ".png"
	print("shot: ", path, " err=", img.save_png(path))
