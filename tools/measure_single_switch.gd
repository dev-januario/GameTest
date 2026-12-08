extends SceneTree
## MEDE o switch de UM poste com o CÓDIGO DE PRODUÇÃO (sem mexer em materiais).
##
## A câmera fica fixa olhando o poste alvo. O jogador é posicionado perto
## (poste DENTRO do pool) e longe (poste FORA do pool). Mede a curva do chão em
## raios fixos nos dois casos — a diferença é o que o jogador percebe ao andar.
##
## Uso: godot --path . --script tools/measure_single_switch.gd -- --out=/tmp/mss

var _out: String = "/tmp/mss"
var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D
var _lights: ScenarioLights
var _head: Vector3
const RADII := [2.0, 3.0, 4.0, 6.0, 8.0, 11.0]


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
	_world.day_night.set_hour(21.0)
	_world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	_world.atmosphere.set_moon_phase(0.5)

	_lights = _world.get_node_or_null("ScenarioLights") as ScenarioLights
	var player := _main.get_node_or_null("Player") as Node3D
	guard = 0
	while _lights.intensity() < 0.999 and guard < 900:
		await process_frame
		guard += 1

	# Poste bem isolado: avenida em x = -45 (ponta).
	for h in _lights._heads:
		if absf(h.x + 45.0) < 1.0:
			_head = h
			break
	print("[MSS] poste alvo em ", _head)

	var pcam := _find_cam(player)
	if pcam != null:
		pcam.current = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_cam.far = 400.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(_head.x, 42.0, _head.z)
	_cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)

	var res := {}
	for case in ["perto_no_pool", "longe_fora_pool"]:
		var near := String(case) == "perto_no_pool"
		player.global_position = Vector3(_head.x, 0.75,
			_head.z + (1.0 if near else 70.0))
		for k in 60:
			_cam.make_current()
			await process_frame
		_cam.make_current()
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("%s/%s.png" % [_out, String(case)])
		var vals: Array[float] = []
		for r in RADII:
			vals.append(_ring(img, float(r)))
		res[case] = vals
		var in_pool := false
		for i in _lights._heads.size():
			if _lights._heads[i].is_equal_approx(_head):
				in_pool = _lights._lights[i].visible and \
					_lights._lights[i].light_energy > 0.01
		print("[MSS] %-15s %s  (luz real do alvo: %s)" % [String(case),
			_arr(vals), str(in_pool)])

	var a: Array = res["perto_no_pool"]
	var b: Array = res["longe_fora_pool"]
	var worst := 0.0
	var worst_r := 0.0
	var line := ""
	for i in RADII.size():
		var d := absf(float(a[i]) - float(b[i]))
		line += "%.0fm:%.3f " % [float(RADII[i]), d]
		if d > worst:
			worst = d
			worst_r = float(RADII[i])
	print("[MSS] diferenças: %s" % line)
	print("[MSS] maior diferença = %.3f a %.0f m" % [worst, worst_r])
	print("[MSS] done -> ", _out)
	quit(0)


func _ring(img: Image, r: float) -> float:
	var s := 0.0
	var n := 0
	for a in 48:
		var ang := TAU * float(a) / 48.0
		var p := Vector3(_head.x + cos(ang) * r, 0.03, _head.z + sin(ang) * r)
		var sp := _cam.unproject_position(p)
		if sp.x < 0 or sp.y < 0 or sp.x >= img.get_width() or sp.y >= img.get_height():
			continue
		var c := img.get_pixel(int(sp.x), int(sp.y))
		s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
		n += 1
	return s / float(maxi(n, 1))


func _arr(a: Array) -> String:
	var s := ""
	for v in a:
		s += "%.3f " % float(v)
	return s


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null