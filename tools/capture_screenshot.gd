extends SceneTree
## Captura um screenshot do jogo em execução.
##
## Uso:
##   godot --path . --script tools/capture_screenshot.gd -- --out=/caminho/saida.png

var _out_path: String = "user://screenshot.png"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.trim_prefix("--out=")

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)

	# Dá tempo para o ambiente, a luz e a física se estabilizarem.
	for i in 45:
		await process_frame

	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var err := image.save_png(_out_path)
	if err == OK:
		print("Screenshot salvo em: ", _out_path, " (", image.get_width(), "x", image.get_height(), ")")
	else:
		printerr("Falha ao salvar screenshot: ", err)
	quit(0 if err == OK else 1)