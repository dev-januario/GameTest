extends SceneTree
## Captura telas do sistema atmosférico em horários e climas escolhidos.
##
## Uso:
##   godot --path . --script tools/capture_atmosphere.gd -- --out=/tmp/atmo [--all]
##
## Sem `--all`, gera um conjunto padrão de cenas (amanhecer, meio-dia, pôr do
## sol, noite estrelada, tempestade). Com `--all`, percorre todos os presets de
## clima. Requer display real (não funciona em --headless: não há framebuffer).

var _out: String = "/tmp/atmo"
var _all: bool = false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--all":
			_all = true

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)

	# Espera o cenário e o sistema atmosférico ficarem prontos.
	var world: ScenarioWorld = null
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		world = main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if world != null and world.data != null and world.atmosphere != null:
			break
	if world == null or world.atmosphere == null:
		printerr("Mundo/atmosfera não prontos")
		quit(1)
		return

	# Esconde a tela de carregamento e libera o relógio manualmente.
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	var dn := world.day_night
	dn.auto_advance = false
	world.atmosphere.set_manual(true)

	# Deixa o mundo estabilizar (materiais, luzes, partículas).
	for i in 40:
		await process_frame

	if _all:
		for id in WeatherTypes.all_ids():
			world.atmosphere.set_weather(String(id), true)
			# Hora coerente com o período da condição.
			var night := bool(WeatherTypes.get_preset(String(id))["night_only"])
			dn.set_hour(22.0 if night else 12.5)
			for i in 8:
				await process_frame
			await _shot("%s_%s" % [_out, String(id)])
	else:
		# Conjunto narrativo de cenas.
		var scenes := [
			{"h": 6.2, "w": WeatherTypes.CLEAR, "tag": "dawn"},
			{"h": 12.0, "w": WeatherTypes.PARTLY_CLOUDY, "tag": "noon"},
			{"h": 18.3, "w": WeatherTypes.CLEAR, "tag": "sunset"},
			{"h": 22.0, "w": WeatherTypes.NIGHT_CLEAR, "tag": "night_clear"},
			{"h": 22.0, "w": WeatherTypes.STORM, "tag": "storm"},
			{"h": 7.0, "w": WeatherTypes.MORNING_FOG, "tag": "fog"},
		]
		for s in scenes:
			dn.set_hour(float(s["h"]))
			world.atmosphere.set_weather(String(s["w"]), true)
			for i in 24:
				await process_frame
			await _shot("%s_%s" % [_out, String(s["tag"])])

	quit(0)


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err := img.save_png(path + ".png")
	if err == OK:
		print("Screenshot: ", path, ".png (", img.get_width(), "x", img.get_height(), ")")
	else:
		printerr("Falha ao salvar ", path, ": ", err)