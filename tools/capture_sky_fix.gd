extends SceneTree
## Captura de validação da CORREÇÃO DO CÉU (nuvens + Sol).
##
## Reproduz EXATAMENTE o enquadramento pedido no prompt: 09:16, nos quatro
## climas (Céu limpo, Parcialmente nublado, Nublado, Neblina), olhando PARA o
## Sol e a 90° dele. Serve para comparar antes/depois em etapas.
##
## Uso:
##   godot --path . --script tools/capture_sky_fix.gd -- --out=/tmp/skyfix
##   (opcional) -- --hour=9.266  -- --preset=high

var _out: String = "/tmp/skyfix"
var _hour: float = 9.0 + 16.0 / 60.0
var _preset: int = GraphicsSettings.Preset.BALANCED

const WEATHERS := ["clear", "partly_cloudy", "overcast", "fog"]
const TAGS := {
	"clear": "1_ceu_limpo",
	"partly_cloudy": "2_parcial",
	"overcast": "3_nublado",
	"fog": "4_neblina",
}

var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--hour="):
			_hour = float(arg.trim_prefix("--hour="))
		elif arg.begins_with("--preset="):
			match arg.trim_prefix("--preset="):
				"low", "economy":
					_preset = GraphicsSettings.Preset.ECONOMY
				"high":
					_preset = GraphicsSettings.Preset.HIGH
				_:
					_preset = GraphicsSettings.Preset.BALANCED
	DirAccess.make_dir_recursive_absolute(_out)

	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 3000:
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
	_world.graphics.set_preset(_preset, false)

	# Esconde jogador/HUD para a captura mostrar só o céu e a silhueta do mundo.
	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
		var pc := _find_cam(player)
		if pc != null:
			pc.current = false
	var hud := _main.get_node_or_null("HUD")
	if hud != null and hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 3000.0
	_main.add_child(_cam)
	# Posição elevada acima do centro da cidade, como nas capturas anteriores.
	_cam.global_position = Vector3(0.0, 42.0, 0.0)

	for wid in WEATHERS:
		_world.day_night.set_hour(_hour)
		_world.atmosphere.set_weather(String(wid), true)
		await _settle(30)
		await _shot("%s_a_sol" % TAGS[wid], 0.0)
		await _shot("%s_b_90graus" % TAGS[wid], 90.0)

	print("[SKYFIX] capturas em %s (hora %.3f)" % [_out, _hour])
	quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(tag: String, az_offset: float) -> void:
	var s: Vector3 = _world.atmosphere.sun_direction_vec()
	var elev := 25.0
	if s.length() > 0.001:
		elev = rad_to_deg(asin(clampf(s.y, -1.0, 1.0)))
		elev = clampf(elev, 1.0, 88.0)
	var az := _azimuth_deg(s) + az_offset
	_cam.rotation = Vector3(deg_to_rad(elev), deg_to_rad(-az), 0.0)
	_cam.make_current()
	for i in 12:
		_cam.rotation = Vector3(deg_to_rad(elev), deg_to_rad(-az), 0.0)
		_cam.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, tag])
	print("  -> %s/%s.png" % [_out, tag])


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