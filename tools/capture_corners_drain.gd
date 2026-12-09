extends SceneTree
## Captura de inspeção da INFRAESTRUTURA VIÁRIA: esquinas arredondadas e
## bocas de lobo integradas à sarjeta.
##
## Uso:
##   godot --path . --script tools/capture_corners_drain.gd -- --out=docs/capturas
##
## Gera, para cada uma das quatro esquinas, uma vista rasante e uma vista de
## cima ortográfica (`corner_<nome>_persp.png` / `corner_<nome>_top.png`), e
## para uma boca de lobo uma vista rasante e uma vista do jogador
## (`drain_persp.png` / `drain_player.png`).
##
## As vistas servem de evidência visual do reparo: nenhuma esquina expõe grama,
## o canto é arredondado e a moldura da boca fica rebaixada na sarjeta.

var _out: String = "docs/capturas"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	var persp := Camera3D.new()
	persp.fov = 55.0
	persp.near = 0.02
	persp.far = 400.0
	root.add_child(persp)

	var ortho := Camera3D.new()
	ortho.projection = Camera3D.PROJECTION_ORTHOGONAL
	ortho.size = 8.0
	ortho.near = 0.1
	ortho.far = 200.0
	root.add_child(ortho)

	# Quatro esquinas: nome -> (sx, sz).
	var corners := {"ne": Vector2(1, 1), "nw": Vector2(-1, 1),
		"sw": Vector2(-1, -1), "se": Vector2(1, -1)}
	for name in corners.keys():
		var s: Vector2 = corners[name]
		# Câmera rasante olhando para o canto a partir do cruzamento.
		var look := Vector3(s.x * 6.4, 0.1, s.y * 14.6)
		var pos := Vector3(s.x * 2.5, 1.4, s.y * 11.0)
		await _persp_shot(persp, pos, look, "%s_corner_%s_persp.png" % [_out, name])
		# Vista de cima centrada na esquina.
		await _top_shot(ortho, Vector3(s.x * 6.8, 40.0, s.y * 14.9),
			"%s_corner_%s_top.png" % [_out, name])

	# Boca de lobo: usa a primeira do cenário como amostra representativa.
	var spec: Dictionary = ScenarioPlan.drain_specs()[0]
	var dp: Vector2 = spec["pos"]
	var inward: Vector2 = spec["dir"]
	await _persp_shot(persp,
		Vector3(dp.x + 1.0, 1.3, dp.y + 2.7),
		Vector3(dp.x - 0.1, 0.02, dp.y),
		"%s_drain_persp.png" % _out)
	await _persp_shot(persp,
		Vector3(dp.x - inward.x * 1.2, 0.5, dp.y - inward.y * 1.2 + 2.0),
		Vector3(dp.x, 0.03, dp.y),
		"%s_drain_player.png" % _out)

	quit(0)


func _persp_shot(cam: Camera3D, pos: Vector3, look: Vector3, path: String) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 8:
		await process_frame
	await _save(path)


func _top_shot(cam: Camera3D, pos: Vector3, path: String) -> void:
	cam.global_position = pos
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 6:
		await process_frame
	await _save(path)


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	print("shot: ", path, " err=", err)
	await process_frame