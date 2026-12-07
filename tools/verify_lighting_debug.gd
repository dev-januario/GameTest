extends SceneTree
## VERIFICA o MODO DEBUG DE ILUMINAÇÃO (F2) de ponta a ponta.
##
## Exercita `LightingDebug.toggle_index()` para cada fonte, confirma que o
## efeito aparece no render (muda a luminância) e que `restore_all()` volta ao
## estado original. Também imprime as linhas do HUD.
##
## Uso: godot --path . --script tools/verify_lighting_debug.gd -- --out=/tmp/vld

var _out: String = "/tmp/vld"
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
	_world.day_night.set_hour(21.5)
	_world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	_world.atmosphere.set_moon_phase(0.5)

	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false
		player.set_physics_process(false)
		var pcam := _find_cam(player)
		if pcam != null:
			pcam.current = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_cam.far = 300.0
	_main.add_child(_cam)
	_cam.global_position = Vector3(1.5, 1.6, 13.0)
	_cam.look_at(Vector3(1.5, 0.85, -22.0), Vector3.UP)
	for i in 40:
		_cam.make_current()
		await process_frame

	var ld: LightingDebug = _world.lighting_debug
	if ld == null:
		printerr("[VLD] LightingDebug ausente")
		quit(1)
		return
	print("[VLD] modo desligado por padrão: ", not ld.enabled)
	ld.enabled = true
	ld.restore_all()
	# A amostragem do chão roda a cada 0,75 s (≈45 frames a 60 FPS). Espera
	# o suficiente para ela acontecer pelo menos uma vez.
	await _settle(120)
	var base := await _shot("00_base")

	var names := {
		1: "sol", 2: "lua", 3: "ambiente", 4: "postes", 5: "sombra_sol",
		6: "sombra_poste", 7: "nevoa", 8: "grade", 9: "glow",
	}
	for i in [1, 2, 3, 4, 5, 6, 7, 8, 9]:
		ld.toggle_index(i)
		var v := await _shot("%02d_off_%s" % [i, String(names[i])])
		var delta := absf(v - base)
		print("[VLD] %-14s OFF: luma=%.4f (delta %.4f)" % [
			String(names[i]), v, delta])
		ld.toggle_index(i)   # volta ao normal
		await _settle(4)
	ld.restore_all()
	var restored := await _shot("99_restored")
	print("[VLD] restaurado: luma=%.4f (base %.4f, delta %.5f)" % [
		restored, base, absf(restored - base)])

	# Linhas do HUD.
	ld.toggle_index(1)   # desliga o Sol para ver o texto refletir
	await _settle(6)
	print("[VLD] --- HUD ---")
	for line in ld.hud_lines():
		print("[VLD] ", line)
	ld.restore_all()
	print("[VLD] done -> ", _out)
	quit(0)


func _settle(n: int) -> void:
	for i in n:
		_cam.make_current()
		await process_frame


func _shot(tag: String) -> float:
	_cam.make_current()
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, tag])
	var s := 0.0
	var n := 0
	for y in range(int(img.get_height() * 0.45), int(img.get_height() * 0.95), 3):
		for x in range(int(img.get_width() * 0.30), int(img.get_width() * 0.70), 3):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / float(maxi(n, 1))


func _find_cam(n: Node) -> Camera3D:
	if n is Camera3D:
		return n
	for c in n.get_children():
		var r := _find_cam(c)
		if r != null:
			return r
	return null