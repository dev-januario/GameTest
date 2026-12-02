extends SceneTree
## Captura screenshots de inspeção visual do módulo urbano.
##
## Uso:
##   godot --path . --script tools/capture_city_views.gd -- --out=/tmp/city

var _prefix: String = "/tmp/city"
var _main: Node


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_prefix = arg.trim_prefix("--out=")

	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	for i in 90:
		await process_frame

	var city := _main.get_node("World/CityWorld") as CityWorld
	var player := _main.get_node("Player") as CharacterBody3D
	var cam := player.get_node("SpringArm/Camera3D") as Camera3D

	# 1) Vista do spawn (jogador em terceira pessoa, mar ao fundo).
	player.global_position = city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 120:
		await physics_frame
	await _shot("_spawn.png")

	# 2) Vista elevada do centro urbano (câmera livre).
	var free_cam := Camera3D.new()
	free_cam.fov = 65.0
	free_cam.far = 6000.0
	root.add_child(free_cam)
	free_cam.current = true

	var center := city.data.bounds().get_center()
	free_cam.global_position = Vector3(center.x - 900.0, 520.0, center.y + 900.0)
	free_cam.look_at(Vector3(center.x, 0.0, center.y), Vector3.UP)
	for i in 90:
		await process_frame
	await _shot("_aerial.png")

	# 3) Vista da praia e do mar.
	if not city.data.coast.is_empty():
		var beach: Rect2 = city.data.coast.get("beach_rect", Rect2())
		free_cam.global_position = Vector3(beach.position.x - 380.0, 95.0, beach.get_center().y)
		free_cam.look_at(Vector3(beach.end.x + 200.0, 0.0, beach.get_center().y), Vector3.UP)
		for i in 60:
			await process_frame
		await _shot("_coast.png")

	# 4) Vista do rio com as pontes.
	if not city.data.river.is_empty() and bool(city.data.river.get("enabled", false)):
		var line: Array = city.data.river.get("centerline", [])
		if line.size() > 6:
			var mid: Vector2 = line[line.size() / 2]
			free_cam.global_position = Vector3(mid.x - 300.0, 180.0, mid.y + 320.0)
			free_cam.look_at(Vector3(mid.x, 0.0, mid.y), Vector3.UP)
			for i in 60:
				await process_frame
			await _shot("_river.png")

	# 5) HUD + minimapa (de volta ao jogador).
	cam.current = true
	player.global_position = city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 120:
		await physics_frame
	await _shot("_hud.png")

	print("Screenshots gerados com prefixo: ", _prefix)
	quit(0)


func _shot(suffix: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path := _prefix + suffix
	var err := image.save_png(path)
	print("  -> ", path, " (", image.get_width(), "x", image.get_height(), ") err=", err)