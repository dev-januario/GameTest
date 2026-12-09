extends SceneTree
## MEDE a COERÊNCIA entre o céu e a neblina do cenário (defeito D4).
##
## Três medições, todas por pixel:
##
##  1. SATURAÇÃO do céu enevoado. A neblina real é cinza-esbranquiçada; se o
##     céu continua azul saturado é porque a fog do Environment não o atinge
##     (`render_mode disable_fog` no sky shader). Reporta `max(canal)-min(canal)`
##     no zênite para Neblina vs Céu limpo — o alvo é uma queda grande.
##
##  2. LINHA DE EMENDA no horizonte: percorre uma coluna vertical na direção de
##     um prédio distante e mede o SALTO de cor exatamente na transição
##     prédio→céu. Se o céu e a fog têm a mesma cor, o salto é pequeno.
##
##  3. CONTRASTE DAS NUVENS na Neblina: desvio-padrão da luma no céu. Nuvens
##     "quase invisíveis" = desvio baixo.
##
## Uso: godot --path . --script tools/measure_fog_coherence.gd

var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D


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
	_cam.fov = 70.0
	_cam.far = 3000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 42.0, 0.0)

	_world.day_night.set_hour(9.0 + 16.0 / 60.0)

	# Vista quase horizontal (elevação baixa): é onde a emenda prédio↔céu
	# aparece. Aponta para +Z, onde fica a fileira de casas.
	_cam.rotation = Vector3(deg_to_rad(6.0), 0.0, 0.0)

	print("\n=== 1) SATURACAO do ceu (max-min dos canais) ===")
	for wid in ["clear", "partly_cloudy", "overcast", "fog", "rain"]:
		_world.atmosphere.set_weather(wid, true)
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var zen := _region_mean(img, 0.20, 0.80, 0.02, 0.10)
		var sat := maxf(zen.r, maxf(zen.g, zen.b)) - minf(zen.r, minf(zen.g, zen.b))
		var sky_mix: float = _sky_param("fog_sky_mix")
		var flat: float = _sky_param("fog_cloud_flatten")
		print("  %-14s zenit=#%s  saturacao=%.3f  fog_sky_mix=%.2f  flatten=%.2f"
			% [wid, zen.to_html(false).to_upper(), sat, sky_mix, flat])

	print("\n=== 2) LINHA DE EMENDA no horizonte (salto de cor) ===")
	for wid in ["clear", "fog"]:
		_world.atmosphere.set_weather(wid, true)
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var seam := _find_seam(img)
		print("  %-14s salto medio=%.3f  maior salto=%.3f  (0 = emenda invisivel)"
			% [wid, seam.x, seam.y])

	print("\n=== 3) CONTRASTE das nuvens (desvio da luma no ceu) ===")
	for wid in ["clear", "partly_cloudy", "overcast", "fog"]:
		_world.atmosphere.set_weather(wid, true)
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		print("  %-14s desvio=%.4f" % [wid, _luma_stddev(img)])

	quit(0)


func _sky_param(name: String) -> float:
	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null or we.environment.sky == null:
		return -1.0
	var mat := we.environment.sky.sky_material as ShaderMaterial
	if mat == null:
		return -1.0
	return float(mat.get_shader_parameter(name))


func _region_mean(img: Image, fx0: float, fx1: float, fy0: float,
		fy1: float) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	var acc := Color(0, 0, 0)
	var n := 0
	for y in range(int(h * fy0), int(h * fy1), 2):
		for x in range(int(w * fx0), int(w * fx1), 2):
			acc += img.get_pixel(x, y)
			n += 1
	if n == 0:
		return Color.BLACK
	return Color(acc.r / n, acc.g / n, acc.b / n)


## Procura, em cada coluna amostrada, o MAIOR salto vertical de cor entre pixels
## vizinhos na faixa do horizonte. Uma emenda entre prédio e céu aparece como um
## salto grande e COERENTE entre colunas; céu limpo tem saltos pequenos.
func _find_seam(img: Image) -> Vector2:
	var w := img.get_width()
	var h := img.get_height()
	var y0 := int(h * 0.28)
	var y1 := int(h * 0.62)
	var jumps: Array[float] = []
	for x in range(int(w * 0.10), int(w * 0.90), 7):
		var best := 0.0
		for y in range(y0 + 1, y1):
			var a := img.get_pixel(x, y - 1)
			var b := img.get_pixel(x, y)
			var d := absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			best = maxf(best, d / 3.0)
		jumps.append(best)
	if jumps.is_empty():
		return Vector2.ZERO
	var sum := 0.0
	var mx := 0.0
	for j in jumps:
		sum += j
		mx = maxf(mx, j)
	return Vector2(sum / float(jumps.size()), mx)


func _luma_stddev(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var vals: Array[float] = []
	for y in range(int(h * 0.02), int(h * 0.30), 2):
		for x in range(int(w * 0.15), int(w * 0.85), 2):
			var c := img.get_pixel(x, y)
			vals.append(c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722)
	if vals.is_empty():
		return 0.0
	var mean := 0.0
	for v in vals:
		mean += v
	mean /= float(vals.size())
	var acc := 0.0
	for v in vals:
		acc += (v - mean) * (v - mean)
	return sqrt(acc / float(vals.size()))