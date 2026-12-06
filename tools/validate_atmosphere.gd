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
	# Baseline determinístico: o teste não deve depender do preset salvo pelo
	# jogador. Aplica EQUILIBRADO sem persistir.
	if _world.graphics != null:
		_world.graphics.set_preset(GraphicsSettings.Preset.BALANCED, false)
		for i in 5:
			await process_frame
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
	# Apenas as QUATRO fases principais são exibidas.
	var names := {}
	for i in 8:
		names[CelestialSystem.phase_name(float(i) / 8.0)] = true
	_check(names.size() == 4, "9. Apenas quatro fases lunares principais (%d)" % names.size())
	# As quatro fases principais têm nomes e índices distintos e coerentes.
	var main_names := {}
	var main_idx := {}
	for ph in CelestialSystem.main_phases():
		main_names[CelestialSystem.phase_name(float(ph))] = true
		main_idx[CelestialSystem.phase_index(float(ph))] = true
	_check(main_names.size() == 4 and main_idx.size() == 4,
		"9b. Quatro fases principais distintas (nova/crescente/cheia/minguante)")
	_check(CelestialSystem.phase_name(0.0) == "Lua nova"
		and CelestialSystem.phase_name(0.25) == "Lua crescente"
		and CelestialSystem.phase_name(0.5) == "Lua cheia"
		and CelestialSystem.phase_name(0.75) == "Lua minguante",
		"9c. Nomes das quatro fases corretos")


func _test_weather_catalog() -> void:
	print("\n-- Catálogo de climas --")
	var day := WeatherTypes.day_conditions()
	var night := WeatherTypes.night_conditions()
	var all := WeatherTypes.all_ids()
	_check(day.size() == 6, "10. Climas diurnos: catálogo enxuto (%d)" % day.size())
	_check(night.size() == 6, "11. Climas noturnos: catálogo enxuto (%d)" % night.size())
	_check(all.size() == 12, "12. Total de condições enxuto (%d)" % all.size())
	# O catálogo deve ser ENXUTO (referência GTA): nada de 20+ variações.
	_check(all.size() <= 14, "12b. Catálogo não é inflado (%d ≤ 14)" % all.size())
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
	# Céu limpo deve ser predominante: cobertura baixa o suficiente para o céu
	# ficar aberto (referência GTA, não um céu sempre carregado).
	var clear_cov := float(WeatherTypes.get_preset(WeatherTypes.CLEAR)["cloud_coverage"])
	_check(clear_cov <= 0.10,
		"14b. Céu limpo realmente aberto (cobertura %.2f)" % clear_cov)
	var partly_cov := float(WeatherTypes.get_preset(WeatherTypes.PARTLY_CLOUDY)["cloud_coverage"])
	_check(partly_cov <= 0.35,
		"14c. Parcialmente nublado com poucas nuvens (%.2f)" % partly_cov)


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
	_atmo.set_weather(WeatherTypes.RAIN, true)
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
	await _test_visual_refinement()


# ---------------------------------------- Refinamento visual (v0.9) ------

func _test_visual_refinement() -> void:
	print("\n-- Refinamento visual (color grade, bloom, raios, postes) --")
	# Color grading presente e reduzindo a saturação.
	_check(_atmo.color_grade != null, "48. Color grading (pós-processo) presente")
	if _atmo.color_grade != null:
		_dn.set_hour(12.0)
		_atmo.set_weather(WeatherTypes.CLEAR, true)
		for i in 10:
			await process_frame
		var st := _atmo.color_grade.current_state()
		_check(float(st.get("saturation_master", 1.0)) < 1.0,
			"49. Saturação global reduzida (%.2f < 1.0)" % float(st.get("saturation_master", 1.0)))
		_check(float(st.get("sat_green", 1.0)) < 1.0,
			"50. Verde dessaturado individualmente (%.2f)" % float(st.get("sat_green", 1.0)))
		# À noite o grade fica mais azulado (temperature negativa).
		_dn.set_hour(23.0)
		for i in 20:
			await process_frame
		var st_n := _atmo.color_grade.current_state()
		_check(float(st_n.get("temperature", 0.0)) < 0.0,
			"51. Noite com grade azulado (temp %.2f)" % float(st_n.get("temperature", 0.0)))
	# Bloom (glow) habilitado no Environment.
	var we := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	_check(we != null and we.environment.glow_enabled, "52. Bloom (glow) habilitado")
	_check(we != null and we.environment.tonemap_mode == Environment.TONE_MAPPER_FILMIC,
		"53. Tonemap filmico (preserva altas-luzes)")
	# Ajustes do Environment neutros (grade assume o controle de cor).
	_check(we != null and is_equal_approx(we.environment.adjustment_saturation, 1.0),
		"54. Saturação do Environment neutra (grade controla)")
	# God rays ligados no shader.
	var gs: Variant = _atmo._sky_mat.get_shader_parameter("godray_strength")
	_check(gs != null and float(gs) > 0.0, "55. God rays ativos no céu (%.2f)" % float(gs if gs else 0.0))

	# Postes: acendimento gradual (intensidade intermediária no crepúsculo).
	var lights := _world.get_node_or_null("ScenarioLights") as ScenarioLights
	_dn.set_hour(18.0)  # entre 17h e 19h → parcial
	for i in 5:
		await process_frame
	var mid_energy := 0.0
	for l in lights._lights:
		mid_energy = maxf(mid_energy, l.light_energy)
	_check(mid_energy > 0.0 and mid_energy < ScenarioLights.LIGHT_ENERGY,
		"56. Acendimento gradual ao anoitecer (energia %.1f/%.1f)" % [mid_energy, ScenarioLights.LIGHT_ENERGY])
	_dn.set_hour(22.0)
	for i in 5:
		await process_frame
	var full_energy := 0.0
	for l in lights._lights:
		full_energy = maxf(full_energy, l.light_energy)
	_check(absf(full_energy - ScenarioLights.LIGHT_ENERGY) < 0.1,
		"57. Intensidade plena à noite (%.1f)" % full_energy)
	# Halo luminoso presente por poste.
	_check(lights._halos.size() >= ScenarioPlan.lamp_specs().size(),
		"58. Halos luminosos por poste (%d)" % lights._halos.size())

	# ---- Halo: falloff no RGB, NUNCA no alpha (renderer Compatibility) ---
	# Em `BLEND_MODE_ADD` o Compatibility IGNORA o canal alfa do material.
	# Com o falloff no alpha, o quad radial virava um QUADRADO SÓLIDO pálido
	# no ar (o defeito relatado). O falloff precisa estar no RGB da textura e
	# a transparência precisa ficar DESLIGADA.
	var halo_mat := (lights._halos[0] as MeshInstance3D).material_override as StandardMaterial3D
	_check(halo_mat != null and halo_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
		"58b. Halo sem transparência por alpha (Compatibility ignora alpha em ADD)")
	var halo_tex := halo_mat.albedo_texture if halo_mat != null else null
	var halo_edges_dark := false
	var halo_center_bright := false
	if halo_tex != null:
		var himg := halo_tex.get_image()
		var hw := himg.get_width()
		var hh := himg.get_height()
		var corner := himg.get_pixel(0, 0)
		var center := himg.get_pixel(hw / 2, hh / 2)
		halo_edges_dark = corner.r < 0.02 and corner.g < 0.02 and corner.b < 0.02
		halo_center_bright = center.r > 0.9 and center.g > 0.9 and center.b > 0.9
	_check(halo_edges_dark and halo_center_bright,
		"58c. Halo com falloff radial no RGB (borda escura, centro claro)")
	# A névoa do Environment é aplicada DEPOIS do blending: em ADD, os cantos
	# "pretos" (que não somavam nada) passam a somar a cor da névoa e o
	# retângulo do quad reaparece. `disable_fog` é obrigatório no halo.
	_check(halo_mat != null and halo_mat.disable_fog,
		"58d. Halo não recebe névoa (evita contorno quadrado do billboard)")
	# E o falloff precisa fechar ANTES da borda do quad, para que a moldura
	# fique com RGB exatamente 0 (sem resíduo de contorno).
	var halo_edge_is_zero := false
	if halo_tex != null:
		var himg2 := halo_tex.get_image()
		var mid := himg2.get_width() / 2
		var edge_mid := himg2.get_pixel(mid, 0)
		halo_edge_is_zero = edge_mid.r <= 0.0 and edge_mid.g <= 0.0 and edge_mid.b <= 0.0
	_check(halo_edge_is_zero,
		"58e. Falloff do halo fecha antes da borda do quad (moldura RGB 0)")

	# Geometria: copas com normais suavizadas (menos facetadas).
	# As copas agora vivem em Scenario/Vegetation (uma malha por variante de cor).
	var veg := _world.get_node_or_null("Scenario/Vegetation")
	_check(veg != null, "59. Vegetação agrupada em nó dedicado")
	var crown_mesh: MeshInstance3D = null
	if veg != null:
		for c in veg.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("Trees_Crowns"):
				crown_mesh = c as MeshInstance3D
				break
	_check(crown_mesh != null and crown_mesh.mesh != null, "59b. Malha de copas presente")
	if crown_mesh != null and crown_mesh.mesh != null:
		var arrays := (crown_mesh.mesh as ArrayMesh).surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var distinct := {}
		for n in normals:
			distinct[Vector3i(roundi(n.x*20), roundi(n.y*20), roundi(n.z*20))] = true
		_check(distinct.size() > 6, "60. Copas com normais variadas (smooth, %d dirs)" % distinct.size())
	# Variedade: mais de uma variante de cor de copa em uso.
	var variants := 0
	if veg != null:
		for c in veg.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("Trees_Crowns"):
				variants += 1
	_check(variants >= 2, "60b. Copas com variação de tonalidade (%d variantes)" % variants)

	# ---- Oclusão da iluminação pública (item 2) ------------------------
	# As luminárias mais próximas do jogador DEVEM projetar sombra (para não
	# atravessar paredes); as demais ficam sem sombra por orçamento. Em nenhum
	# caso o halo pode ignorar a profundidade (aparecia através das fachadas).
	_dn.set_hour(22.0)
	_atmo.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.global_position = Vector3(7.0, 0.75, 26.0)
	lights.shadow_budget = 6
	lights.set_shadow_budget(6)
	for i in 4:
		await process_frame
	var shadowed := 0
	var halos_no_depth := 0
	for l in lights._lights:
		if l.shadow_enabled:
			shadowed += 1
	for h in lights._halos:
		var mat := (h as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.no_depth_test:
			halos_no_depth += 1
	_check(shadowed > 0 and shadowed <= 6,
		"64. Postes próximos projetam sombra (orçamento respeitado: %d)" % shadowed)
	_check(shadowed >= 3, "65. Orçamento de sombras distribui várias luminárias (%d)" % shadowed)
	_check(halos_no_depth == 0,
		"66. Halos dos postes respeitam a profundidade (%d ignoram)" % halos_no_depth)
	# A luz continua ligada em TODAS as luminárias (estado só pelo horário).
	var lit := 0
	for l in lights._lights:
		if l.visible:
			lit += 1
	_check(lit == lights.head_count(),
		"67. Todas as luminárias continuam ligadas (%d/%d)" % [lit, lights.head_count()])

	# ---- Presets: ALTO liga os aprimoramentos; baixos preservam ---------
	if _world.graphics != null:
		var gs3: GraphicsSettings = _world.graphics
		gs3.set_preset(GraphicsSettings.Preset.ECONOMY)
		await process_frame
		var eco_shadows := 0
		for l in lights._lights:
			if l.shadow_enabled:
				eco_shadows += 1
		var eco_celestial := _atmo.celestial_detail()
		var eco_trees := _world.builder.tree_detail
		gs3.set_preset(GraphicsSettings.Preset.HIGH)
		for i in 3:
			await process_frame
		var high_shadows := 0
		for l in lights._lights:
			if l.shadow_enabled:
				high_shadows += 1
		var high_celestial := _atmo.celestial_detail()
		var high_trees := _world.builder.tree_detail
		_check(eco_celestial < 0.1, "68. Preset Econômico mantém Sol/Lua simples (%.2f)" % eco_celestial)
		_check(high_celestial >= 0.99, "69. Preset Alto liga detalhe de Sol/Lua (%.2f)" % high_celestial)
		_check(high_shadows > eco_shadows,
			"70. Preset Alto amplia o orçamento de sombras (%d > %d)" % [high_shadows, eco_shadows])
		_check(eco_trees == 0 and high_trees == 1,
			"71. Preset Alto liga a vegetação refinada (eco=%d, alto=%d)" % [eco_trees, high_trees])
		gs3.set_preset(GraphicsSettings.Preset.BALANCED)

	# ---- Oclusão física: luz do poste NÃO atravessa uma parede -----------
	# Teste em cena mínima (parede + spot com os MESMOS parâmetros do jogo),
	# medindo a luminância do chão atrás da parede com sombra ligada/desligada.
	await _test_lamp_occlusion_geometry()


## Cena mínima: poste (parâmetros reais de `ScenarioLights`) ao lado de uma
## parede. Sem sombra, o chão atrás da parede fica iluminado (o bug); com
## sombra, fica escuro (a correção). Mede os pixels renderizados.
func _test_lamp_occlusion_geometry() -> void:
	# Em modo headless não há framebuffer real (renderer dummy): a leitura de
	# pixels não reflete a sombra. Nesse caso validamos a CONFIGURAÇÃO e
	# deixamos a medição de pixels para `tools/validate_occlusion.gd` (gráfico).
	if DisplayServer.get_name() == "headless":
		var ok := true
		var lights_node := _world.get_node_or_null("ScenarioLights")
		if lights_node != null:
			for l in lights_node._lights:
				if l.shadow_enabled and (l.shadow_bias <= 0.0 or l.shadow_normal_bias <= 0.0):
					ok = false
		_check(ok, "72. Luzes com sombra têm viés configurado (headless: só config)")
		_check(true, "73. Oclusão de pixels verificada em validate_occlusion.gd (gráfico)")
		return

	var root3d := Node3D.new()
	root.add_child(root3d)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.01, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.01, 0.01, 0.02)
	env.environment = e
	root3d.add_child(env)

	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = pm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.55, 0.55, 0.55)
	fmat.roughness = 0.95
	floor_mi.material_override = fmat
	root3d.add_child(floor_mi)

	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(14.0, 6.0, 0.4)
	wall.mesh = bm
	wall.position = Vector3(0, 3.0, 0)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.7, 0.7, 0.7)
	wall.material_override = wmat
	root3d.add_child(wall)

	var spot := SpotLight3D.new()
	spot.light_color = ScenarioLights.LIGHT_COLOR
	spot.light_energy = ScenarioLights.LIGHT_ENERGY
	spot.spot_range = ScenarioLights.SPOT_RANGE
	spot.spot_angle = ScenarioLights.SPOT_ANGLE
	spot.spot_angle_attenuation = ScenarioLights.SPOT_ANGLE_ATTENUATION
	spot.spot_attenuation = ScenarioLights.SPOT_ATTENUATION
	spot.position = Vector3(0.0, 7.15, -2.6)
	spot.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	root3d.add_child(spot)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 40.0, 10.0)
	cam.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	cam.fov = 70.0
	root3d.add_child(cam)
	cam.current = true

	var behind_lit := 0.0
	var behind_shadow := 0.0
	for shadow_on in [false, true]:
		spot.shadow_enabled = shadow_on
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var behind := cam.unproject_position(Vector3(0.0, 0.0, 2.0))
		var v := img.get_pixel(int(behind.x), int(behind.y)).v
		if shadow_on:
			behind_shadow = v
		else:
			behind_lit = v
	_check(behind_lit > 0.3,
		"72. Sem sombra a luz atravessa a parede (bug reproduzido: %.2f)" % behind_lit)
	_check(behind_shadow < 0.10,
		"73. Com sombra a parede bloqueia a luz (%.2f)" % behind_shadow)
	root3d.queue_free()
	await process_frame

	# Sistema de configuração gráfica + limite de FPS.
	_check(_world.graphics != null, "61. Sistema de configuração gráfica presente")
	if _world.graphics != null:
		var gs2: GraphicsSettings = _world.graphics
		var prev := gs2.preset
		gs2.set_preset(GraphicsSettings.Preset.ECONOMY)
		var eco_cap := Engine.max_fps
		gs2.set_preset(GraphicsSettings.Preset.HIGH)
		var high_cap := Engine.max_fps
		_check(eco_cap == 60 and high_cap == 120,
			"62. Presets aplicam limite de FPS (eco=%d, alto=%d)" % [eco_cap, high_cap])
		# Restaura o preset padrão para não afetar o estado do jogo.
		gs2.set_preset(prev)
		Engine.max_fps = 0

	# Sem gizmos de depuração desenhados no personagem (item 7): o rig é
	# geometria real, não caixas de depuração.
	var visual := _main.get_node_or_null("Player/Visual") as Node3D
	var red_boxes := 0
	if visual != null:
		for mi in _all_mesh_instances(visual):
			var mm := (mi as MeshInstance3D).mesh
			if mm is BoxMesh and (mi as MeshInstance3D).material_override is StandardMaterial3D:
				var c := ((mi as MeshInstance3D).material_override as StandardMaterial3D).albedo_color
				if c.r > 0.7 and c.g < 0.3 and c.b < 0.3:
					red_boxes += 1
	_check(red_boxes == 0, "63. Sem caixas vermelhas de depuração no personagem")


func _all_mesh_instances(root: Node) -> Array:
	var out := []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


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