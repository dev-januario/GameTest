extends SceneTree
## Capturas de VALIDAÇÃO do refinamento v1.0 (atmosfera, astronomia, iluminação
## pública e vegetação). Sempre no preset ALTO (onde os aprimoramentos vivem).
##
## Uso:
##   godot --path . --script tools/capture_refinement.gd -- --out=/tmp/ref

var _out: String = "/tmp/ref"
var _cam: Camera3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)

	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var world: ScenarioWorld = null
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		world = main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if world != null and world.data != null and world.atmosphere != null:
			break
	if world == null:
		printerr("Mundo não pronto")
		quit(1)
		return
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	world.day_night.auto_advance = false
	world.atmosphere.set_manual(true)
	# Preset ALTO: todos os aprimoramentos desta atualização.
	world.graphics.set_preset(GraphicsSettings.Preset.HIGH, false)
	# Esconde o jogador para não obstruir as capturas de céu.
	var player := main.get_node_or_null("Player") as Node3D
	if player != null:
		player.visible = false

	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.far = 2000.0
	main.add_child(cam)
	cam.make_current()
	_cam = cam

	# 1) Céu (olhando para cima, sem construções).
	cam.global_position = Vector3(0, 30, 40)
	cam.rotation = Vector3(deg_to_rad(16.0), 0.0, 0.0)
	await _settle()
	await _sky_shot("01_noon_clear", 12.0, WeatherTypes.CLEAR, 0.5)
	await _sky_shot("02_sunset_clouds", 18.1, WeatherTypes.PARTLY_CLOUDY, 0.5)
	# As noites enquadram a LUA (câmera apontada para a direção lunar real).
	await _moon_shot("03_night_full_moon", 0.0, WeatherTypes.NIGHT_CLEAR, 0.5)
	await _moon_shot("04_night_crescent", 0.0, WeatherTypes.NIGHT_CLEAR, 0.25)
	await _moon_shot("05_night_waning", 0.0, WeatherTypes.NIGHT_CLEAR, 0.75)
	await _moon_shot("06_night_new_moon", 0.0, WeatherTypes.NIGHT_CLEAR, 0.0)
	await _sky_shot("07_overcast", 13.0, WeatherTypes.OVERCAST, 0.5)
	await _sky_shot("08_day_storm", 15.0, WeatherTypes.STORM, 0.5)
	await _sky_shot("09_night_storm", 22.0, WeatherTypes.NIGHT_STORM, 0.5)
	await _sky_shot("10_clouds_cumulus", 10.0, WeatherTypes.PARTLY_CLOUDY, 0.5)

	# 2) Iluminação pública perto de edificações (vista de rua à noite).
	cam.global_position = Vector3(7.6, 2.2, 33.0)
	cam.look_at(Vector3(4.0, 1.6, 22.0), Vector3.UP)
	await _settle()
	world.day_night.set_hour(22.0)
	world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	await _settle()
	await _shot("11_lamps_near_buildings")

	# Vista da avenida iluminada, com postes e fachadas.
	cam.global_position = Vector3(-10.0, 2.4, 12.0)
	cam.look_at(Vector3(35.0, 2.8, 12.0), Vector3.UP)
	await _settle()
	await _shot("12_avenue_night")

	# 3) Vegetação em diferentes regiões (vistas aéreas oblíquas).
	var veg_views := [
		{"pos": Vector3(34.0, 26.0, 34.0), "look": Vector3(30.0, 0.0, 30.0), "tag": "13_veg_park_ne"},
		{"pos": Vector3(-34.0, 26.0, -34.0), "look": Vector3(-30.0, 0.0, -30.0), "tag": "14_veg_park_sw"},
		{"pos": Vector3(20.0, 18.0, 40.0), "look": Vector3(12.0, 0.0, 30.0), "tag": "15_veg_yards_street"},
		{"pos": Vector3(0.0, 12.0, 30.0), "look": Vector3(0.0, 0.0, 20.0), "tag": "16_veg_median"},
	]
	world.day_night.set_hour(10.5)
	world.atmosphere.set_weather(WeatherTypes.CLEAR, true)
	for v in veg_views:
		cam.global_position = v["pos"]
		cam.look_at(v["look"], Vector3.UP)
		await _settle()
		await _shot(String(v["tag"]))

	# 4) Meio-dia com céu limpo, vista de rua (integração Sol + cenário).
	cam.global_position = Vector3(-6.0, 2.0, 20.0)
	cam.look_at(Vector3(30.0, 6.0, -6.0), Vector3.UP)
	world.day_night.set_hour(12.0)
	await _settle()
	await _shot("17_street_noon")

	# 5) O SOL em close (câmera apontada para a direção real do Sol).
	var sun_shots := [
		{"h": 12.0, "w": WeatherTypes.CLEAR, "tag": "18_sun_noon"},
		{"h": 17.4, "w": WeatherTypes.CLEAR, "tag": "19_sun_golden"},
		{"h": 6.4, "w": WeatherTypes.PARTLY_CLOUDY, "tag": "20_sun_sunrise_clouds"},
		{"h": 15.0, "w": WeatherTypes.OVERCAST, "tag": "21_sun_behind_clouds"},
	]
	for s in sun_shots:
		world.day_night.set_hour(float(s["h"]))
		world.atmosphere.set_weather(String(s["w"]), true)
		await _settle()
		var sd: Vector3 = world.atmosphere._celestial["sun_dir"]
		var cp := Vector3(0, 8, 0)
		cam.global_position = cp
		cam.look_at(cp + sd * 100.0, Vector3.UP)
		await _settle()
		await _shot(String(s["tag"]))

	# 6) Vista aérea noturna: poças de luz dos postes e oclusão por fachadas.
	world.day_night.set_hour(22.0)
	world.atmosphere.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	cam.global_position = Vector3(26.0, 30.0, 26.0)
	cam.look_at(Vector3(6.0, 0.0, 18.0), Vector3.UP)
	await _settle()
	await _shot("22_aerial_night_lamps")

	# 7) Topo (ortográfica-ish) para conferir a distribuição da vegetação.
	cam.global_position = Vector3(0.0, 78.0, 0.0)
	cam.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	world.day_night.set_hour(11.0)
	world.atmosphere.set_weather(WeatherTypes.CLEAR, true)
	await _settle()
	await _shot("23_topdown_vegetation")

	quit(0)


func _settle() -> void:
	for i in 24:
		await process_frame


func _sky_shot(tag: String, hour: float, weather: String, phase: float) -> void:
	var main := root.get_child(0) as Node
	var world := main.get_node("World/CityWorld") as ScenarioWorld
	world.atmosphere.set_moon_phase(phase)
	world.day_night.set_hour(hour)
	world.atmosphere.set_weather(weather, true)
	var cam := _cam
	cam.global_position = Vector3(0, 30, 40)
	cam.rotation = Vector3(deg_to_rad(16.0), 0.0, 0.0)
	await _settle()
	await _shot(tag)


## Captura enquadrando a LUA (câmera apontada para a direção lunar real).
func _moon_shot(tag: String, hour: float, weather: String, phase: float) -> void:
	var main := root.get_child(0) as Node
	var world := main.get_node("World/CityWorld") as ScenarioWorld
	world.atmosphere.set_moon_phase(phase)
	world.day_night.set_hour(hour)
	world.atmosphere.set_weather(weather, true)
	await _settle()
	var cam := _cam
	var md: Vector3 = world.atmosphere._celestial["moon_dir"]
	var cp := Vector3(0, 8, 0)
	cam.global_position = cp
	cam.look_at(cp + md * 200.0, Vector3.UP)
	await _settle()
	await _shot(tag)


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := "%s/%s.png" % [_out, tag]
	img.save_png(path)
	print("Screenshot: ", path)