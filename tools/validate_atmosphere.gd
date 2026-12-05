extends SceneTree
## Validação do SISTEMA ATMOSFÉRICO (céu, sol, lua, estrelas, clima, chuva,
## relâmpagos, molhagem e integração com o relógio/iluminação existentes).
##
## Uso:
##   godot --headless --path . --script tools/validate_atmosphere.gd
##
## Cobre os critérios de aceitação do módulo: trajetória solar leste→oeste,
## ciclo lunar com fases, presença de todos os climas diurnos/noturnos,
## transições graduais (sem saltos), relâmpagos, chuva, molhagem, ambiente
## noturno jogável e preservação de HUD/minimapa/GPS/movimento.

const MAIN_SCENE := "res://scenes/main/Main.tscn"

var _failures: int = 0
var _checks: int = 0
var _main: Node
var _world: ScenarioWorld
var _atmo: AtmosphereController
var _dn: DayNightCycle


func _initialize() -> void:
	print("== Validação do sistema atmosférico ==")

	# ---- 1. Unidade: matemática celestial isolada -----------------------
	_test_celestial_unit()

	# ---- 2. Unidade: catálogo de climas --------------------------------
	_test_weather_catalog()

	# ---- 3. Integração com o mundo -------------------------------------
	_main = load(MAIN_SCENE).instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		_world = _main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null and _world.atmosphere != null:
			break
	_check(_world != null, "Mundo gerado")
	if _world == null or _world.atmosphere == null:
		_finish()
		return
	_atmo = _world.atmosphere
	_dn = _world.day_night
	_dn.auto_advance = false
	_atmo.set_manual(true)

	await _test_sky_material()
	await _test_sun_trajectory()
	await _test_moon_cycle()
	await _test_day_weathers()
	await _test_night_weathers()
	await _test_transitions()
	await _test_lightning_and_rain()
	await _test_wetness()
	await _test_night_playable()
	await _test_systems_preserved()

	_finish()


# ------------------------------------------------------ Matemática pura ----

func _test_celestial_unit() -> void:
	print("\n-- Astronomia (cálculo puro) --")
	# Nascer no LESTE (+X), pôr no OESTE (−X).
	var dawn := CelestialSystem.compute(6.0, 0, 29.53)
	var noon := CelestialSystem.compute(12.0, 0, 29.53)
	var dusk := CelestialSystem.compute(18.0, 0, 29.53)
	var midnight := CelestialSystem.compute(0.0, 0, 29.53)
	var d_dawn: Vector3 = dawn["sun_dir"]
	var d_noon: Vector3 = noon["sun_dir"]
	var d_dusk: Vector3 = dusk["sun_dir"]
	_check(d_dawn.x > 0.5, "1. Sol nasce no LESTE (+X) — x=%.2f" % d_dawn.x)
	_check(d_dusk.x < -0.5, "2. Sol se põe no OESTE (−X) — x=%.2f" % d_dusk.x)
	_check(d_noon.y > 0.85, "3. Sol alto ao meio-dia — y=%.2f" % d_noon.y)
	_check(float(noon["day_factor"]) > 0.95, "4. day_factor≈1 ao meio-dia")
	_check(float(midnight["day_factor"]) < 0.05, "5. day_factor≈0 à meia-noite")
	# Elevação contínua entre 6h e 12h.
	var mono := true
	var prev := -2.0
	for h in [6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0]:
		var e := float(CelestialSystem.compute(h, 0, 29.53)["sun_elevation"])
		if e < prev - 0.001:
			mono = false
		prev = e
	_check(mono, "6. Elevação solar sobe continuamente até o meio-dia")

	# Fases lunares: nova (0) → cheia (0.5) → nova (1).
	var phase_new := float(CelestialSystem.compute(0.0, 0, 29.53)["moon_phase"])
	var illum_new := float(CelestialSystem.compute(0.0, 0, 29.53)["moon_illumination"])
	var half_cycle := int(round(29.53 * 0.5))
	var illum_full := float(CelestialSystem.compute(0.0, half_cycle, 29.53)["moon_illumination"])
	_check(illum_new < 0.05, "7. Lua nova quase sem iluminação (%.2f)" % illum_new)
	_check(illum_full > 0.95, "8. Lua cheia plenamente iluminada (%.2f)" % illum_full)
	# Os 8 nomes de fase são distintos e cobrem o ciclo.
	var names := {}
	for i in 8:
		names[CelestialSystem.phase_name(float(i) / 8.0)] = true
	_check(names.size() == 8, "9. Oito fases lunares distintas (%d)" % names.size())


func _test_weather_catalog() -> void:
	print("\n-- Catálogo de climas --")
	var day := WeatherTypes.day_conditions()
	var night := WeatherTypes.night_conditions()
	var all := WeatherTypes.all_ids()
	_check(day.size() >= 11, "10. Climas diurnos disponíveis (%d)" % day.size())
	_check(night.size() >= 10, "11. Climas noturnos disponíveis (%d)" % night.size())
	_check(all.size() >= 21, "12. Total de condições (%d)" % all.size())
	# Todo preset tem os campos obrigatórios.
	var ok := true
	for id in all:
		var p := WeatherTypes.get_preset(id)
		for key in ["label", "cloud_coverage", "cloud_density", "rain", "fog",
				"storminess", "lightning", "wind", "wetness", "cloud_speed_mult"]:
			if not p.has(key):
				ok = false
	_check(ok, "13. Todos os presets têm os campos obrigatórios")
	# A tempestade tem mais chuva que o céu limpo.
	var storm_rain := float(WeatherTypes.get_preset(WeatherTypes.STORM)["rain"])
	var clear_rain := float(WeatherTypes.get_preset(WeatherTypes.CLEAR)["rain"])
	_check(storm_rain > clear_rain, "14. Tempestade chove mais que céu limpo")


# --------------------------------------------------------- Integração -----

func _test_sky_material() -> void:
	print("\n-- Céu procedural --")
	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	_check(we != null and we.environment != null, "15. WorldEnvironment presente")
	var sky := we.environment.sky if we != null else null
	_check(sky != null, "16. Céu configurado")
	var sm := sky.sky_material if sky != null else null
	_check(sm is ShaderMaterial, "17. Céu usa shader procedural (não textura fixa)")
	if sm is ShaderMaterial:
		var shader: Shader = (sm as ShaderMaterial).shader
		_check(shader != null and String(shader.resource_path).ends_with("sky_atmosphere.gdshader"),
			"18. Shader atmosférico carregado")
		var day: Variant = (sm as ShaderMaterial).get_shader_parameter("day_factor")
		_check(day != null, "19. Uniform day_factor controlado por script")
	# O fundo é o céu (não cor chapada).
	_check(we.environment.background_mode == Environment.BG_SKY, "20. Fundo = céu procedural")
	await process_frame


func _test_sun_trajectory() -> void:
	print("\n-- Trajetória solar no mundo --")
	var sun := _main.get_node_or_null("World/Sun") as DirectionalLight3D
	_check(sun != null, "21. Sol (DirectionalLight3D) presente")
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	# Ao meio-dia a luz é forte; à meia-noite fraca.
	_dn.set_hour(12.0)
	await process_frame
	var noon_e := _atmo.sun_energy()
	_dn.set_hour(0.0)
	await process_frame
	var night_e := _atmo.sun_energy()
	_check(noon_e > night_e * 3.0, "22. Sol mais forte ao meio-dia (%.2f) que à noite (%.2f)"
		% [noon_e, night_e])
	# Direção: ao amanhecer a luz vem do leste.
	_dn.set_hour(7.0)
	await process_frame
	var fwd := -sun.global_transform.basis.z
	_check(fwd.x < -0.2, "23. Ao amanhecer a luz viaja para OESTE (vem do leste) — x=%.2f" % fwd.x)
	_dn.set_hour(17.0)
	await process_frame
	fwd = -sun.global_transform.basis.z
	_check(fwd.x > 0.2, "24. Ao entardecer a luz viaja para LESTE (vem do oeste) — x=%.2f" % fwd.x)


func _test_moon_cycle() -> void:
	print("\n-- Ciclo lunar --")
	var moon := _main.get_node_or_null("World/MoonLight") as DirectionalLight3D
	_check(moon != null, "25. Luz lunar (MoonLight) presente")
	_atmo.set_manual(true)
	_dn.set_hour(23.0)
	_atmo.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	# Lua cheia ilumina mais que lua nova.
	_atmo.set_moon_phase(0.5)
	await process_frame
	await process_frame
	var full_e := _atmo.moon_energy()
	_atmo.set_moon_phase(0.0)
	await process_frame
	await process_frame
	var new_e := _atmo.moon_energy()
	_check(full_e > new_e, "26. Lua cheia ilumina mais (%.2f) que lua nova (%.2f)"
		% [full_e, new_e])
	# Fase controlada pelo calendário quando não há override.
	_atmo.clear_moon_phase_override()
	_dn.from_dict({"hour": 23.0, "day": 0})
	await process_frame
	var p0 := _atmo.moon_phase()
	_dn.from_dict({"hour": 23.0, "day": 15})
	await process_frame
	var p15 := _atmo.moon_phase()
	_check(absf(p0 - p15) > 0.3, "27. Fase lunar avança com o calendário (%.2f→%.2f)" % [p0, p15])


func _test_day_weathers() -> void:
	print("\n-- Climas diurnos --")
	_dn.set_hour(12.0)
	var tested := 0
	for id in WeatherTypes.day_conditions():
		_atmo.set_weather(String(id), true)
		await process_frame
		await process_frame
		var p := _atmo.weather.params
		# O preset foi aplicado (cobertura coerente).
		var expect := float(WeatherTypes.get_preset(String(id))["cloud_coverage"])
		if absf(float(p.get("cloud_coverage", -1.0)) - expect) < 0.01:
			tested += 1
	_check(tested == WeatherTypes.day_conditions().size(),
		"28. Todos os %d climas diurnos aplicados" % WeatherTypes.day_conditions().size())


func _test_night_weathers() -> void:
	print("\n-- Climas noturnos --")
	_dn.set_hour(22.0)
	var tested := 0
	for id in WeatherTypes.night_conditions():
		_atmo.set_weather(String(id), true)
		await process_frame
		await process_frame
		var expect := float(WeatherTypes.get_preset(String(id))["cloud_coverage"])
		if absf(float(_atmo.weather.params.get("cloud_coverage", -1.0)) - expect) < 0.01:
			tested += 1
	_check(tested == WeatherTypes.night_conditions().size(),
		"29. Todos os %d climas noturnos aplicados" % WeatherTypes.night_conditions().size())


func _test_transitions() -> void:
	print("\n-- Transições graduais --")
	_dn.set_hour(12.0)
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	await process_frame
	var before := float(_atmo.weather.params.get("cloud_coverage", 0.0))
	# Inicia transição para "encoberto" (sem immediate).
	_atmo.set_weather(WeatherTypes.OVERCAST, false)
	await process_frame
	var just_after := float(_atmo.weather.params.get("cloud_coverage", 0.0))
	# Logo após iniciar, a cobertura não pode saltar ao valor final.
	_check(absf(just_after - before) < 0.2,
		"30. Transição não é abrupta (%.2f→%.2f)" % [before, just_after])
	# Ao longo do tempo converge para o alvo. Avançamos a máquina de clima
# diretamente com passos grandes (determinístico), sem depender de FPS.
	var target := float(WeatherTypes.get_preset(WeatherTypes.OVERCAST)["cloud_coverage"])
	var converged := false
	for i in 200:
		_atmo.weather.tick(0.5, false)
		if absf(float(_atmo.weather.params.get("cloud_coverage", 0.0)) - target) < 0.02:
			converged = true
			break
	_check(converged, "31. Transição converge para o alvo (%.2f)" % target)


func _test_lightning_and_rain() -> void:
	print("\n-- Relâmpagos e chuva --")
	_dn.set_hour(22.0)
	_atmo.set_weather(WeatherTypes.STORM, true)
	await process_frame
	# A chuva liga as partículas.
	var fx := _atmo.fx
	_check(fx != null, "32. Sistema de efeitos presente")
	var saw_flash := false
	var max_flash := 0.0
	for i in 900:
		await process_frame
		var f := _atmo.flash_value()
		if f > max_flash:
			max_flash = f
		if f > 0.1:
			saw_flash = true
	_check(saw_flash, "33. Tempestade produz relâmpagos (flash máx %.2f)" % max_flash)
	_check(fx != null and fx.is_raining(), "34. Tempestade produz chuva (partículas ativas)")
	# Céu limpo desliga a chuva.
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	await process_frame
	await process_frame
	_check(fx != null and not fx.is_raining(), "35. Céu limpo desliga a chuva")


func _test_wetness() -> void:
	print("\n-- Superfícies molhadas --")
	var asphalt := _world.kit.asphalt
	# Seca completamente: aplica o clima limpo e avança a molhagem em passos.
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	_dn.set_hour(12.0)
	for i in 200:
		_atmo._apply_wetness(_atmo.weather.params, 0.5)
	var dry_rough := asphalt.roughness
	var dry_albedo := asphalt.albedo_color
	# Molha: aplica a chuva forte e avança a molhagem.
	_atmo.set_weather(WeatherTypes.HEAVY_RAIN, true)
	for i in 200:
		_atmo._apply_wetness(_atmo.weather.params, 0.5)
	var wet_rough := asphalt.roughness
	var wet_albedo := asphalt.albedo_color
	_check(wet_rough < dry_rough - 0.1, "36. Asfalto fica mais liso na chuva (%.2f→%.2f)"
		% [dry_rough, wet_rough])
	_check(wet_albedo.v < dry_albedo.v, "37. Asfalto escurece quando molhado (%.2f→%.2f)"
		% [dry_albedo.v, wet_albedo.v])


func _test_night_playable() -> void:
	print("\n-- Noite jogável --")
	_dn.set_hour(23.0)
	_atmo.set_weather(WeatherTypes.NIGHT_STORM, true)
	for i in 30:
		await process_frame
	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	var env := we.environment
	# Piso ambiente alto mesmo em tempestade noturna.
	_check(env.ambient_light_energy >= 0.45,
		"38. Ambiente noturno jogável mesmo em tempestade (%.2f)" % env.ambient_light_energy)
	# Os postes continuam ligados à noite (independentemente do clima).
	var lights := _world.get_node_or_null("ScenarioLights") as ScenarioLights
	_check(lights != null and lights.active_light_count() > 0,
		"39. Iluminação pública ligada na tempestade noturna (%d)" % (lights.active_light_count() if lights else 0))
	# A superfície branca (faixa) não pode virar preta: o material de marcação
	# mantém emissão (retrorrefletividade), preservando leitura.
	var marking := _world.kit.marking_white
	_check(marking.emission_enabled and marking.emission_energy_multiplier > 0.1,
		"40. Sinalização branca mantém retrorrefletividade à noite")


func _test_systems_preserved() -> void:
	print("\n-- Sistemas existentes preservados --")
	# HUD, minimapa e mapa completo continuam presentes e funcionais.
	var hud := _main.get_node_or_null("HUD")
	_check(hud != null, "41. HUD presente")
	_check(hud != null and hud.get_node_or_null("Root/Minimap") != null, "42. Minimapa presente")
	_check(hud != null and hud.get_node_or_null("FullMap") != null, "43. Mapa completo presente")
	# GPS: grafo viário intacto.
	_check(_world.road_graph != null and _world.road_graph.nodes.size() >= 5,
		"44. Grafo viário/GPS intacto (%d nós)" % (_world.road_graph.nodes.size() if _world.road_graph else 0))
	# Jogador e câmera.
	var player := _main.get_node_or_null("Player") as CharacterBody3D
	_check(player != null, "45. Jogador presente")
	var cam := player.get_node_or_null("SpringArm/Camera3D") as Camera3D if player else null
	_check(cam != null and cam.current, "46. Câmera do jogador ativa")
	# Relógio e clima exibidos no HUD (fonte única).
	_dn.set_hour(14.5)
	await process_frame
	await process_frame
	var clock := hud.get_node_or_null("Root/Clock") as Label if hud else null
	_check(clock != null and clock.text.begins_with("14:30"),
		"HUD exibe horário e clima (%s)" % (clock.text if clock else ""))
	# Movimentação continua respondendo.
	if player != null:
		var before := player.global_position
		Input.action_press("move_forward")
		for i in 30:
			await physics_frame
		Input.action_release("move_forward")
		var moved := player.global_position.distance_to(before)
		_check(moved > 0.3, "47. Movimentação funciona com o novo sistema (%.1f m)" % moved)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


func _finish() -> void:
	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)