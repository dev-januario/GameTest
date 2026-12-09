extends SceneTree
## RESOLVE, por malha fechada, os uniforms de cor do céu para bater no spec.
##
## Por que não basta uma curva potência
## ------------------------------------
## A primeira versão ajustava `out = k·in^g` medindo uma RAMPA DE CINZAS. Isso
## não funciona aqui porque o `color_grade.gdshader` faz SPLIT TONING
## (`shadow_tint`, `highlight_tint`, `temperature`, `tint`): o ganho de cada
## canal depende da MATIZ e da LUMINÂNCIA do pixel, não só do valor. Um cinza
## não revela esse comportamento — medido, o ajuste previa #3B79CF e o engine
## entregava #528ABB.
##
## Método: malha fechada. Para cada alvo, alimenta o shader com o candidato,
## mede a cor na tela, corrige `candidato *= alvo / medido` por canal e repete.
## Converge em poucas iterações e não assume NADA sobre a cadeia de
## pós-processamento.
##
## Uso: godot --path . --script tools/solve_sky_palette.gd

var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D
var _sky_mat: ShaderMaterial

const ITERATIONS := 10
## Alvos do spec da Etapa C (cor final no monitor).
const TARGET_ZENITH := Color("#3A78D0")
const TARGET_HORIZON := Color("#B5D0EC")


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

	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	_sky_mat = we.environment.sky.sky_material as ShaderMaterial

	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
	var hud := _main.get_node_or_null("HUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.far = 3000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 60.0, 0.0)

	_world.day_night.set_hour(12.0)
	_world.atmosphere.set_weather("clear", true)
	for i in 40:
		await process_frame
	# Congela o controlador: ele reescreve os uniforms a cada frame.
	_world.atmosphere.set_process(false)
	# Neutraliza termos aditivos que contaminariam a leitura.
	_sky_mat.set_shader_parameter("sun_visibility", 0.0)
	_sky_mat.set_shader_parameter("star_intensity", 0.0)

	var zen: Color = await _solve(TARGET_ZENITH, "zenite")
	print("\n  day_zenith  = Color(%.3f, %.3f, %.3f)" % [zen.r, zen.g, zen.b])
	var hor: Color = await _solve(TARGET_HORIZON, "horizonte")
	print("  day_horizon = Color(%.3f, %.3f, %.3f)" % [hor.r, hor.g, hor.b])

	quit(0)


## Resolve um alvo. Mede no ZÊNITE com `day_zenith == day_horizon == candidato`:
## assim `mix(horizon, zenith, t)` devolve o candidato em QUALQUER elevação e a
## leitura isola a transferência de pós-processamento, sem a mistura do
## gradiente entrar na conta.
func _solve(target: Color, label: String) -> Color:
	var cand := target
	print("\n=== resolvendo %s (alvo #%s) ===" % [label, target.to_html(false).to_upper()])
	print("  iter   candidato   medido      erro")
	for it in ITERATIONS:
		_sky_mat.set_shader_parameter("day_zenith", cand)
		_sky_mat.set_shader_parameter("day_horizon", cand)
		var measured := await _measure_zenith()
		var err := _dist(measured, target)
		print("  %2d     #%s   #%s   %.4f"
			% [it, cand.to_html(false).to_upper(), measured.to_html(false).to_upper(),
				err])
		if err < 0.012:
			print("  convergiu em %d iteracoes" % (it + 1))
			return cand
		# Correção multiplicativa por canal: a transferência é monotônica em
		# cada canal, então esta é a direção certa mesmo sendo não linear.
		cand = Color(
			clampf(cand.r * _ratio(target.r, measured.r), 0.0, 4.0),
			clampf(cand.g * _ratio(target.g, measured.g), 0.0, 4.0),
			clampf(cand.b * _ratio(target.b, measured.b), 0.0, 4.0))
	return cand


func _ratio(want: float, got: float) -> float:
	if got < 1e-4:
		return 1.0
	return clampf(want / got, 0.5, 2.0)


func _measure_zenith() -> Color:
	for i in 10:
		_cam.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
		_cam.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var acc := Color(0, 0, 0)
	var n := 0
	for y in range(int(h * 0.40), int(h * 0.60), 2):
		for x in range(int(w * 0.40), int(w * 0.60), 2):
			acc += img.get_pixel(x, y)
			n += 1
	return Color(acc.r / n, acc.g / n, acc.b / n)


func _dist(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2) + pow(a.g - b.g, 2) + pow(a.b - b.b, 2))