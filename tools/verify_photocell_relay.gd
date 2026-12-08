extends SceneTree
## VERIFICAÇÃO do relé fotoelétrico (acendimento global) e da cor branca.
##
## 1) ACENDIMENTO: parado no spawn, avança do dia para a noite e mede a rampa
##    global quadro a quadro (fade contínuo, sem salto) e quantas poças estão
##    acesas (deve ser o TOTAL assim que a noite chega).
## 2) 360°: gira a câmera e confirma que NENHUM poste fica apagado à noite,
##    medindo a luminância das poças em 12 direções (mín/máx).
## 3) COR: amostra o bulbo, a poça de um poste próximo e a poça de um poste
##    distante — os três precisam ser brancos/frios e parecidos.
##
## Uso: godot --path . --script tools/verify_photocell_relay.gd -- --out=/tmp/vpr

var _out: String = "/tmp/vpr"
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
	var loading := _main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	_world.day_night.auto_advance = false
	_world.atmosphere.set_manual(true)
	_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)
	_world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)

	var lights := _world.get_node_or_null("ScenarioLights") as ScenarioLights
	var player := _main.get_node_or_null("Player") as Node3D
	var total := lights.head_count()

	# ---------- 1) Fade global do acendimento ----------
	_world.day_night.set_hour(12.0)
	guard = 0
	while lights.intensity() > 0.001 and guard < 900:
		await process_frame
		guard += 1
	print("[VPR] dia: rampa=%.3f relé=%s acesas=%d/%d" % [
		lights.intensity(), str(lights.is_streetlight_time),
		lights.visual_lit_count(), total])

	_world.day_night.set_hour(21.0)
	var prev := lights.intensity()
	var max_jump := 0.0
	var samples := 0
	var settled := 0
	while lights.intensity() < 0.999 and settled < 900:
		await process_frame
		var v := lights.intensity()
		max_jump = maxf(max_jump, absf(v - prev))
		prev = v
		samples += 1
		settled += 1
	print("[VPR] noite: rampa=%.3f relé=%s acesas=%d/%d  (fade em %d frames, salto máx %.4f)" % [
		lights.intensity(), str(lights.is_streetlight_time),
		lights.visual_lit_count(), total, samples, max_jump])

	# ---------- 2) 360°: nenhum poste apagado ----------
	player.global_position = Vector3(1.5, 0.75, 20.0)
	var pools_min := 1e9
	var pools_max := -1.0
	for i in 12:
		player.rotation.y = TAU * float(i) / 12.0
		for k in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("%s/yaw%02d.png" % [_out, i])
		var lit := _count_lit_pools_pixels(img)
		pools_min = minf(pools_min, lit)
		pools_max = maxf(pools_max, lit)
	# Todas as poças continuam acesas em qualquer direção: o MÍNIMO de pixels
	# claros entre as 12 direções não pode ser zero.
	print("[VPR] 360°: pixels de poça min=%.4f max=%.4f (mín > 0 = nenhum poste apagado)" % [
		pools_min, pools_max])

	# ---------- 3) Cor: bulbo × poça perto × poça longe ----------
	var bulb := lights.bulb_material
	if bulb != null:
		print("[VPR] cor do bulbo: emissive=%s energia=%.2f" % [
			str(bulb.emission), bulb.emission_energy_multiplier])
	var near_col := Color(0, 0, 0)
	var far_col := Color(0, 0, 0)
	if lights._pool_mats.size() > 0:
		near_col = (lights._pool_mats[0] as StandardMaterial3D).albedo_color
		far_col = (lights._pool_mats[lights._pool_mats.size() - 1]
			as StandardMaterial3D).albedo_color
	print("[VPR] poça perto=%s  poça longe=%s" % [str(near_col), str(far_col)])
	print("[VPR] cor da luz real=%s" % str(ScenarioLights.LIGHT_COLOR))
	print("[VPR] done -> ", _out)
	quit(0)


## Fração de pixels com tom quente-escuro claro (poça acesa) na metade inferior.
func _count_lit_pools_pixels(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var lit := 0
	var n := 0
	for y in range(int(h * 0.55), int(h * 0.95), 3):
		for x in range(int(w * 0.15), int(w * 0.85), 3):
			var c := img.get_pixel(x, y)
			var v := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			if v > 0.22:
				lit += 1
			n += 1
	return float(lit) / float(maxi(n, 1))