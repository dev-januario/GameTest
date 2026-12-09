extends SceneTree
## BATERIA DE VALIDAÇÃO do céu: 5 horários × 4 climas × 2 direções.
##
## Requisito do spec: screenshots em 06:30, 09:00, 12:00, 17:30 e 18:30, em
## Céu limpo, Parcialmente nublado, Nublado e Chuva, olhando NA direção do Sol
## e a 90° dele. Também gira 360° para detectar costura/estiramento.
##
## Uso: godot --path . --script tools/validate_sky_battery.gd -- --out=/tmp/sky

var _out: String = "/tmp/skybattery"
var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D

const HOURS := [6.5, 9.0, 12.0, 17.5, 18.5]
const WEATHERS := ["clear", "partly_cloudy", "overcast", "rain"]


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
	if loading and loading.has_method("force_finish"):
		loading.call("force_finish")
	_world.day_night.auto_advance = false
	_world.atmosphere.set_manual(true)
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)

	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
		var pc := _find_cam(player)
		if pc != null:
			pc.current = false
	# ESCONDE O HUD. Sem isso as métricas de pixel medem o painel de debug, não
	# o céu: a primeira análise desta bateria reportou "listras em TODOS os 40
	# frames" e cobertura de céu limpo em 0.59 — era o HUD entrando no recorte.
	var hud := _main.get_node_or_null("HUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 2000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 45.0, 0.0)

	var total := 0
	for hour in HOURS:
		for wid in WEATHERS:
			_world.day_night.set_hour(float(hour))
			_world.atmosphere.set_weather(wid, true)
			# 1) Olhando PARA o Sol (elevação acompanha o Sol).
			await _shot("h%05.1f_%s_sun" % [hour, wid], 0.0, true)
			# 2) A 90° do Sol (azimute deslocado).
			await _shot("h%05.1f_%s_side" % [hour, wid], 90.0, false)
			total += 2

	# Giro 360° num horário/clima com nuvens, para detectar costura.
	_world.day_night.set_hour(9.0)
	_world.atmosphere.set_weather("partly_cloudy", true)
	for i in 8:
		await _shot("spin_%03d" % (i * 45), float(i * 45), false)
		total += 1

	print("[BAT] %d capturas em %s" % [total, _out])
	quit(0)


## `az_offset` = graus de azimute em relação ao Sol. `look_sun` aponta a
## câmera na elevação do Sol; senão usa uma elevação fixa de 25°.
func _shot(tag: String, az_offset: float, look_sun: bool) -> void:
	var s: Vector3 = _world.atmosphere.sun_direction_vec()
	var elev := 25.0
	if look_sun and s.length() > 0.001:
		elev = rad_to_deg(asin(clampf(s.y, -1.0, 1.0)))
		elev = clampf(elev, 2.0, 85.0)
	var az := _azimuth_deg(s) + az_offset
	for i in 30:
		_cam.rotation = Vector3(deg_to_rad(elev), deg_to_rad(-az), 0.0)
		_cam.make_current()
		await process_frame
	_cam.rotation = Vector3(deg_to_rad(elev), deg_to_rad(-az), 0.0)
	_cam.make_current()
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, tag])


func _azimuth_deg(s: Vector3) -> float:
	if s.length() < 0.001:
		return 0.0
	return rad_to_deg(atan2(s.x, s.z))


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null