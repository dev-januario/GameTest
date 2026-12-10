extends SceneTree
## Capturas de VALIDACAO nos angulos exigidos (tarefa 6.1).
##
## Cobre: vista superior, diagonal, nivel do personagem, esquinas aproximadas e
## cruzamentos — nas 4 esquinas e em trechos retos de rua e avenida.
##
## Uso:
##   godot --path . --script tools/capture_urban_validation.gd -- --out=docs/capturas/

var _out := "docs/capturas"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not _out.ends_with("/"):
		_out += "/"
	DirAccess.make_dir_recursive_absolute(_out)

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 90:
		await process_frame

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	# --- Vista SUPERIOR (ortografica) do cruzamento e das 4 esquinas. ---
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 34.0
	cam.global_position = Vector3(0.0, 60.0, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 8:
		await process_frame
	await _save("val_top_cross.png")

	cam.size = 22.0
	cam.global_position = Vector3(0.0, 60.0, 46.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 6:
		await process_frame
	await _save("val_top_plaza.png")

	# --- Vista DIAGONAL aerea do cruzamento. ---
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	await _shot(cam, Vector3(24.0, 20.0, 24.0), Vector3(0.0, 0.1, 0.0),
		"val_diag_cross.png")

	# --- Nivel do PERSONAGEM: calçada leste olhando o cruzamento. ---
	await _shot(cam, Vector3(7.0, 1.75, 24.0), Vector3(6.6, 0.2, 12.0),
		"val_player_street.png")
	# Nivel do personagem na avenida.
	await _shot(cam, Vector3(26.0, 1.75, 15.2), Vector3(14.0, 0.2, 14.6),
		"val_player_avenue.png")

	# --- Aproximada das 4 ESQUINAS. ---
	var corners := {"ne": Vector2(1, 1), "nw": Vector2(-1, 1),
		"sw": Vector2(-1, -1), "se": Vector2(1, -1)}
	for name in corners.keys():
		var s: Vector2 = corners[name]
		await _shot(cam,
			Vector3(s.x * 3.0, 1.15, s.y * 11.4),
			Vector3(s.x * 6.5, 0.10, s.y * 14.6),
			"val_corner_%s.png" % name)

	# --- Cruzamento visto do nivel do personagem. ---
	await _shot(cam, Vector3(-2.0, 1.75, 9.0), Vector3(1.0, 0.15, -2.0),
		"val_cross_player.png")

	# --- Trecho reto da rua (vista rasante longa). ---
	await _shot(cam, Vector3(7.0, 1.5, 42.0), Vector3(6.9, 0.15, 20.0),
		"val_street_long.png")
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