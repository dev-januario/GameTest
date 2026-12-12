extends SceneTree
## Captura da PONTA DO CANTEIRO e das ESQUINAS do cruzamento, nos pontos das 5
## imagens que motivaram a mudanca `fix-avenue-median-and-corner-pavement`.
##
##   1/2. ponta do canteiro (leste e oeste), vista rasante do cruzamento
##   3.   esquina (+1,-1): laje de calcada (faltava em 2 quadrantes)
##   4.   esquina (-1,+1): recorte de asfalto fora da guia (grama na pista)
##   5.   avenida vista a partir da rua (alinhamento + ciclovia)
##   + vistas superiores das duas pontas e de uma esquina de cada paridade.
##   6.   borda da praca vista da pista da rua (sarjeta da praca)
##   7.   canto praca x rua (+6 ; +46), rasante
##   + vistas superiores do canto praca x rua e da borda inteira da praca.
##
## Uso:
##   godot --path . --script tools/capture_median_end.gd -- --out=docs/capturas/ --tag=antes

var _out := "docs/capturas"
var _tag := "atual"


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
	for i in 60:
		await process_frame

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	# 1/2. Ponta do canteiro, leste e oeste (camera na pista da rua).
	await _shot(cam, Vector3(3.0, 1.7, 7.0), Vector3(9.0, 0.1, 0.5), "ponta_leste")
	await _shot(cam, Vector3(-3.0, 1.7, -7.0), Vector3(-9.0, 0.1, -0.5), "ponta_oeste")
	# 3. Esquina (+1,-1).
	await _shot(cam, Vector3(4.0, 1.7, -10.5), Vector3(7.2, 0.1, -15.0), "esquina_pn")
	# 4. Esquina (-1,+1).
	await _shot(cam, Vector3(-4.0, 1.7, 10.5), Vector3(-7.2, 0.1, 15.0), "esquina_np")
	# 5. Avenida vista a partir da rua (alinhamento e ciclovia).
	await _shot(cam, Vector3(-2.0, 1.7, 10.0), Vector3(8.0, 0.1, 1.0), "avenida_da_rua")
	# 6. Borda da praca vista da pista da rua.
	await _shot(cam, Vector3(-1.5, 1.7, 40.0), Vector3(1.0, 0.05, 46.0), "praca_borda")
	# 7. Canto praca x rua (+6 ; +46), rasante.
	await _shot(cam, Vector3(3.0, 1.2, 42.5), Vector3(6.0, 0.05, 46.0), "praca_canto")

	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.size = 14.0
	await _top(cam, Vector3(8.0, 40.0, 0.0), "topo_ponta_leste")
	await _top(cam, Vector3(-8.0, 40.0, 0.0), "topo_ponta_oeste")
	cam.size = 8.0
	await _top(cam, Vector3(7.0, 40.0, 14.5), "topo_esquina_pp")
	await _top(cam, Vector3(7.0, 40.0, -14.5), "topo_esquina_pn")
	cam.size = 4.0
	await _top(cam, Vector3(5.8, 40.0, 46.0), "topo_praca_canto")
	cam.size = 16.0
	await _top(cam, Vector3(0.0, 40.0, 46.0), "topo_praca")
	quit(0)


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 8:
		await process_frame
	await _save(name)


func _top(cam: Camera3D, pos: Vector3, name: String) -> void:
	cam.global_position = pos
	cam.make_current()
	for i in 6:
		await process_frame
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "%s%s_%s.png" % [_out, name, _tag]
	var err := img.save_png(path)
	print("shot: ", path, " err=", err)
