extends SceneTree
## Capturas rasantes de MATERIAL para comparacao A/B (tarefas 5.2, 5.3, 5.5).
##
## Uso:
##   godot --path . --script tools/capture_materials.gd -- --out=/tmp/mat/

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
	cam.fov = 50.0
	cam.near = 0.02
	cam.far = 400.0
	root.add_child(cam)

	# Asfalto: rasante a 1,2 m do chao, olhando ao longo da rua.
	await _shot(cam, Vector3(2.0, 1.2, 24.0), Vector3(2.0, 0.02, 12.0),
		"mat_asphalt.png")
	# Calcada: rasante curta sobre a laje leste.
	await _shot(cam, Vector3(7.1, 0.55, 24.0), Vector3(7.1, 0.15, 20.0),
		"mat_sidewalk.png")
	# Face do meio-fio: bem de perto.
	await _shot(cam, Vector3(5.2, 0.35, 22.0), Vector3(6.1, 0.09, 21.4),
		"mat_curb.png")
	# Canteiro: grama + guia nova.
	await _shot(cam, Vector3(20.0, 1.0, 6.5), Vector3(24.0, 0.15, 2.6),
		"mat_median.png")
	quit(0)


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out + name
	var err := img.save_png(path)
	print("shot: ", path, " err=", err)