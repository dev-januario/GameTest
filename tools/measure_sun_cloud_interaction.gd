extends SceneTree
## Valida a INTERAÇÃO Sol <-> nuvens e a cobertura por clima.
##
## Para cada clima, aponta a câmera AO Sol e mede:
##   * luma no centro (disco)          -> deve CAIR conforme a cobertura sobe
##   * luma a 8 graus (aura)           -> luz difusa persiste mais que o disco
##   * fração de pixels claros         -> quanto do céu está nublado
##
## Também reporta a oclusão calculada pelo controlador, para conferir que o
## GDScript e o shader concordam.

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
	_world.day_night.set_hour(9.0)

	print("[OCC] clima              occ   disco   aura8  claro%")
	for id in ["clear", "partly_cloudy", "overcast", "rain", "storm", "fog"]:
		_world.atmosphere.set_weather(id, true)
		for i in 40:
			var s: Vector3 = _world.atmosphere.sun_direction_vec()
			if s.length() > 0.001:
				_cam.look_at(_cam.global_position + s.normalized(), Vector3.UP)
			_cam.make_current()
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("/tmp/occ_%s.png" % id)
		var r := _measure(img)
		print("[OCC] %-16s %.2f  %.3f  %.3f  %5.1f" % [
			id, _world.atmosphere.sun_occlusion(), r["disk"], r["aura8"],
			r["bright"]])
	quit(0)


func _measure(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var cx := w / 2
	var cy := h / 2
	var deg_per_px := 70.0 / float(h)
	var disk := _ring(img, cx, cy, 0, 0.7 / deg_per_px)
	var aura8 := _ring(img, cx, cy, 8.0 / deg_per_px, 0.5 / deg_per_px)
	# Fração de pixels claros (nuvem) no terço superior.
	var bright := 0
	var n := 0
	for y in range(int(h * 0.05), int(h * 0.40), 3):
		for x in range(0, w, 3):
			var c := img.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
			if l > 0.45:
				bright += 1
	return {"disk": disk, "aura8": aura8,
		"bright": 100.0 * float(bright) / float(maxi(n, 1))}


func _ring(img: Image, cx: int, cy: int, r: float, half: float) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var n := 0
	var r0 := int(maxf(0.0, r - half))
	var r1 := int(r + half)
	for rr in range(r0, r1 + 1):
		for i in 48:
			var a := TAU * float(i) / 48.0
			var x := cx + int(round(cos(a) * rr))
			var y := cy + int(round(sin(a) * rr))
			if x < 0 or y < 0 or x >= w or y >= h:
				continue
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return 0.0 if n == 0 else sum / float(n)