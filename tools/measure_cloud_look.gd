extends SceneTree
## Mede a APARÊNCIA das nuvens: sombras, brancura e agrupamento.
##
## Para cada clima, captura o céu (câmera a 28° de elevação) e reporta:
##   * luma_p10/p50/p90 dos pixels de nuvem  -> quão escura é a sombra
##   * razao_sombra = p10/p90                -> contraste interno (baixo = chapado)
##   * sat_p50 (saturação HSV)               -> quão cinza (alto = cinza, baixo = branco)
##   * componentes_conectados                -> agrupamento (poucos = bloco único)
##   * fracao_maior_componente               -> quão "junto" está
##
## Uso: godot --path . --script tools/measure_cloud_look.gd -- --out=/tmp/mcl

var _out: String = "/tmp/mcl"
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
		var pc := _find_cam(player)
		if pc != null:
			pc.current = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 2000.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(0.0, 55.0, 0.0)
	_cam.rotation = Vector3(deg_to_rad(28.0), 0.0, 0.0)

	print("[MCL] === DIA (12h) ===")
	var base_day: Image = await _grab("clear", 12.0)
	for id in ["partly_cloudy", "overcast", "rain"]:
		var img: Image = await _grab(id, 12.0)
		_report(id, img, base_day)

	print("[MCL] === NOITE (23h) ===")
	var base_night: Image = await _grab("night_clear", 23.0)
	for id in ["night_partly_cloudy", "night_overcast", "night_rain"]:
		var img2: Image = await _grab(id, 23.0)
		_report(id, img2, base_night)
	print("[MCL] done -> ", _out)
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


func _report(id: String, img: Image, base: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := int(w * 0.12)
	var x1 := int(w * 0.88)
	var y0 := int(h * 0.08)
	var y1 := int(h * 0.55)

	# Duas máscaras:
	#   mask     = qualquer pixel de nuvem (inclui BORDA, que se mistura com o
	#              azul do céu e por isso é muito saturada);
	#   mask_core= só o NÚCLEO (bem mais claro que o céu limpo).
	#
	# Medir a saturação na máscara inteira dava número enganoso: as bordas
	# azuladas dominavam a estatística e a nuvem parecia "cinza" quando o
	# núcleo já era branco. A cor da nuvem se julga pelo NÚCLEO.
	var mask: Array[bool] = []
	var mask_core: Array[bool] = []
	mask.resize(w * h)
	mask_core.resize(w * h)
	mask.fill(false)
	mask_core.fill(false)
	var lumas: Array[float] = []
	var sats: Array[float] = []
	var core_lumas: Array[float] = []
	var core_sats: Array[float] = []
	var core_diff := 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			var a := img.get_pixel(x, y)
			var b := base.get_pixel(x, y)
			var la := 0.2126 * a.r + 0.7152 * a.g + 0.0722 * a.b
			var lb := 0.2126 * b.r + 0.7152 * b.g + 0.0722 * b.b
			var d := la - lb
			if absf(d) > 0.012:
				mask[y * w + x] = true
				lumas.append(la)
				sats.append(_sat(a))
				# Núcleo: claramente mais claro que o céu (não é borda).
				if d > 0.10:
					mask_core[y * w + x] = true
					core_lumas.append(la)
					core_sats.append(_sat(a))
					core_diff += 1
	if lumas.size() < 50:
		print("[MCL] %-22s (poucas nuvens)" % id)
		return
	lumas.sort()
	core_lumas.sort()
	core_sats.sort()
	var p10 := lumas[int(lumas.size() * 0.10)]
	var p90 := lumas[int(lumas.size() * 0.90)]
	var sat_all := sats[int(sats.size() * 0.50)]
	var sat_core := (core_sats[int(core_sats.size() * 0.50)]
		if core_sats.size() > 20 else -1.0)
	var core_p50 := (core_lumas[int(core_lumas.size() * 0.50)]
		if core_lumas.size() > 20 else -1.0)

	# Agrupamento medido no NÚCLEO (bordas finas conectam tudo artificialmente).
	var labels := _components(mask_core if core_diff > 200 else mask,
		w, h, x0, x1, y0, y1)
	var biggest: float = 0.0
	for v in labels:
		biggest = maxf(biggest, v)
	var total: float = 0.0
	for v in labels:
		total += v

	print("[MCL] %-22s sombra/topo=%.2f  sat_borda=%.3f  sat_NUCLEO=%.3f  "
		% [id, p10 / maxf(p90, 1e-4), sat_all, sat_core]
		+ "nucleo_luma=%.3f  nuvens=%d  maior=%.0f%%"
		% [core_p50, labels.size(),
		100.0 * biggest / maxf(total, 1e-4)])
	# Sombreamento REAL dentro do núcleo (o p10 global mede BORDA, não sombra).
	if core_lumas.size() > 20:
		var c10 := core_lumas[int(core_lumas.size() * 0.10)]
		var c90 := core_lumas[int(core_lumas.size() * 0.90)]
		print("[MCL] %-22s   -> dentro do núcleo: p10=%.3f p90=%.3f  "
			% ["", c10, c90]
			+ "sombra/topo=%.2f  (1.0 = sem sombra)" % (c10 / maxf(c90, 1e-4)))


func _sat(c: Color) -> float:
	var mx := maxf(c.r, maxf(c.g, c.b))
	var mn := minf(c.r, minf(c.g, c.b))
	return 0.0 if mx <= 0.0 else (mx - mn) / mx


## Conta componentes conectados e devolve as áreas normalizadas (ordenadas).
func _components(mask: Array[bool], w: int, h: int,
		x0: int, x1: int, y0: int, y1: int) -> Array[float]:
	var seen: Array[bool] = []
	seen.resize(w * h)
	seen.fill(false)
	var areas: Array[float] = []
	var stack: Array[int] = []
	for y in range(y0, y1):
		for x in range(x0, x1):
			var idx := y * w + x
			if not mask[idx] or seen[idx]:
				continue
			var count := 0
			stack.clear()
			stack.append(idx)
			seen[idx] = true
			while not stack.is_empty():
				var cur: int = stack.pop_back()
				count += 1
				var cy := cur / w
				var cx := cur % w
				for d in [Vector2i(1, 0), Vector2i(-1, 0),
						Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = cx + d.x
					var ny: int = cy + d.y
					if nx < x0 or nx >= x1 or ny < y0 or ny >= y1:
						continue
					var ni := ny * w + nx
					if mask[ni] and not seen[ni]:
						seen[ni] = true
						stack.append(ni)
			if count >= 30:
				areas.append(float(count))
	areas.sort()
	areas.reverse()
	return areas


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null