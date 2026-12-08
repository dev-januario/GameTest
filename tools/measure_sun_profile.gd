extends SceneTree
## Perfil RADIAL de luminância ao redor do Sol.
##
## Responde objetivamente: o Sol tem aura? Quanto ela decai por grau? E o
## disco é maior que poucos pixels? Sem isto, "parece chapado" é opinião.

var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D


func _initialize() -> void:
	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 2000:
		await process_frame
		guard += 1
		_world = _main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null and _world.atmosphere != null:
			break
	var loading := _main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	_world.day_night.auto_advance = false
	_world.atmosphere.set_manual(true)
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)
	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 2000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 40.0, 0.0)

	for h in [12.0, 6.6]:
		_world.day_night.set_hour(h)
		_world.atmosphere.set_weather("clear", true)
		for i in 40:
			var s: Vector3 = _world.atmosphere.sun_direction_vec()
			if s.length() > 0.001:
				_cam.look_at(_cam.global_position + s.normalized(), Vector3.UP)
			_cam.make_current()
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("/tmp/sunprofile_%.1f.png" % h)
		_profile(img, h)

	# Perfil com NUVEM: mostra se o que resta é o disco ou a aura interna.
	for wid in ["partly_cloudy", "overcast", "storm"]:
		_world.day_night.set_hour(12.0)
		_world.atmosphere.set_weather(wid, true)
		for i in 40:
			var s2: Vector3 = _world.atmosphere.sun_direction_vec()
			if s2.length() > 0.001:
				_cam.look_at(_cam.global_position + s2.normalized(), Vector3.UP)
			_cam.make_current()
			await process_frame
		await RenderingServer.frame_post_draw
		var im2: Image = root.get_texture().get_image()
		im2.save_png("/tmp/sunprofile_%s.png" % wid)
		print("[PROF] --- %s (oclusao %.2f) ---" % [wid,
			_world.atmosphere.sun_occlusion()])
		_profile(im2, 12.0)
	quit(0)


## Amostra anéis concêntricos em volta do centro do quadro (onde o Sol está).
func _profile(img: Image, hour: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var cx := w / 2
	var cy := h / 2
	# 70 graus de FOV vertical em h pixels -> graus por pixel
	var deg_per_px := 70.0 / float(h)
	print("[PROF] === hora %.1f  (%.3f graus/pixel) ===" % [hour, deg_per_px])
	var prev := -1.0
	for deg in [0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 8.0, 12.0, 18.0, 25.0, 35.0]:
		var r := int(round(deg / deg_per_px))
		var sum := 0.0
		var n := 0
		var samples := 96
		for i in samples:
			var a := TAU * float(i) / float(samples)
			var x := cx + int(round(cos(a) * r))
			var y := cy + int(round(sin(a) * r))
			if x < 0 or y < 0 or x >= w or y >= h:
				continue
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
		if n == 0:
			continue
		var lum := sum / float(n)
		var delta := "" if prev < 0.0 else "  (queda %+.3f)" % (lum - prev)
		print("[PROF] raio %5.1f deg: luma=%.4f%s" % [deg, lum, delta])
		prev = lum