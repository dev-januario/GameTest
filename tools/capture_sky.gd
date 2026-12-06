extends SceneTree
## Captura o CÉU diretamente (câmera inclinada para cima), para inspecionar sol,
## lua, estrelas, via láctea e nuvens sem a oclusão das construções.
##
## Uso: godot --path . --script tools/capture_sky.gd -- --out=/tmp/sky

var _out: String = "/tmp/sky"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")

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
	var dn := world.day_night
	dn.auto_advance = false
	world.atmosphere.set_manual(true)

	# Câmera própria apontada ao céu (acima das casas, olhando para cima).
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 2000.0
	main.add_child(cam)
	cam.global_position = Vector3(0, 30, 40)
	cam.rotation = Vector3(deg_to_rad(18.0), 0.0, 0.0)  # quase horizontal, céu à frente
	cam.make_current()

	# Fase lunar cheia para exibir a lua.
	world.atmosphere.set_moon_phase(0.5)

	var scenes := [
		{"h": 5.6, "w": WeatherTypes.CLEAR, "tag": "sky_predawn"},
		{"h": 6.6, "w": WeatherTypes.CLEAR, "tag": "sky_sunrise"},
		{"h": 9.0, "w": WeatherTypes.PARTLY_CLOUDY, "tag": "sky_morning"},
		{"h": 12.0, "w": WeatherTypes.CLEAR, "tag": "sky_noon"},
		{"h": 17.6, "w": WeatherTypes.CLEAR, "tag": "sky_sunset"},
		{"h": 19.2, "w": WeatherTypes.CLEAR, "tag": "sky_dusk"},
		{"h": 23.0, "w": WeatherTypes.NIGHT_CLEAR, "tag": "sky_night"},
		{"h": 23.0, "w": WeatherTypes.STORM, "tag": "sky_storm"},
		{"h": 23.0, "w": WeatherTypes.NIGHT_CLEAR, "tag": "sky_moon_quarter", "phase": CelestialSystem.CRESCENT_PHASE},
	]
	for s in scenes:
		if s.has("phase"):
			world.atmosphere.set_moon_phase(float(s["phase"]))
		else:
			world.atmosphere.set_moon_phase(0.5)
		dn.set_hour(float(s["h"]))
		world.atmosphere.set_weather(String(s["w"]), true)
		for i in 26:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var path := "%s_%s.png" % [_out, String(s["tag"])]
		img.save_png(path)
		print("Screenshot: ", path)
	quit(0)