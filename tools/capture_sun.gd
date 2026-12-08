extends SceneTree
## Captura o SOL em vários horários, com a câmera APONTADA PARA ELE.
##
## Uso: godot --path . --script tools/capture_sun.gd -- --out=/tmp/sun

var _out: String = "/tmp/sun"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var world: ScenarioWorld = null
	var guard := 0
	while guard < 2000:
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
	world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)

	var player := main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
		var pc := _find_cam(player)
		if pc != null:
			pc.current = false

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 2000.0
	main.add_child(cam)
	cam.global_position = Vector3(0.0, 40.0, 0.0)

	for h in [6.3, 7.5, 9.0, 12.0, 15.0, 17.4, 18.2]:
		world.day_night.set_hour(h)
		world.atmosphere.set_weather("clear", true)
		for i in 45:
			_aim_at_sun(cam, world)
			await process_frame
		_aim_at_sun(cam, world)
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var tag := "sun_%05.1f" % h
		img.save_png("%s/%s.png" % [_out, tag])
		var st := _sun_stats(img)
		print("[SUN] %s elev=%.3f  pico=%.3f  fracao_saturada=%.3f%%  p99=%.3f" % [
			tag, world.atmosphere.sun_elevation_deg(), st["peak"],
			st["sat"], st["p99"]])
	quit(0)


## Aponta a câmera para a direção do Sol.
func _aim_at_sun(cam: Camera3D, world: ScenarioWorld) -> void:
	var s: Vector3 = world.atmosphere.sun_direction_vec()
	if s.length() < 0.001:
		return
	cam.look_at(cam.global_position + s.normalized(), Vector3.UP)
	cam.make_current()


func _sun_stats(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var peak := 0.0
	var sat := 0
	var n := 0
	var lumas: Array[float] = []
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var c := img.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			lumas.append(l)
			peak = maxf(peak, l)
			n += 1
			if c.r > 0.99 and c.g > 0.99 and c.b > 0.99:
				sat += 1
	lumas.sort()
	return {"peak": peak, "sat": 100.0 * float(sat) / float(maxi(n, 1)),
		"p99": lumas[int(lumas.size() * 0.99)]}


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null