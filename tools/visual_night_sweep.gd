extends SceneTree
## VALIDAÇÃO VISUAL 360° da iluminação noturna (câmera real do jogador).
##
## Percorre 5 posições × 8 direções (360°) × 3 fases lunares e:
##   • salva PNGs (para inspeção);
##   • mede a energia de FAIXAS (2ª derivada do perfil de linhas e colunas);
##   • mede a luminância do chão longe e dentro das poças.
## Também valida a transição dia→noite (17h..20h) e a entrada/saída do pool
## de luzes ao caminhar (sem "pop" de brilho).
##
## Uso: godot --path . --script tools/visual_night_sweep.gd -- --out=/tmp/vns

var _out: String = "/tmp/vns"
var _main: Node
var _world: ScenarioWorld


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
	if _world == null:
		printerr("[VNS] mundo não pronto")
		quit(1)
		return
	var loading := _main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	_world.day_night.auto_advance = false
	_world.atmosphere.set_manual(true)
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)

	var player := _main.get_node_or_null("Player") as Node3D
	var positions := [
		{"p": Vector3(1.5, 0.75, 12.0), "t": "cruzamento"},
		{"p": Vector3(0.0, 0.75, 30.0), "t": "rua"},
		{"p": Vector3(20.0, 0.75, 9.0), "t": "avenida"},
		{"p": Vector3(-20.0, 0.75, -9.0), "t": "avenida_oeste"},
		{"p": Vector3(4.0, 0.75, 40.0), "t": "praca"},
	]
	var phases := [
		{"v": 0.0, "t": "nova"},
		{"v": CelestialSystem.CRESCENT_PHASE, "t": "crescente"},
		{"v": 0.5, "t": "cheia"},
	]
	_world.day_night.set_hour(21.5)
	_world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)

	var worst_band := 0.0
	var worst_tag := ""
	var far_acc := 0.0
	var far_n := 0
	var pool_acc := 0.0
	var pool_n := 0
	for ph in phases:
		_world.atmosphere.set_moon_phase(float(ph["v"]))
		for pos in positions:
			player.global_position = pos["p"]
			for yaw_i in 8:
				player.rotation.y = TAU * float(yaw_i) / 8.0
				for i in 26:
					await process_frame
				await RenderingServer.frame_post_draw
				var img: Image = root.get_texture().get_image()
				var tag := "%s_%s_y%d" % [String(ph["t"]), String(pos["t"]), yaw_i]
				img.save_png("%s/%s.png" % [_out, tag])
				var r := _metrics(img)
				if float(r["band"]) > worst_band:
					worst_band = float(r["band"])
					worst_tag = tag
				far_acc += float(r["far"])
				far_n += 1
				pool_acc += float(r["pool"])
				pool_n += 1
	print("[VNS] 360°: pior faixa=%.4f (%s) · chão longe=%.4f · na poça=%.4f" % [
		worst_band, worst_tag, far_acc / float(maxi(far_n, 1)),
		pool_acc / float(maxi(pool_n, 1))])

	# Transição dia → noite (a rampa não pode dar "pop").
	print("[VNS] --- rampa 16h..20h ---")
	player.global_position = Vector3(0.0, 0.75, 26.0)
	player.rotation.y = PI
	var prev := -1.0
	for h in [16.0, 17.0, 17.5, 18.0, 18.5, 19.0, 19.5, 20.0]:
		_world.day_night.set_hour(h)
		for i in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		var img2: Image = root.get_texture().get_image()
		var l := _luma(img2)
		var jump := absf(l - prev) if prev >= 0.0 else 0.0
		print("[VNS] h=%.1f luma=%.4f  salto=%.4f" % [h, l, jump])
		prev = l

	# Caminhada: o pool de luzes reais troca de postes. Não pode haver "pop".
	print("[VNS] --- caminhada (pool) ---")
	_world.day_night.set_hour(21.5)
	_world.atmosphere.set_moon_phase(0.5)
	var walk_prev := -1.0
	var max_jump := 0.0
	for step in 24:
		player.global_position = Vector3(1.5, 0.75, 44.0 - float(step) * 1.5)
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		var img3: Image = root.get_texture().get_image()
		var l3 := _luma(img3)
		if walk_prev >= 0.0:
			max_jump = maxf(max_jump, absf(l3 - walk_prev))
		walk_prev = l3
	print("[VNS] maior salto de luminância ao caminhar: %.4f" % max_jump)
	print("[VNS] done -> ", _out)
	quit(0)


func _luma(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(int(img.get_height() * 0.55), int(img.get_height() * 0.95), 3):
		for x in range(int(img.get_width() * 0.30), int(img.get_width() * 0.70), 3):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / float(maxi(n, 1))


## Faixas (2ª derivada, linhas e colunas) + luminância longe/perto de poste.
func _metrics(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := int(w * 0.28)
	var x1 := int(w * 0.72)
	var y0 := int(h * 0.45)
	var y1 := int(h * 0.95)
	var rows: Array[float] = []
	var cols: Array[float] = []
	var lum := 0.0
	var n := 0
	for y in range(y0, y1):
		var s := 0.0
		var m := 0
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			var v := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			s += v
			lum += v
			m += 1
			n += 1
		rows.append(s / float(m))
	for x in range(x0, x1):
		var s2 := 0.0
		var m2 := 0
		for y in range(y0, y1, 2):
			var c2 := img.get_pixel(x, y)
			s2 += 0.2126 * c2.r + 0.7152 * c2.g + 0.0722 * c2.b
			m2 += 1
		cols.append(s2 / float(m2))
	var luma := lum / float(maxi(n, 1))
	var band := maxf(_band(rows), _band(cols)) / maxf(luma, 1e-3)
	# Longe/perto de poste pelo unproject da câmera atual.
	var cam := root.get_viewport().get_camera_3d() if root.get_viewport() != null else null
	var far := 0.0
	var fn := 0
	var pool := 0.0
	var pn := 0
	if cam != null:
		var lights := _world.get_node_or_null("ScenarioLights") as ScenarioLights
		var origin := cam.global_position
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 1e-5 and lights != null:
			fwd = fwd.normalized()
			var right := Vector3(fwd.z, 0.0, -fwd.x)
			for dz in range(5, 46, 3):
				for dx in range(-10, 11, 5):
					var p := origin + fwd * float(dz) + right * float(dx)
					p.y = 0.03
					var sp := cam.unproject_position(p)
					if sp.x < 0 or sp.y < 0 or sp.x >= w - 1 or sp.y >= h - 1:
						continue
					var best := 1e9
					for head in lights._heads:
						best = minf(best, Vector2(p.x - head.x, p.z - head.z).length())
					var c := img.get_pixel(int(sp.x), int(sp.y))
					var v := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
					if best > 14.0:
						far += v
						fn += 1
					elif best < 5.0:
						pool += v
						pn += 1
	return {"band": band, "far": far / float(maxi(fn, 1)),
		"pool": pool / float(maxi(pn, 1))}


func _band(p: Array[float]) -> float:
	var b := 0.0
	for i in range(1, p.size() - 1):
		b += absf(p[i - 1] - 2.0 * p[i] + p[i + 1])
	return b / float(maxi(p.size() - 2, 1))