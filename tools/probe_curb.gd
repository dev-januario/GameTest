extends SceneTree
## Sonda de INSPEÇÃO da transição asfalto → meio-fio → calçada.
##
## Uso:
##   godot --path . --script tools/probe_curb.gd -- --out=/tmp/probe
##
## Tira close-ups rasantes em pontos críticos do cenário para inspecionar
## visualmente a faixa verde / falhas de meio-fio.

var _out: String = "/tmp/probe"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 60:
		await process_frame

	# Congela sistemas que reescrevem estado por frame.
	_freeze(main)

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	# 1) Meio-fio da rua residencial (x=+6), visto de dentro da pista.
	await _shot(cam, Vector3(2.0, 1.1, 30.0), Vector3(6.2, 0.15, 30.0), _out + "_street_curb.png")
	# 2) Mesmo trecho bem de perto, rasante.
	await _shot(cam, Vector3(4.6, 0.45, 24.0), Vector3(6.0, 0.10, 27.0), _out + "_street_curb_close.png")
	# 3) Meio-fio da rua no lado oeste (x=-6).
	await _shot(cam, Vector3(-2.0, 1.1, 30.0), Vector3(-6.2, 0.15, 30.0), _out + "_street_curb_w.png")
	# 4) Meio-fio externo da avenida (z=+13.6), visto da pista.
	await _shot(cam, Vector3(26.0, 1.1, 9.0), Vector3(26.0, 0.15, 13.7), _out + "_ave_curb.png")
	# 5) Canteiro central (z=+3) com ciclovia.
	await _shot(cam, Vector3(26.0, 1.1, 6.5), Vector3(26.0, 0.15, 3.0), _out + "_median_curb.png")
	# 6) Esquina (pad de esquina) rua×avenida.
	await _shot(cam, Vector3(2.0, 1.6, 20.0), Vector3(7.0, 0.15, 15.0), _out + "_corner.png")
	# 7) Praça de encerramento (z=46).
	await _shot(cam, Vector3(0.0, 1.4, 42.0), Vector3(0.0, 0.15, 46.2), _out + "_plaza_curb.png")
	# 8) Vista aérea oblíqua do cruzamento.
	await _shot(cam, Vector3(14.0, 9.0, 24.0), Vector3(6.0, 0.1, 16.0), _out + "_cross_oblique.png")
	quit(0)


## Desliga o `_process` dos controladores de ambiente/hora/clima, que reescrevem
## luz e névoa a cada frame (senão as capturas não são reproduzíveis).
func _freeze(node: Node) -> void:
	var n := String(node.name).to_lower()
	if n.contains("atmosphere") or n.contains("daynight") or n.contains("weather"):
		node.set_process(false)
	for c in node.get_children():
		_freeze(c)


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, path: String) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	print("shot: ", path, " err=", err)
	await process_frame