extends SceneTree
## CALIBRA a cobertura de nuvens: varre `cloud_coverage` e mede, POR PIXEL, a
## fração de céu efetivamente coberta.
##
## Por que existe: a cobertura pedida pelo clima é um NÚMERO, mas o que o
## jogador vê é a fração de céu coberta DEPOIS do limiar, do fade de horizonte,
## do tonemap e do glow. Estes dois valores divergem (a v3 media 0.53 de
## "diferença contra o céu limpo" quando o azul visível ainda era 67%). Aqui a
## métrica é direta e não depende de referência: um pixel é NUVEM quando deixa
## de ser azul de céu (b - r pequeno).
##
## Uso:
##   godot --path . --script tools/calibrate_cloud_coverage.gd -- --out=/tmp/cal
##
## Saída: tabela cov_pedida → fração de céu coberta, para o clima Parcial (que
## é o único em que o número importa de verdade, já que Nublado/Chuva são 1.0).

var _out: String = "/tmp/calcloud"
var _main: Node
var _world: ScenarioWorld
var _cam: Camera3D
var _sky_mat: ShaderMaterial


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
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
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)

	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	var sky: Sky = we.environment.sky
	_sky_mat = sky.sky_material as ShaderMaterial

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

	# Céu limpo para estabilizar as cores, e depois variamos só a cobertura.
	_world.day_night.set_hour(9.0 + 16.0 / 60.0)
	_world.atmosphere.set_weather("partly_cloudy", true)
	await _settle(30)

	# Vista a 90° do Sol (evita o clarão do Sol mascarar a nuvem).
	var s: Vector3 = _world.atmosphere.sun_direction_vec()
	var elev := rad_to_deg(asin(clampf(s.y, -1.0, 1.0)))
	var az := rad_to_deg(atan2(s.x, s.z)) + 90.0
	_cam.rotation = Vector3(deg_to_rad(elev), deg_to_rad(-az), 0.0)

	# Desliga a luz falsa: ela muda o brilho da nuvem e não a cobertura, e o
	# custo de 3 amostras x 16 passos aqui não se paga.
	_sky_mat.set_shader_parameter("cloud_light_samples", 0.0)

	# LINHA DE BASE: cobertura 0 (nenhuma nuvem desenhada) para descobrir quanto
	# do recorte já não é azul sem nuvem nenhuma.
	_world.atmosphere.set_cloud_override(0.0, 0.0, 2.0)
	await _settle(10)
	await RenderingServer.frame_post_draw
	var base_img: Image = root.get_texture().get_image()
	base_img.save_png("%s/baseline.png" % _out)
	var bm := _measure_raw(base_img)
	_baseline = bm
	print("linha de base (nao-azul sem nuvem): %.3f" % _baseline)

	print("cov_pedida  nuvem_medida  azul_medido  arquivo")
	var rows: Array = []
	for cov in [0.02, 0.05, 0.08, 0.12, 0.16, 0.20, 0.30, 0.40, 0.45, 0.50, 0.55, 0.60, 0.70, 0.80, 0.90, 1.0]:
		# IMPORTANTE: `_apply_sky()` reescreve `cloud_coverage` a cada frame.
		# Setar o uniform direto é inócuo — tem de passar pelo override do
		# controlador (foi assim que a primeira varredura deu todos os passos
		# idênticos).
		_world.atmosphere.set_cloud_override(float(cov), 0.55, 2.0)
		await _settle(10)
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var path := "%s/cov_%03d.png" % [_out, int(round(float(cov) * 100.0))]
		img.save_png(path)
		var m := _measure(img)
		rows.append({"cov": float(cov), "cloud": m.x, "blue": m.y})
		print("%.2f        %.3f          %.3f        %s"
			% [float(cov), m.x, m.y, path.get_file()])

	# Ajuste linear invertido: qual cov produz a fração de nuvem desejada?
	print("\najuste (cov necessario para atingir a fracao de nuvem):")
	for target in [0.35, 0.48, 0.55]:
		var best := _interpolate(rows, float(target))
		print("  alvo %.2f de nuvem -> cov ~ %.3f" % [float(target), best])

	quit(0)


## Mede, na METADE SUPERIOR do quadro (céu alto, longe do fade de horizonte):
##   x = fração de pixels que NÃO são azul de céu (nuvem), JÁ normalizada pela
##       linha de base do céu limpo — ver `_measure`.
##   y = fração de pixels azuis (céu aberto).
##
## O limiar de "azul de céu" é `b - r > 0.20`, e não 0.12: a BASE da nuvem é
## cinza-azulada por projeto (~#8D9BB0 → b - r = 0.137), então um limiar baixo
## contava a própria nuvem como céu aberto e a curva saturava em 0.92 no
## Nublado (medido).
##
## A normalização pela linha de base existe porque ~21% do recorte não é azul
## nem com o céu LIMPO (vinheta do color grade + faixa de horizonte que entra no
## enquadramento). Sem descontar isso, "céu limpo" já reportava 21% de nuvem.
var _baseline: float = 0.0


## Fração BRUTA de pixels que não são azul de céu (sem descontar baseline).
func _measure_raw(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var y1 := int(h * 0.35)
	var x0 := int(w * 0.10)
	var x1 := int(w * 0.90)
	var cloud := 0
	var total := 0
	for y in range(0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.b - c.r <= 0.20:
				cloud += 1
	if total == 0:
		return 0.0
	return float(cloud) / float(total)


func _measure(img: Image) -> Vector2:
	var w := img.get_width()
	var h := img.get_height()
	var y0 := 0
	var y1 := int(h * 0.35)
	var x0 := int(w * 0.10)
	var x1 := int(w * 0.90)
	var cloud := 0
	var blue := 0
	var total := 0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.b - c.r > 0.20:
				blue += 1
			else:
				cloud += 1
	if total == 0:
		return Vector2.ZERO
	var raw := float(cloud) / float(total)
	# Fração de céu realmente coberta, descontando a linha de base.
	var covered := clampf((raw - _baseline) / maxf(1.0 - _baseline, 1e-4),
		0.0, 1.0)
	return Vector2(covered, float(blue) / float(total))


func _interpolate(rows: Array, target: float) -> float:
	# Interpolação linear entre os dois pontos que cercam o alvo.
	for i in range(1, rows.size()):
		var a: Dictionary = rows[i - 1]
		var b: Dictionary = rows[i]
		var ca: float = float(a["cloud"])
		var cb: float = float(b["cloud"])
		if (ca - target) * (cb - target) <= 0.0 and absf(cb - ca) > 1e-6:
			var t := (target - ca) / (cb - ca)
			return lerpf(float(a["cov"]), float(b["cov"]), clampf(t, 0.0, 1.0))
	return float(rows[rows.size() - 1]["cov"])


func _settle(frames: int) -> void:
	for i in frames:
		await process_frame