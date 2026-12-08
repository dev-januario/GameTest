extends SceneTree
## MEDE a presença VISÍVEL de nuvens para cada clima.
##
## Câmera olhando ~28° acima do horizonte (região onde o jogador vê nuvens).
## Para cada clima compara a imagem com a do céu LIMPO do mesmo horário:
## pixels que diferem além do limiar = nuvens visíveis.
##
## Uso: godot --path . --script tools/measure_sky_clouds.gd -- --out=/tmp/msc

var _out: String = "/tmp/msc"
var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)

	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 2400:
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
		var pcam := _find_cam(player)
		if pcam != null:
			pcam.current = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_cam.far = 2000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 55.0, 0.0)
	# Rotação +X em Godot inclina a câmera PARA CIMA → 28° acima do horizonte.
	_cam.rotation = Vector3(deg_to_rad(28.0), 0.0, 0.0)

	var day := ["clear", "partly_cloudy", "overcast", "rain", "storm", "fog"]
	var night := ["night_clear", "night_partly_cloudy", "night_overcast",
		"night_rain", "night_storm", "night_fog"]

	print("[MSC] === DIA (12h) === base = clear ===")
	var base_day: Image = await _grab("clear", 12.0)
	for id in day:
		if id == "clear":
			continue
		var img: Image = await _grab(id, 12.0)
		_report(id, img, base_day)
	print("[MSC] === NOITE (23h) === base = night_clear ===")
	var base_night: Image = await _grab("night_clear", 23.0)
	for id in night:
		if id == "night_clear":
			continue
		var img2: Image = await _grab(id, 23.0)
		_report(id, img2, base_night)
	print("[MSC] done -> ", _out)
	quit(0)


func _grab(id: String, hour: float) -> Image:
	_world.day_night.set_hour(hour)
	_world.atmosphere.set_weather(id, true)
	for i in 45:
		_cam.make_current()
		await process_frame
	_cam.make_current()
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, id])
	return img


## Fração de pixels que diferem do céu limpo (nuvens visíveis) + luminância.
## Reporta por faixa vertical: o topo do quadro (céu alto) e o total.
func _report(id: String, img: Image, base: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := int(w * 0.12)
	var x1 := int(w * 0.88)
	var y0 := int(h * 0.08)
	var y1 := int(h * 0.92)
	# Faixa ALTA do quadro = céu bem acima do horizonte (sem hfade de nuvem).
	var yh1 := int(h * 0.55)
	var n := 0
	var diff_n := 0
	var nh := 0
	var diff_h := 0
	var luma_sum := 0.0
	var max_diff := 0.0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var a := img.get_pixel(x, y)
			var b := base.get_pixel(x, y)
			var la := 0.2126 * a.r + 0.7152 * a.g + 0.0722 * a.b
			var lb := 0.2126 * b.r + 0.7152 * b.g + 0.0722 * b.b
			var dd := absf(la - lb)
			luma_sum += la
			n += 1
			if dd > 0.012:
				diff_n += 1
			if y < yh1:
				nh += 1
				if dd > 0.012:
					diff_h += 1
			max_diff = maxf(max_diff, dd)
	print("[MSC] %-22s luma=%.3f  nuvem_total=%5.1f%%  nuvem_alto=%5.1f%%  diff_max=%.3f" % [
		id, luma_sum / float(n),
		100.0 * float(diff_n) / float(n),
		100.0 * float(diff_h) / float(maxi(nh, 1)), max_diff])


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null