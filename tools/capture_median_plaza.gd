extends SceneTree
## Captura do CANTEIRO e da PRACA para inspecao visual (tarefas 3.2-3.4).
##
## Uso:
##   godot --path . --script tools/capture_median_plaza.gd -- --out=/tmp/x/

var _out := "docs/capturas"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not _out.ends_with("/"):
		_out += "/"
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	# Nariz do canteiro junto ao cruzamento (ponta leste).
	await _shot(cam, Vector3(6.0, 3.0, 6.0), Vector3(11.0, 0.15, 0.0),
		"median_nose_persp.png")
	# Canteiro: vista rasante ao longo da avenida.
	await _shot(cam, Vector3(20.0, 1.2, 6.5), Vector3(30.0, 0.15, 2.0),
		"median_edge_persp.png")
	# Praca de encerramento (sul).
	await _shot(cam, Vector3(0.0, 2.2, 38.0), Vector3(0.0, 0.15, 47.0),
		"plaza_edge_persp.png")
	# Vista superior do nariz.
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 14.0
	cam.global_position = Vector3(9.0, 40.0, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 6:
		await process_frame
	await _save("median_nose_top.png")
	quit(0)


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 8:
		await process_frame
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out + name
	var err := img.save_png(path)
	print("shot: ", path, " err=", err)