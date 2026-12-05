extends SceneTree
## Captura a LUA em close-up, apontando a câmera exatamente para a direção
## lunar (para inspecionar textura, crateras e as quatro fases).
##
## Uso: godot --path . --script tools/capture_moon.gd -- --out=/tmp/moon

var _out: String = "/tmp/moon"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)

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
	world.graphics.set_preset(GraphicsSettings.Preset.HIGH, false)
	var player := main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false

	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.far = 4000.0
	main.add_child(cam)
	cam.make_current()

	# Lua cheia no alto da noite (bem acima do horizonte).
	world.day_night.set_hour(0.0)
	world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	for i in 20:
		await process_frame

	var phases := [
		{"phase": 0.5, "tag": "moon_full"},
		{"phase": 0.25, "tag": "moon_crescent"},
		{"phase": 0.75, "tag": "moon_waning"},
		{"phase": 0.0, "tag": "moon_new"},
	]
	for p in phases:
		world.atmosphere.set_moon_phase(float(p["phase"]))
		for i in 12:
			await process_frame
		# Direção lunar do shader → aponta a câmera para lá.
		var md: Vector3 = world.atmosphere._celestial["moon_dir"]
		var cam_pos := Vector3(0, 2, 0)
		cam.global_position = cam_pos
		cam.look_at(cam_pos + md * 100.0, Vector3.UP)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var path := "%s/%s.png" % [_out, String(p["tag"])]
		img.save_png(path)
		print("Screenshot: ", path, " dir=", md)

	quit(0)