extends SceneTree
## VERIFICA a LEGIBILIDADE do personagem à noite (não pode virar silhueta).
##
## Captura o jogador visível em 3 condições noturnas e mede o contraste entre o
## corpo do personagem e o chão ao redor. Também salva os PNGs.
##
## Uso: godot --path . --script tools/check_night_playability.gd -- --out=/tmp/cnp

var _out: String = "/tmp/cnp"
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

	var player := _main.get_node_or_null("Player") as Node3D
	var spots := [
		{"p": Vector3(1.5, 0.75, 12.0), "yaw": PI, "t": "cruzamento"},
		{"p": Vector3(0.0, 0.75, 26.0), "yaw": PI, "t": "rua_longe_poste"},
		{"p": Vector3(20.0, 0.75, 9.0), "yaw": PI * 0.5, "t": "avenida_sob_poste"},
	]
	var conds := [
		{"h": 21.5, "w": "night_clear", "ph": 0.5, "t": "21h_cheia"},
		{"h": 21.5, "w": "night_clear", "ph": 0.0, "t": "21h_nova"},
		{"h": 0.0, "w": "night_storm", "ph": 0.5, "t": "00h_tempestade"},
	]
	for c in conds:
		_world.day_night.set_hour(float(c["h"]))
		_world.atmosphere.set_weather(String(c["w"]), true)
		_world.atmosphere.set_moon_phase(float(c["ph"]))
		for s in spots:
			player.global_position = s["p"]
			player.rotation.y = float(s["yaw"])
			for i in 90:
				await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			var tag := "%s_%s" % [String(c["t"]), String(s["t"])]
			img.save_png("%s/%s.png" % [_out, tag])
			# Contraste personagem × chão: mede o centro da tela (corpo) e uma
			# faixa de chão imediatamente ao lado.
			var w := img.get_width()
			var h := img.get_height()
			var body := _region(img, 0.44, 0.56, 0.42, 0.70)
			var ground := _region(img, 0.20, 0.34, 0.60, 0.80)
			var ratio := body / maxf(ground, 1e-4)
			print("[CNP] %-26s corpo=%.3f chão=%.3f razão=%.2f" % [
				tag, body, ground, ratio])
	print("[CNP] done -> ", _out)
	quit(0)


func _region(img: Image, fx0: float, fx1: float, fy0: float, fy1: float) -> float:
	var s := 0.0
	var n := 0
	for y in range(int(img.get_height() * fy0), int(img.get_height() * fy1), 2):
		for x in range(int(img.get_width() * fx0), int(img.get_width() * fx1), 2):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / float(maxi(n, 1))