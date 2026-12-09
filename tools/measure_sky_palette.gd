extends SceneTree
## Mede a COR DO CÉU LIMPO em elevações fixas e compara com o spec.
##
## O spec da Etapa C fixa: em Céu limpo o céu mantém azul SATURADO, com zênite
## ~#3A78D0 e horizonte ~#B5D0EC. Medir isso "no olho" num print é inútil — a
## câmera do jogo olha para o Sol, então o topo do quadro NÃO é o zênite.
## Aqui a câmera é apontada para elevações exatas (90°, 60°, 45°, 30°, 15°, 5°)
## no azimute oposto ao Sol (para o brilho solar não contaminar a medição).
##
## Uso: godot --path . --script tools/measure_sky_palette.gd

var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D

const ELEVATIONS := [90.0, 60.0, 45.0, 30.0, 15.0, 5.0]
## Alvos do spec (Etapa C).
const SPEC_ZENITH := Color("#3A78D0")
const SPEC_HORIZON := Color("#B5D0EC")


func _initialize() -> void:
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
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)

	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
	var hud := _main.get_node_or_null("HUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	_cam = Camera3D.new()
	_cam.fov = 30.0     # estreito: o quadro todo fica dentro de ~1 elevação
	_cam.far = 3000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 60.0, 0.0)

	# Meio-dia, céu limpo: é o caso que o spec descreve.
	_world.day_night.set_hour(12.0)
	_world.atmosphere.set_weather("clear", true)
	for i in 40:
		await process_frame

	# Azimute OPOSTO ao Sol: o clarão solar é aditivo e contaminaria a leitura.
	var s: Vector3 = _world.atmosphere.sun_direction_vec()
	var az := rad_to_deg(atan2(s.x, s.z)) + 180.0

	print("\n=== COR DO CEU LIMPO por elevacao (alvo: zenite #3A78D0, horizonte #B5D0EC) ===")
	print("elevacao   medido      hex        R     G     B    dE(zen)  dE(hor)")
	var zen_measured := Color.BLACK
	var hor_measured := Color.BLACK
	for elev in ELEVATIONS:
		_cam.rotation = Vector3(deg_to_rad(float(elev)), deg_to_rad(-az), 0.0)
		_cam.make_current()
		for i in 8:
			_cam.rotation = Vector3(deg_to_rad(float(elev)), deg_to_rad(-az), 0.0)
			_cam.make_current()
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var w := img.get_width()
		var h := img.get_height()
		# Média do centro do quadro (o FOV estreito garante que é uma só elevação).
		var c := Color(0, 0, 0)
		var n := 0
		for y in range(int(h * 0.40), int(h * 0.60), 2):
			for x in range(int(w * 0.40), int(w * 0.60), 2):
				c += img.get_pixel(x, y)
				n += 1
		c = Color(c.r / n, c.g / n, c.b / n)
		if float(elev) >= 89.0:
			zen_measured = c
		if float(elev) <= 6.0:
			hor_measured = c
		print("  %5.1f   #%s   %.2f  %.2f  %.2f   %.3f    %.3f"
			% [float(elev), c.to_html(false).to_upper(), c.r, c.g, c.b,
				_color_dist(c, SPEC_ZENITH), _color_dist(c, SPEC_HORIZON)])

	print("\n  zenite medido: #%s (spec #%s)  distancia=%.3f"
		% [zen_measured.to_html(false).to_upper(), SPEC_ZENITH.to_html(false).to_upper(),
			_color_dist(zen_measured, SPEC_ZENITH)])
	print("  horizonte medido: #%s (spec #%s)  distancia=%.3f"
		% [hor_measured.to_html(false).to_upper(), SPEC_HORIZON.to_html(false).to_upper(),
			_color_dist(hor_measured, SPEC_HORIZON)])
	quit(0)


func _color_dist(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2) + pow(a.g - b.g, 2) + pow(a.b - b.b, 2))