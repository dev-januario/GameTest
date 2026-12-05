extends SceneTree
## Capturas de validação final: noite chuvosa e noite com neblina (itens 7 e 8
## do prompt), a partir de uma vista de rua olhando para a avenida iluminada.
## Uso: godot --path . --script tools/capture_validation.gd -- --out=/tmp/val

func _initialize() -> void:
	var out := "/tmp/val"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var world: ScenarioWorld = null
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		world = main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if world != null and world.data != null and world.atmosphere != null:
			break
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	world.day_night.auto_advance = false
	world.atmosphere.set_manual(true)

	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 400.0
	main.add_child(cam)
	cam.make_current()
	# Vista de rua olhando ao longo da avenida (luzes à vista).
	cam.global_position = Vector3(-10.0, 2.4, 12.0)
	cam.look_at(Vector3(35.0, 2.8, 12.0), Vector3.UP)

	var scenes := [
		{"h": 11.0, "w": WeatherTypes.CLEAR, "tag": "morning_sunny"},
		{"h": 12.5, "w": WeatherTypes.CLEAR, "tag": "noon_clear"},
		{"h": 15.0, "w": WeatherTypes.PARTLY_CLOUDY, "tag": "afternoon_cloudy"},
		{"h": 18.2, "w": WeatherTypes.CLEAR, "tag": "sunset"},
		{"h": 22.5, "w": WeatherTypes.NIGHT_CLEAR, "tag": "night_starry"},
		{"h": 22.0, "w": WeatherTypes.NIGHT_RAINY, "tag": "night_rain"},
		{"h": 22.0, "w": WeatherTypes.NIGHT_FOG, "tag": "night_fog"},
		{"h": 22.0, "w": WeatherTypes.NIGHT_STORM, "tag": "night_storm"},
	]
	for s in scenes:
		world.day_night.set_hour(float(s["h"]))
		world.atmosphere.set_weather(String(s["w"]), true)
		for i in 40:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("%s_%s.png" % [out, String(s["tag"])])
		print("Screenshot: ", out, "_", s["tag"], ".png")
	quit(0)