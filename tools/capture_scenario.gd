extends SceneTree
## Captura vistas de inspeção do cenário 100 × 100 m.
##
## Uso:
##   godot --path . --script tools/capture_scenario.gd -- --out=/tmp/scn
##
## Gera: _spawn.png (terceira pessoa no spawn), _cross.png (cruzamento aéreo),
## _avenue.png (ao longo da avenida), _street.png (rua residencial) e
## _top.png (planta baixa do bairro inteiro).

var _out: String = "/tmp/scn"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	var world := main.get_node_or_null("World/ScenarioWorld")
	if world == null:
		world = main.get_node_or_null("World/CityWorld")
	var player := main.get_node_or_null("Player") as Node3D
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.near = 0.05
	cam.far = 500.0
	root.add_child(cam)

	# 1) Spawn (câmera do jogador).
	await _shot(_out + "_spawn.png")
	# 2) Cruzamento visto de cima e de lado.
	await _place(cam, Vector3(0, 55, 42), Vector3(0, 0, 0))
	await _shot(_out + "_cross.png")
	# 3) Ao longo da avenida, olhando para o cruzamento.
	await _place(cam, Vector3(-44, 6.0, 9.0), Vector3(0, 2.0, 0))
	await _shot(_out + "_avenue.png")
	# 4) Rua residencial.
	await _place(cam, Vector3(4.0, 4.5, 40.0), Vector3(0.0, 1.5, 10.0))
	await _shot(_out + "_street.png")
	# 5) Planta baixa.
	await _place(cam, Vector3(0, 120, 0.1), Vector3(0, 0, 0))
	await _shot(_out + "_top.png")
	quit(0)


func _place(cam: Camera3D, pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 6:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	print("shot: ", path, " err=", err)
	await process_frame