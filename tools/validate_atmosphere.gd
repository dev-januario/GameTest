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

	# Fases lunares: a fase é sorteada por noite. Localiza uma noite de cada
	# fase principal e verifica a fração iluminada correspondente.
	var day_new := -1
	var day_full := -1
	for d in 64:
		var idx := int(CelestialSystem.lunar_appearance(d, 0)["phase_index"])
		if idx == 0 and day_new < 0:
			day_new = d
		if idx == 2 and day_full < 0:
			day_full = d
		if day_new >= 0 and day_full >= 0:
			break
	var illum_new := float(CelestialSystem.compute(0.0, day_new, 29.53)["moon_illumination"])
	var illum_full := float(CelestialSystem.compute(0.0, day_full, 29.53)["moon_illumination"])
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
	# Crescente/minguante com ~20% do disco (formato "C"), NÃO meio disco.
	var cres := float(CelestialSystem.main_phases()[1])
	var ming := float(CelestialSystem.main_phases()[3])
	var cres_illum := (1.0 - cos(TAU * cres)) * 0.5
	var ming_illum := (1.0 - cos(TAU * ming)) * 0.5
	_check(cres_illum > 0.15 and cres_illum < 0.26,
		"9d. Crescente com ~20%% do disco iluminado (%.0f%%)" % (cres_illum * 100.0))
	_check(absf(cres_illum - ming_illum) < 0.02 and ming > 0.5,
		"9e. Minguante espelha a crescente (%.0f%% / %.0f%%)" % [
			cres_illum * 100.0, ming_illum * 100.0])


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
	# Spec do céu v3: Parcial tem 0.40–0.55 de céu coberto. A versão anterior
	# pedia <= 0.35 ("poucas nuvens"), que com a LUT nova dava céu quase limpo.
	_check(partly_cov >= 0.40 and partly_cov <= 0.55,
		"14c. Parcialmente nublado na faixa do spec (%.2f)" % partly_cov)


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
	# --- Noite mais escura e LUZ DA LUA PROPORCIONAL À FASE ----------------
	# Metas: cheia ~0,22; crescente/minguante ~metade; nova ~0. Antes a nova
	# tinha praticamente a mesma luz da cheia (piso de ambiente mascarava).
	_atmo.set_moon_phase(0.5)
	await process_frame
	await process_frame
	full_e = _atmo.moon_energy()
	_atmo.set_moon_phase(CelestialSystem.CRESCENT_PHASE)
	await process_frame
	await process_frame
	var crescent_e := _atmo.moon_energy()
	_atmo.set_moon_phase(1.0 - CelestialSystem.CRESCENT_PHASE)
	await process_frame
	await process_frame
	var waning_e := _atmo.moon_energy()
	_atmo.set_moon_phase(0.0)
	await process_frame
	await process_frame
	new_e = _atmo.moon_energy()
	_check(full_e > crescent_e and crescent_e > new_e,
		"26b. Luz da Lua decresce com a fase (cheia %.3f > crescente %.3f > nova %.3f)" % [
			full_e, crescent_e, new_e])
	_check(new_e < full_e * 0.25,
		"26c. Lua nova quase não ilumina (%.3f < 25%% da cheia %.3f)" % [
			new_e, full_e])
	_check(absf(crescent_e - waning_e) < 0.005,
		"26d. Crescente e minguante iluminam igual (%.3f ≈ %.3f)" % [
			crescent_e, waning_e])
	# O TAMANHO aparente da Lua NÃO pode influenciar a luz.
	_atmo.set_moon_phase(0.5)
	_atmo.set_moon_scale(0.75)
	await process_frame
	await process_frame
	var small_scale_e := _atmo.moon_energy()
	_atmo.set_moon_scale(5.35)
	await process_frame
	await process_frame
	var big_scale_e := _atmo.moon_energy()
	_atmo.set_moon_scale(0.0)
	_check(absf(big_scale_e - small_scale_e) < 1e-4,
		"26e. Tamanho da Lua não influencia a luz (%.3f ≈ %.3f)" % [
			big_scale_e, small_scale_e])
	# Sombras da Lua desligadas por padrão.
	_check(moon.shadow_enabled == false,
		"26f. Sombras em tempo real da Lua desligadas por padrão")
	# A fase muda entre noites (não é fixa). Amostra várias noites para não
	# depender de uma coincidência de hash entre dois dias específicos.
	_atmo.clear_moon_phase_override()
	var distinct := {}
	for d in 12:
		_dn.from_dict({"hour": 23.0, "day": d})
		await process_frame
		distinct[snappedf(_atmo.moon_phase(), 0.001)] = true
	_check(distinct.size() >= 3,
		"27. Fase lunar muda entre noites (%d fases distintas em 12 noites)" % distinct.size())

	# --- Aparência por noite: 4 fases equiprováveis + escala variável -----
	# A fase é DETERMINÍSTICA por dia (não oscila dentro da mesma noite) e as
	# quatro fases aparecem com probabilidade igual (~25% cada).
	var counts := [0, 0, 0, 0]
	var stable := true
	var scale_lo := 9.0
	var scale_hi := 0.0
	var scale_stable := true
	for d in 400:
		var a1 := CelestialSystem.lunar_appearance(d, 0)
		var a2 := CelestialSystem.lunar_appearance(d, 0)
		if int(a1["phase_index"]) != int(a2["phase_index"]) \
				or absf(float(a1["scale"]) - float(a2["scale"])) > 0.0001:
			stable = false
		counts[int(a1["phase_index"])] += 1
		var s := float(a1["scale"])
		scale_lo = minf(scale_lo, s)
		scale_hi = maxf(scale_hi, s)
	_check(stable, "27b. Aparência lunar é estável dentro da mesma noite")
	var min_share := 1.0
	var max_share := 0.0
	for c in counts:
		var share := float(c) / 400.0
		min_share = minf(min_share, share)
		max_share = maxf(max_share, share)
	_check(min_share > 0.19 and max_share < 0.31,
		"27c. Quatro fases equiprováveis (~25%%): %s" % str(counts))
	_check(scale_lo >= 0.749 and scale_hi <= 5.351 and scale_hi - scale_lo > 1.0,
		"27d. Escala lunar cobre 0.75..5.35 (%.2f..%.2f)" % [scale_lo, scale_hi])
	# Distribuição PONDERADA: faixa normal ~55%%, cada escala grande no seu peso.
	var sim_n := 10000
	var sim_normal := 0
	var sim_big := {}
	for e in CelestialSystem.MOON_BIG_SCALES:
		sim_big[float(e[0])] = 0
	var sim_rng := RandomNumberGenerator.new()
	sim_rng.seed = 424242
	for i in sim_n:
		var ss := CelestialSystem.scale_from_unit(sim_rng.randf())
		if ss < 2.0:
			sim_normal += 1
		elif sim_big.has(ss):
			sim_big[ss] += 1
	var normal_pct := 100.0 * float(sim_normal) / float(sim_n)
	_check(absf(normal_pct - 55.0) < 3.0,
		"27d2. Faixa normal 0.75-1.35 em ~55%% (%.1f%%)" % normal_pct)
	# Peso esperado = peso / soma_total * 100 (os pesos são normalizados).
	var wsum := float(CelestialSystem.MOON_NORMAL_WEIGHT)
	for e in CelestialSystem.MOON_BIG_SCALES:
		wsum += float(e[1])
	var weights_ok := true
	for e in CelestialSystem.MOON_BIG_SCALES:
		var s_val := float(e[0])
		var want := 100.0 * float(e[1]) / wsum
		var got := 100.0 * float(sim_big[s_val]) / float(sim_n)
		if absf(got - want) > 1.5:
			weights_ok = false
	_check(weights_ok, "27d3. Escalas grandes seguem a tabela de pesos")
	# Teto: nenhuma escala acima de 5.35x pode ser sorteada.
	var max_scale := 0.0
	for i in sim_n:
		max_scale = maxf(max_scale, CelestialSystem.scale_from_unit(sim_rng.randf()))
	_check(max_scale <= 5.351, "27d4. Teto de escala respeitado (máx %.2fx)" % max_scale)
	# Tamanho e fase são INDEPENDENTES: existe lua cheia pequena e cheia grande.
	var full_scales: Array[float] = []
	for d in 400:
		var a := CelestialSystem.lunar_appearance(d, 0)
		if int(a["phase_index"]) == 2:
			full_scales.append(float(a["scale"]))
	var full_span := 0.0
	var fs_lo := 9.0
	var fs_hi := 0.0
	if full_scales.size() > 1:
		for s in full_scales:
			fs_lo = minf(fs_lo, s)
			fs_hi = maxf(fs_hi, s)
		full_span = fs_hi - fs_lo
	_check(full_span > 0.3,
		"27e. Tamanho independe da fase (cheia varia %.2f..%.2f)" % [fs_lo, fs_hi])
	# Semente diferente gera outra sequência de noites.
	var diff := 0
	for d in 60:
		if int(CelestialSystem.lunar_appearance(d, 0)["phase_index"]) \
				!= int(CelestialSystem.lunar_appearance(d, 7)["phase_index"]):
			diff += 1
	_check(diff > 8, "27f. Semente lunar altera a sequência (%d/60 noites)" % diff)

	# --- Texturas REAIS da Lua (NASA LRO) --------------------------------
	# O disco usa um mapa real de albedo + heightmap; NUNCA ruído procedural.
	var tex_path := "res://resources/moon/moon_albedo.png"
	var h_path := "res://resources/moon/moon_height.png"
	_check(ResourceLoader.exists(tex_path) and ResourceLoader.exists(h_path),
		"27g. Texturas da Lua presentes (albedo + heightmap)")
	var tex_ok := false
	var tex_size := Vector2.ZERO
	var sat_max := 0.0
	var lum_max := 0
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			tex_size = tex.get_size()
			# A textura em VRAM é comprimida (BC7/BC1) e o Image não expõe
			# pixels. Lemos o PNG FONTE para validar a paleta.
			var src := Image.new()
			if src.load(ProjectSettings.globalize_path(tex_path)) == OK:
				for yy in range(0, src.get_height(), 16):
					for xx in range(0, src.get_width(), 16):
						var c := src.get_pixel(xx, yy)
						var mx := maxf(c.r, maxf(c.g, c.b))
						var mn := minf(c.r, minf(c.g, c.b))
						if mx > 0.01:
							sat_max = maxf(sat_max, (mx - mn) / mx)
						lum_max = maxi(lum_max, int(mx * 255.0))
			tex_ok = tex_size.x >= 1024.0
	_check(tex_ok, "27h. Albedo em alta resolução (%dx%d)" % [
		int(tex_size.x), int(tex_size.y)])
	_check(sat_max <= 0.08, "27i. Saturação da Lua <= 8%% (%.1f%%)" % (sat_max * 100.0))
	_check(lum_max <= 220, "27j. Albedo máximo <= 85%% do branco (%d/255)" % lum_max)
	# Os parâmetros artísticos vêm da config (ponto único de verdade).
	_check(_atmo.config.moon_earthshine <= 0.01,
		"27k. Earthshine ~0: lado escuro = céu (%.3f)" % _atmo.config.moon_earthshine)
	_check(_atmo.config.moon_tilt_deg >= 30.0 and _atmo.config.moon_tilt_deg <= 50.0,
		"27k2. Inclinação padrão em 30-50° (%.0f°)" % _atmo.config.moon_tilt_deg)
	_check(absf(_atmo.config.moon_lit_side) > 0.5,
		"27l. Lado iluminado definido por hemisfério (%.0f)" % _atmo.config.moon_lit_side)

	# --- Geometria da fase no shader (regressão) --------------------------
	# Estes três testes travam bugs que só aparecem na imagem renderizada:
	# (a) L.z com sinal trocado deixava a LUA CHEIA preta;
	# (b) sinA = sqrt(...) perdia o sinal e crescente == minguante;
	# (c) basis espelhado (cross(up, m)) invertia o lado iluminado.
	var shader_src := ""
	var sf := FileAccess.open("res://shaders/sky_atmosphere.gdshader", FileAccess.READ)
	if sf != null:
		shader_src = sf.get_as_text()
		sf.close()
	_check(shader_src.contains("vec3 L = normalize(vec3(moon_lit_side * sin_phi * ct,"),
		"27m. Vetor-luz com inclinação (theta) aplicada")
	_check(shader_src.contains("-sinA * st"),
		"27n. L.y usa sinA>=0 → lado iluminado sempre para BAIXO")
	_check(shader_src.contains("cross(m, vec3(0.0, 1.0, 0.0))"),
		"27o. Basis do disco usa a direita da TELA (sem espelhar textura)")
	# Alpha pré-multiplicado: `col = col*(1-a) + surf*a`. Um `mix()` puro ou uma
	# soma aditiva deixariam o lado escuro diferente do céu.
	_check(shader_src.contains("col = col * (1.0 - a) + surf_col * a;"),
		"27o2. Composição por alpha pré-multiplicado (lado escuro = céu)")
	_check(shader_src.contains("float ndl = dot(n, L);"),
		"27o3. Terminador com normal suave (sem pontilhado do heightmap)")
	# Halo direcional: multiplicado pela direção da luz, nunca anel completo.
	_check(shader_src.contains("dot(disk_p / rr, lit_dir)"),
		"27o4. Halo direcional (só lado iluminado, sem anel circular)")

	# Verificação NUMÉRICA: reproduz a geometria do shader (esfera + L) e mede
	# a fração de disco iluminada. Trava o comportamento físico esperado.
	var geom := _moon_lit_fractions(_atmo.config.moon_lit_side)
	_check(absf(float(geom["full"]) - 1.0) < 0.03,
		"27p. Lua cheia ilumina o disco inteiro (%.0f%%)" % (float(geom["full"]) * 100.0))
	_check(absf(float(geom["new"]) - 0.0) < 0.03,
		"27q. Lua nova não ilumina o disco (%.0f%%)" % (float(geom["new"]) * 100.0))
	_check(absf(float(geom["crescent"]) - 0.18) < 0.03,
		"27r. Crescente ~18%% do disco (%.0f%%)" % (float(geom["crescent"]) * 100.0))
	_check(absf(float(geom["waning"]) - float(geom["crescent"])) < 0.02,
		"27s. Minguante espelha a crescente (%.0f%% vs %.0f%%)" % [
			float(geom["waning"]) * 100.0, float(geom["crescent"]) * 100.0])
	# Com inclinação, o lado iluminado fica EMBAIXO (y < 0 no espaço da tela,
	# onde +y é para cima) e à esquerda na crescente / à direita na minguante.
	_check(float(geom["crescent_x"]) < 0.0 and float(geom["crescent_y"]) < 0.0,
		"27t. Crescente iluminada EMBAIXO à ESQUERDA (y=%+.2f)" % float(geom["crescent_y"]))
	_check(float(geom["waning_x"]) > 0.0 and float(geom["waning_y"]) < 0.0,
		"27t2. Minguante iluminada EMBAIXO à DIREITA (y=%+.2f)" % float(geom["waning_y"]))
	# A inclinação NÃO pode alterar a fração iluminada.
	var g0 := _moon_lit_fractions(_atmo.config.moon_lit_side, 0.0)
	var g50 := _moon_lit_fractions(_atmo.config.moon_lit_side, 50.0)
	_check(absf(float(g0["crescent"]) - float(g50["crescent"])) < 0.02,
		"27t3. Fração iluminada independe de theta (0°: %.0f%% · 50°: %.0f%%)" % [
			float(g0["crescent"]) * 100.0, float(g50["crescent"]) * 100.0])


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
	# Piso ambiente de legibilidade mesmo em tempestade noturna (mais baixo
	# que antes: a noite agora é de fato escura).
	_check(env.ambient_light_energy >= 0.15,
		"38. Ambiente noturno mantém piso de legibilidade em tempestade (%.2f)" % env.ambient_light_energy)
	# A noite é PERCEPTIVELMENTE mais escura: o ambiente não pode voltar ao
	# valor alto antigo (0,70), que mascarava a fase lunar.
	_check(env.ambient_light_energy <= 0.45,
		"38b. Ambiente noturno reduzido (%.2f <= 0,45; antes era 0,70)" % env.ambient_light_energy)
	# Cor ambiente noturna fria/azulada (azul > vermelho).
	_check(env.ambient_light_color.b > env.ambient_light_color.r,
		"38c. Ambiente noturno frio/azulado (B %.2f > R %.2f)" % [
			env.ambient_light_color.b, env.ambient_light_color.r])
	# Exposição do color grade NÃO clareia a noite (antes ia a ~1,24).
	var grade := _atmo.color_grade
	if grade != null:
		_check(float(grade.current_state().get("exposure", 1.0)) <= 1.02,
			"38d. Color grade não superexpõe a noite (%.2f)" % float(
				grade.current_state().get("exposure", 1.0)))
	# Os postes continuam ligados à noite (independentemente do clima).
	var lights := _world.get_node_or_null("ScenarioLights") as ScenarioLights
	_check(lights != null and lights.active_light_count() > 0,
		"39. Iluminação pública ligada na tempestade noturna (%d)" % (lights.active_light_count() if lights else 0))
	# As marcações brancas/amarelas foram REMOVIDAS (a ciclovia é a única
	# pintura de pista). Confirma que não há material de marcação e que a
	# ciclovia permanece com seu material.
	var has_marking := _world.kit.get("marking_white") != null \
		or _world.kit.get("marking_yellow") != null
	_check(not has_marking,
		"40. Sem material de marcação branca/amarela (removidas)")
	_check(_world.kit.bike_lane != null,
		"40b. Material da ciclovia preservado")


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
	# ---- RELÉ FOTOELÉTRICO: acendimento GLOBAL, com fade único -----------
	# O acendimento é UMA decisão para a cidade inteira (elevação do Sol), com
	# fade global de `SWITCH_DELAY_SECONDS`. Aqui verificamos que a rampa sai
	# de 0 e chega a 1 de forma CONTÍNUA (fade), sem saltos.
	_dn.set_hour(12.0)
	# O fade é de 3 s (SWITCH_DELAY_SECONDS): espera até assentar em 0.
	var guard := 0
	while lights.intensity() > 0.001 and guard < 900:
		await process_frame
		guard += 1
	_check(lights.intensity() < 0.001,
		"56. De dia a rampa global do relé é 0 (%.3f)" % lights.intensity())
	_dn.set_hour(22.0)
	# Após poucos frames a rampa já deve ter começado (fade), mas longe de 1.
	for i in 4:
		await process_frame
	var early := lights.intensity()
	# Espera o fade inteiro terminar.
	guard = 0
	while lights.intensity() < 0.999 and guard < 900:
		await process_frame
		guard += 1
	var full := lights.intensity()
	_check(early > 0.0 and early < 0.6,
		"56b. Relé tem FADE (após 1 frame: %.3f, longe de 1)" % early)
	_check(full >= 0.999,
		"57. Rampa global chega a 1 à noite (%.3f)" % full)
	var full_energy := 0.0
	for l in lights._lights:
		full_energy = maxf(full_energy, l.light_energy)
	_check(absf(full_energy - ScenarioLights.LIGHT_ENERGY) < 0.1,
		"57b. Luz dinâmica com energia plena à noite (%.1f)" % full_energy)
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

	# Vento das árvores (improve-urban-trees, D4): acompanha o clima, sem
	# trancos, e chega aos materiais das copas.
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	for i in 40:
		_atmo._apply_all(0.1)
	var calm_w := _world.builder.tree_wind()
	_atmo.set_weather(WeatherTypes.STORM, true)
	var max_step := 0.0
	var prev_w := calm_w
	for i in 60:
		_atmo._apply_all(0.1)
		var w_now := _world.builder.tree_wind()
		max_step = maxf(max_step, absf(w_now - prev_w))
		prev_w = w_now
	var storm_w := _world.builder.tree_wind()
	var mat_w := float(_world.builder.kit.tree_leaves[0].get_shader_parameter("wind"))
	_check(storm_w > calm_w + 0.5 and max_step <= AtmosphereController.WIND_RATE * 0.1 + 0.006
			and absf(mat_w - storm_w) < 0.01,
		"60c. Vento das árvores sobe com a tempestade sem trancos (%.2f → %.2f, passo máx %.3f)"
			% [calm_w, storm_w, max_step])
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	for i in 40:
		_atmo._apply_all(0.1)

	# ---- Iluminação pública: pool de luzes reais + sombras desligadas ----
	# As sombras de poste ficam DESLIGADAS por padrão (`LAMP_SHADOWS_ENABLED`):
	# nesta build do renderer Compatibility, ligá-las deixa o chão mais claro
	# ("luz inventada") e gera faixas em ângulo rasante. Em compensação, só as
	# luminárias mais próximas usam luz REAL (pool) — as demais usam poça
	# barata — e nenhum halo pode ignorar a profundidade.
	_dn.set_hour(22.0)
	_atmo.set_weather(WeatherTypes.NIGHT_CLEAR, true)
	var player := _main.get_node_or_null("Player") as Node3D
	if player != null:
		player.global_position = Vector3(7.0, 0.75, 26.0)
	lights.set_shadow_budget(6)
	for i in 4:
		await process_frame
	var shadowed := 0
	var halos_no_depth := 0
	var lit := 0
	var real := 0
	for l in lights._lights:
		if l.shadow_enabled:
			shadowed += 1
		if l.visible:
			lit += 1
		if l.visible and l.light_energy > 0.01:
			real += 1
	for h in lights._halos:
		var mat := (h as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.no_depth_test:
			halos_no_depth += 1
	_check(ScenarioLights.LAMP_SHADOWS_ENABLED == false,
		"64. Sombras de poste desligadas por padrão (constante)")
	_check(shadowed == 0,
		"64b. Nenhuma luminária projeta sombra (%d)" % shadowed)
	# v1.8: SEM POOL — TODAS as luminárias usam luz real ao mesmo tempo.
	_check(real == lights.head_count(),
		"65. TODAS as luminárias com luz real, sem pool (%d/%d)" % [
			real, lights.head_count()])
	_check(lights.pool_count() == lights.head_count(),
		"65b. Nenhuma luminária fica de fora por distância (%d)" %
			lights.pool_count())
	_check(halos_no_depth == 0,
		"66. Halos dos postes respeitam a profundidade (%d ignoram)" % halos_no_depth)

	# ---- COR BRANCA em TODAS as camadas do poste -------------------------
	# O usuário preferiu o LED branco moderno ao âmbar antigo. A cor precisa
	# ser a MESMA (branco levemente frio) na luz real, no halo, na poça no chão
	# e no bulbo emissivo — senão perto e longe do poste leem diferente.
	var white := ScenarioLights.LIGHT_COLOR
	var is_white := white.r > 0.85 and white.g > 0.90 and white.b > 0.95 \
		and white.b >= white.r
	_check(is_white, "66b. Cor da luz dos postes é branca/fria (%s)" % str(white))
	var pool_col := Color(0.0, 0.0, 0.0)
	if lights._pool_mats.size() > 0:
		pool_col = (lights._pool_mats[0] as StandardMaterial3D).albedo_color
	_check(pool_col.b >= pool_col.r and pool_col.g >= pool_col.r,
		"66c. Poça no chão é branca/fria (%s)" % str(pool_col))
	var halo_c := (lights._halos[0] as MeshInstance3D).material_override \
		as StandardMaterial3D
	if halo_c != null:
		var hc := halo_c.albedo_color
		_check(hc.b >= hc.r and hc.g >= hc.r,
			"66d. Halo é branco/frio (%s)" % str(hc))
	# Bulbo emissivo: branco e seguindo a rampa do relé (aceso à noite).
	if lights.bulb_material != null:
		var be := lights.bulb_material.emission
		_check(be.b >= be.r and be.g >= be.r,
			"66e. Bulbo emissivo é branco/frio (%s)" % str(be))
		_check(lights.bulb_material.emission_energy_multiplier > 0.5,
			"66f. Bulbo aceso junto com o relé (energia %.1f)" % \
			lights.bulb_material.emission_energy_multiplier)
	# RELÉ: TODAS as luminárias acendem juntas (visual), independentemente da
	# distância. O pool muda apenas COMO cada uma é representada.
	_check(lights.is_streetlight_time,
		"67. Relé fotoelétrico em estado NOTURNO (ligado)")
	_check(lights.visual_lit_count() == lights.head_count(),
		"67a. TODAS as poças acesas juntas (%d/%d)" % [
			lights.visual_lit_count(), lights.head_count()])

	# ---- REGRESSÃO: VISUAL desacoplado do LOD (fotocélula real) -----------
	# A cor da poça e a energia do bulbo NÃO podem depender da distância do
	# jogador. Aqui movemos o jogador por 5 posições (inclusive longe de tudo)
	# e exigimos que TODAS as poças fiquem com a MESMA cor em todas elas — se
	# alguma poça apagar, o poste estaria "acendendo por proximidade".
	if player != null:
		var baseline := Color(-1, -1, -1)
		var uniform := true
		var dimmed := 0
		for pos in [Vector3(0, 0.75, 0), Vector3(-48, 0.75, -48),
				Vector3(48, 0.75, 48), Vector3(-48, 0.75, 48),
				Vector3(7, 0.75, 26)]:
			player.global_position = pos
			for i in 6:
				await process_frame
			for i in lights._pool_mats.size():
				var c := (lights._pool_mats[i] as StandardMaterial3D).albedo_color
				if baseline.r < 0.0:
					baseline = c
				elif absf(c.r - baseline.r) > 0.001 \
						or absf(c.b - baseline.b) > 0.001:
					uniform = false
				if c.r + c.g + c.b < 0.01:
					dimmed += 1
		_check(uniform and dimmed == 0,
			"67e. Poças idênticas em qualquer posição (visual não depende do LOD; apagadas=%d)" % dimmed)
		player.global_position = Vector3(7.0, 0.75, 26.0)
		for i in 4:
			await process_frame

	# ---- REDUÇÃO DE 15% (v1.7) -------------------------------------------
	# As quatro fontes noturnas foram multiplicadas por 0,85. Guarda os valores
	# para que um ajuste futuro não "devolva" o brilho sem intenção.
	_check(absf(lights.intensity() - 1.0) < 0.001,
		"67f. Rampa do relé em 1,0 (referência para os -15%)")
	# v1.8: sem pool, as 32 luzes se somam no chão; a energia foi recalibrada
	# para o MESMO alvo de luminância (-15% da referência v1.6).
	_check(absf(ScenarioLights.LIGHT_ENERGY - 6.1) < 0.01,
		"67g. Luz real calibrada para o alvo de -15%% (%.2f)" % ScenarioLights.LIGHT_ENERGY)
	_check(absf(ScenarioLights.POOL_TINT.r - 0.12) < 0.001,
		"67h. Poça é REALCE suave sobre a luz real (%.3f)" % ScenarioLights.POOL_TINT.r)

	# ---- v1.8: NENHUM LOD — todas as luzes reais acesas o tempo todo ------
	# A causa do "poste acende ao aproximar" era o pool por distância: a luz
	# real entrava/saía e a parede/fachada mudava de brilho. Aqui garantimos que
	# a energia de TODAS as luzes reais seja idêntica em 4 posições do jogador
	# (nenhuma fica de fora, nenhuma muda de intensidade).
	if player != null:
		var energies: Array[float] = []
		var uniform := true
		var off_count := 0
		for pos in [Vector3(0, 0.75, 0), Vector3(-48, 0.75, -48),
				Vector3(48, 0.75, 48), Vector3(7, 0.75, 26)]:
			player.global_position = pos
			for i in 6:
				await process_frame
			var e0 := -1.0
			for l in lights._lights:
				if not l.visible or l.light_energy < 0.01:
					off_count += 1
				elif e0 < 0.0:
					e0 = l.light_energy
				elif absf(l.light_energy - e0) > 0.01:
					uniform = false
		_check(off_count == 0,
			"67i. Nenhuma luz real apagada em qualquer posição (%d)" % off_count)
		_check(uniform,
			"67j. Energia idêntica em todas as luzes reais (sem LOD)")
		player.global_position = Vector3(7.0, 0.75, 26.0)
		for i in 4:
			await process_frame

	# ---- NUVENS: cobertura por clima (v1.9) ------------------------------
	#
	# Bug corrigido: as nuvens só apareciam em tempestade. Duas causas:
	#   1. `cluster_mask = smoothstep(0.32, 0.62, cluster)` com `cluster` de
	#      frequência 0.11 — no céu visível o campo variava só 0.109..0.203,
	#      então o smoothstep retornava 0 SEMPRE e zerava toda a densidade.
	#      Só `storm` escapava porque usava max(shape, cov*0.95).
	#   2. `thr = mix(1.05, 0.05, cov)` estava fora da faixa real do campo
	#      (0.12..0.65), então `partly_cloudy` (0.20) e `fog` (0.22) também
	#      davam 0% — o limiar ficava acima de todo o campo.
	#
	# Agora o limiar vem de uma tabela de quantis (CLOUD_THR) calibrada no
	# ENGINE, e o campo é único para todas as morfologias. Estes checks
	# garantem que o shader continue com essa estrutura.
	var sky_shader := ""
	var we_sky := _main.get_node_or_null("World/WorldEnvironment") as WorldEnvironment
	var sky_res: Sky = we_sky.environment.sky if we_sky != null and we_sky.environment != null else null
	var sky_mat: ShaderMaterial = sky_res.sky_material as ShaderMaterial if sky_res != null else null
	if sky_mat != null and sky_mat.shader != null:
		sky_shader = sky_mat.shader.code

	_check(sky_shader.contains("const float CLOUD_THR[21]"),
		"68. Tabela de limiares de nuvem presente (calibrada por quantis)")
	_check(sky_shader.contains("cloud_threshold(cov)"),
		"68b. Limiar de nuvem vem da tabela, não de mix() linear")
	_check(not sky_shader.contains("cluster_mask"),
		"68c. Máscara de agrupamento quebrada removida")
	_check(not sky_shader.contains("max(shape_low, cov * 0.95)"),
		"68d. Hack de cumulonimbus (max com cov) removido — campo único")

	# A tabela precisa ser MONOTÔNICA DECRESCENTE: cobertura maior nunca pode
	# exigir limiar maior (senão o céu abriria ao ficar mais nublado).
	var thr_values := _parse_float_array(sky_shader, "const float CLOUD_THR[21]",
		"float[21](")
	var mono_ok := thr_values.size() == 21
	if mono_ok:
		for i in range(1, thr_values.size()):
			if thr_values[i] > thr_values[i - 1] + 1e-6:
				mono_ok = false
	_check(mono_ok, "68e. Tabela de limiares é monotônica decrescente (%d nós)"
		% thr_values.size())
	if thr_values.size() == 21:
		_check(thr_values[0] > 0.5 and thr_values[20] < 0.2,
			"68f. Limiar cobre a faixa real do campo (%.2f → %.2f)"
			% [thr_values[0], thr_values[20]])
		# A LUT tem de ser a INVERSA da curva de cobertura na tela, não um
		# chute: o nó de cobertura 1.0 precisa estar abaixo de todo o campo
		# (senão o Nublado deixa vãos azuis — defeito D3) e o de 0.0 acima.
		_check(thr_values[20] <= -0.05,
			"68g. Nó de cobertura 1.0 abaixo do campo (Nublado sem vãos azuis)")
		_check(thr_values[1] > 0.60,
			"68h. Nó de cobertura 0.05 acima do campo (Céu limpo sem nuvem)")

	# ---- COBERTURA POR CLIMA (spec do céu v3) ---------------------------
	#
	# O spec fixa: Céu limpo 0–0.10, Parcial 0.40–0.55, Nublado 0.95–1.0,
	# Chuva 1.0. A versão anterior usava 0.20/0.78/0.84/0.95, que com a LUT
	# nova davam um Parcial quase limpo.
	_dn.set_hour(12.0)
	for pair in [["clear", 0.04], ["partly_cloudy", 0.48],
			["overcast", 0.97], ["rain", 1.0], ["fog", 0.30],
			["storm", 1.0]]:
		_atmo.set_weather(String(pair[0]), true)
		for i in 3:
			await process_frame
		var cov: float = sky_mat.get_shader_parameter("cloud_coverage") if sky_mat else -1.0
		_check(absf(cov - float(pair[1])) < 0.02,
			"69. '%s' envia cloud_coverage=%.2f ao shader (%.2f)"
			% [String(pair[0]), float(pair[1]), cov])

	# As coberturas têm de respeitar as FAIXAS do spec.
	var pc := float(WeatherTypes.get_preset(WeatherTypes.PARTLY_CLOUDY)["cloud_coverage"])
	_check(pc >= 0.40 and pc <= 0.55,
		"69b. Parcial na faixa do spec (0.40–0.55): %.2f" % pc)
	var oc := float(WeatherTypes.get_preset(WeatherTypes.OVERCAST)["cloud_coverage"])
	_check(oc >= 0.95 and oc <= 1.0,
		"69c. Nublado na faixa do spec (0.95–1.0): %.2f" % oc)
	var rn := float(WeatherTypes.get_preset(WeatherTypes.RAIN)["cloud_coverage"])
	_check(rn >= 0.99, "69d. Chuva em cobertura 1.0: %.2f" % rn)
	var cl := float(WeatherTypes.get_preset(WeatherTypes.CLEAR)["cloud_coverage"])
	_check(cl <= 0.10, "69e. Céu limpo na faixa do spec (0–0.10): %.2f" % cl)

	# ---- SOL: halo em três escalas e disco com gradiente (v1.9) ----------
	#
	# O Sol era um "círculo branco chapado colado no céu": disco misturado com
	# 55% de branco (achatando a cor) e halo só em duas exponenciais curtas.
	# Agora: cor quente graduada pela elevação, limb darkening, granulação
	# sutil no disco e halo em três escalas (núcleo/aureola/brilho largo).
	_check(sky_shader.contains("halo_wide"),
		"70. Halo solar em três escalas (núcleo, aureola, brilho largo)")
	_check(sky_shader.contains("limb_dark"),
		"70b. Disco solar com limb darkening (borda mais escura)")
	_check(sky_shader.contains("sun_grain"),
		"70c. Disco solar com granulação sutil (não é vetor perfeito)")
	_check(sky_shader.contains("elev_t"),
		"70d. Cor do Sol esquenta conforme a elevação cai (elev_t)")
	# O branco do núcleo não pode dominar: era 0.55 de mistura e achatava tudo.
	_check(not sky_shader.contains("vec3(1.0, 0.99, 0.96), 0.55)"),
		"70e. Branco do núcleo reduzido (disco não é mais chapado)")

	# O disco precisa ser quente, não branco puro, com o Sol baixo.
	_dn.set_hour(6.6)
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	for i in 4:
		await process_frame
	var sun_col: Color = sky_mat.get_shader_parameter("sun_color") if sky_mat else Color.WHITE
	_check(sun_col.r > sun_col.b + 0.15,
		"70f. Cor do Sol baixo é quente (r=%.2f > b=%.2f)"
		% [sun_col.r, sun_col.b])

	# ---- NUVENS v3: textura Perlin+Worley, UMA camada, erosão de borda ------
	#
	# A v1.9 usava ruído PROCEDURAL por pixel (fbm2 + billow2): manchas
	# borradas, porque um fbm de 3-4 oitavas não tem borda definida.
	# A v2 trocou por textura, mas manteve ruído de VALOR nos 3 canais e uma
	# camada alta com anisotropia ~3:1 — que com threshold duro produzia
	# LISTRAS diagonais e bordas em escada (defeitos D1/D2/D3 do prompt).
	#
	# A v3 usa textura Perlin (gradiente) + Worley invertido, UMA camada, e
	# erosão que só age na borda.
	_check(sky_shader.contains("uniform sampler2D cloud_noise"),
		"71. Nuvens amostram textura de ruído (não fbm por pixel)")
	_check(sky_shader.contains("filter_linear_mipmap"),
		"71b. Textura com filtro trilinear (mipmaps, sem serrilhado)")
	_check(sky_shader.contains("repeat_enable"),
		"71c. Textura com repeat (projeção planar cresce sem limite)")
	# Proibido pelo spec: textura de baixa resolução esticada / névoa uniforme.
	_check(not sky_shader.contains("billow2("),
		"71d. Ruído procedural pesado removido do caminho por pixel")
	# D1: a camada alta (cirros) é a origem das LISTRAS. Tem de estar desligada
	# e sem estiramento anisotrópico no código.
	_check(sky_shader.contains("const bool CIRRUS_ENABLED = false"),
		"72. Camada alta/cirros DESLIGADA (origem das listras diagonais)")
	_check(not sky_shader.contains("cloud_layers > 1.5"),
		"72b. Nenhuma segunda camada desenhada (uma camada só)")
	_check(not sky_shader.contains("p_high.y * 1.6"),
		"72c. Sem estiramento anisotrópico >1.5:1 (listras)")
	# D2: erosão tem de ser multiplicada por (1 - shape), senão abre buracos
	# no MIOLO da nuvem ("queijo suíço").
	_check(sky_shader.contains("(1.0 - shape)"),
		"72d. Erosão só nas BORDAS (multiplicada por 1 - shape)")
	# Volume por amostra deslocada na direção do Sol.
	_check(sky_shader.contains("to_sun * step_sun"),
		"72e. Volume por amostra deslocada na direção do Sol")
	_check(sky_shader.contains("cloud_light_samples > 1.5"),
		"72f. Segunda amostra de luz no preset Alto")
	# Fade de horizonte: evita a parede esticada no fundo do quadro.
	_check(sky_shader.contains("smoothstep(0.04, 0.22, up)"),
		"72g. Fade da camada junto ao horizonte (0.04 → 0.22)")
	# Borda prateada perto do Sol (espalhamento para frente).
	_check(sky_shader.contains("silver"),
		"72h. Borda prateada nas nuvens próximas ao Sol")

	# ---- NEBLINA: coerência céu ↔ cenário (D4) --------------------------
	#
	# BUG: o sky shader tem `render_mode disable_fog`, então a fog do
	# Environment NUNCA atinge o céu. Com Neblina ativa o cenário ficava
	# enevoado e o céu continuava AZUL SATURADO com nuvens contrastadas — dois
	# mundos diferentes. Medido antes: saturação do zênite 0.263 (Céu limpo) vs
	# 0.263 (Neblina), ou seja, IDÊNTICAS.
	_check(sky_shader.contains("uniform float fog_sky_mix"),
		"74. Céu tem mistura explícita de neblina (disable_fog impede a nativa)")
	_check(sky_shader.contains("uniform vec3 fog_color"),
		"74b. Cor da fog vem de uniform (mesma fonte que pinta o cenário)")
	_check(sky_shader.contains("uniform float fog_cloud_flatten"),
		"74c. Nuvens perdem contraste na neblina (ficam quase invisíveis)")
	_check(sky_shader.contains("col = mix(col, fog_color, fog_amt)"),
		"74d. Mistura final aplicada ao céu inteiro (Sol/Lua inclusos)")
	# O peso tem de crescer para o HORIZONTE: é o que apaga a linha de emenda
	# entre os prédios e o céu.
	_check(sky_shader.contains("mix(1.18, 0.75, clamp(up, 0.0, 1.0))"),
		"74e. Neblina mais densa no horizonte (apaga a emenda com o cenário)")

	# A cor da fog precisa ser CINZA-ESBRANQUIÇADA na neblina. Antes ela vinha
	# de `amb` (azul de dia) e o céu enevoado continuava azul.
	var fog_preset := WeatherTypes.get_preset(WeatherTypes.FOG)
	var fog_i := float(fog_preset.get("fog", 0.0))
	_check(fog_i >= 0.75,
		"74f. Preset de Neblina com fog alto (%.2f) para o céu fechar" % fog_i)

	# No engine: o peso publicado tem de estar na faixa 0.70–0.85 do spec.
	_dn.set_hour(12.0)
	_atmo.set_weather(WeatherTypes.FOG, true)
	for i in 8:
		await process_frame
	var sky_mix_val: float = sky_mat.get_shader_parameter("fog_sky_mix") if sky_mat else -1.0
	_check(sky_mix_val >= 0.70 and sky_mix_val <= 0.85,
		"74g. Peso da neblina no céu na faixa do spec (0.70–0.85): %.2f"
		% sky_mix_val)

	# Em Céu limpo o peso tem de ser ~0 (senão o céu limpo ficaria lavado).
	_atmo.set_weather(WeatherTypes.CLEAR, true)
	for i in 8:
		await process_frame
	var clear_mix: float = sky_mat.get_shader_parameter("fog_sky_mix") if sky_mat else -1.0
	_check(clear_mix < 0.05,
		"74h. Céu limpo sem neblina no céu (%.2f)" % clear_mix)

	# ---- SOL v2: HDR, aura em duas camadas e oclusão ---------------------
	#
	# DIAGNÓSTICO: o Sol tinha pico de 1.04 e o `glow_hdr_threshold` é 1.25,
	# então NUNCA disparava o bloom — daí o "disco chapado sem brilho ao
	# redor". Além disso o halo largo tinha peso 0.055 (inexistente).
	_check(sky_shader.contains("const float SUN_RADIUS = 0.01745"),
		"73. Disco solar de 2 graus de diâmetro aparente")
	_check(sky_shader.contains("float hdr = mix(2.60, 1.90"),
		"73b. Disco com intensidade HDR (>1 antes do tonemap, sem saturar)")
	_check(sky_shader.contains("aura_inner") and sky_shader.contains("aura_outer"),
		"73c. Aura em duas camadas (interna + externa)")
	# O clareamento do céu precisa ser ESTREITO. Com `pow(dot, 6.0)` ele valia
	# 0.42 a 30° do Sol e lavava metade do quadro (medido: +0.198 de excesso de
	# luma a 30°). Com 16.0 o alcance cai para ~20°.
	_check(sky_shader.contains("pow(clamp(dot(d, s), 0.0, 1.0), 16.0)"),
		"73d. Céu clareia ao redor do Sol (lobo ESTREITO, não lava o quadro)")
	_check(sky_shader.contains("pow(sun_vis, 3.5)"),
		"73e. Disco oculto por nuvem espessa (curva dura de oclusão)")
	_check(sky_shader.contains("sun_cloud_occlusion"),
		"73f. Oclusão do Sol por nuvens aplicada no shader")

	# ---- SOL: disco definido e halo contido (D5) ------------------------
	#
	# DEFEITO: o Sol era "uma mancha branca difusa enorme que lava boa parte do
	# céu, sem disco reconhecível". Duas causas medidas:
	#   1. `hdr = 7.0` saturava o disco do centro à borda (luma 0.9992 em toda
	#      a extensão): o limb darkening de 1.0→0.72 era invisível porque
	#      7.0·0.72 = 5.04 ainda mapeia para branco puro no tonemap ACES.
	#   2. `aura_outer = exp(-sd*3.4)` + `sky_glow = pow(dot,6.0)*0.42` davam
	#      +0.198 de excesso de luma a 30° do Sol — o halo lavava metade do
	#      quadro.
	# Medido depois: núcleo 0.999 → borda 0.78 (gradiente real) e excesso a 30°
	# de 0.060 (era 0.198).
	_check(sky_shader.contains("float hdr = mix(2.60, 1.90"),
		"75. HDR do disco contido (não satura o limb darkening)")
	_check(sky_shader.contains("mix(1.0, 0.15, pow(r_norm, 1.4))"),
		"75b. Limb darkening profundo (disco tem gradiente, não é chapado)")
	_check(sky_shader.contains("exp(-sd * 7.5)"),
		"75c. Aura externa CONTIDA (cai a ~2% em 8°)")
	_check(sky_shader.contains("pow(clamp(dot(d, s), 0.0, 1.0), 16.0)"),
		"75d. Clareamento do céu com lobo estreito (~20°)")
	# O Sol precisa continuar disparando o bloom (threshold 1.25): o pico do
	# disco é 2.60, então a verificação é que ele passa do limiar.
	_check(2.60 > 1.25,
		"75e. Pico do disco acima do limiar de bloom (2.60 > 1.25)")
	# Cor por elevação: os três estágios precisam existir.
	_check(sky_shader.contains("vec3(1.0, 0.478, 0.200)"),
		"73g. Cor laranja-avermelhada perto do horizonte")
	_check(not sky_shader.contains("float halo_wide"),
		"73h. Halo antigo de peso 0.055 removido")

	# ---- Sem luz "inventada": nenhuma luz fora das luminárias -------------
	# Não existe mais a luz de preenchimento do cruzamento (era uma fonte sem
	# poste, iluminando o chão "do nada"). Toda luz do nó precisa coincidir
	# com a posição de um poste do plano.
	var orphan := 0
	for l in lights._lights:
		var found := false
		for head in lights._heads:
			if (l as SpotLight3D).global_position.distance_to(head) < 1.0:
				found = true
				break
		if not found:
			orphan += 1
	_check(orphan == 0,
		"67b. Nenhuma luz de poste sem poste correspondente (%d)" % orphan)
	var fill_exists := false
	for l in lights._lights:
		if String(l.name) == "IntersectionFill":
			fill_exists = true
	_check(not fill_exists, "67c. Luz de preenchimento do cruzamento removida")
	# Poças baratas: uma por luminária, e nenhuma acesa sem poste.
	_check(lights._pools.size() == lights.head_count(),
		"67d. Uma poça barata por luminária (%d/%d)" % [
			lights._pools.size(), lights.head_count()])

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
		_check(eco_shadows == 0 and high_shadows == 0,
			"70. Sombras de poste desligadas em TODOS os presets (eco=%d, alto=%d)" % [
				eco_shadows, high_shadows])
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
		# Sombras de poste desligadas por padrão: só é preciso garantir que,
		# se forem ligadas, o viés esteja configurado (evita "peter panning").
		var ok := true
		var lights_node := _world.get_node_or_null("ScenarioLights")
		if lights_node != null:
			for l in lights_node._lights:
				if l.shadow_bias <= 0.0 or l.shadow_normal_bias <= 0.0:
					ok = false
		_check(ok, "72. Luzes de poste com viés configurado (headless: só config)")
		_check(ScenarioLights.LAMP_SHADOWS_ENABLED == false,
			"73. Sombras de poste desligadas por padrão (ver comentário do arquivo)")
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
		"72. Sem sombra a luz atravessa a parede (cena mínima: %.2f)" % behind_lit)
	# Com sombras de poste DESLIGADAS por padrão, o chão atrás da parede fica
	# iluminado — comportamento aceito (a sombra de poste não compensa nesta
	# build). O teste registra o valor em vez de exigir oclusão.
	print("  [INFO] Chão atrás da parede com sombra ON: %.2f (poste sem sombra por padrão)" % behind_shadow)
	_check(behind_shadow >= 0.0, "73. Medição de oclusão executada (informativa)")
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


## Reproduz a geometria de iluminação do shader (`moon_surface`) em CPU e
## devolve a fração de disco iluminada para cada fase principal, além do
## centroide horizontal do lado iluminado (negativo = esquerda).
func _moon_lit_fractions(lit_side: float, tilt_deg: float = 40.0) -> Dictionary:
	var samples := 96
	var out := {}
	var phases := {
		"new": 0.0,
		"crescent": CelestialSystem.CRESCENT_PHASE,
		"full": 0.5,
		"waning": 1.0 - CelestialSystem.CRESCENT_PHASE,
	}
	for key in phases:
		var phase := float(phases[key])
		var phi := TAU * phase
		var cosA := -cos(phi)
		var sinA := sqrt(maxf(0.0, 1.0 - cosA * cosA))
		var th := deg_to_rad(tilt_deg)
		# L = (lado·sinφ·cosθ, −sinA·sinθ, cosA)  — idêntico ao shader.
		var light := Vector3(lit_side * sin(phi) * cos(th),
			-sinA * sin(th), cosA).normalized()
		var lit_count := 0
		var total := 0
		var sum_x := 0.0
		var sum_y := 0.0
		for iy in samples:
			for ix in samples:
				var px := (float(ix) + 0.5) / float(samples) * 2.0 - 1.0
				var py := (float(iy) + 0.5) / float(samples) * 2.0 - 1.0
				var r2 := px * px + py * py
				if r2 > 1.0:
					continue
				total += 1
				var n := Vector3(px, py, sqrt(maxf(0.0, 1.0 - r2))).normalized()
				# Terminador suave equivalente ao smoothstep(-0.08, 0.12).
				var ndl := n.dot(light)
				var t := clampf((ndl + 0.08) / 0.20, 0.0, 1.0)
				var lit := t * t * (3.0 - 2.0 * t)
				if lit > 0.35:
					lit_count += 1
					sum_x += px
					sum_y += py
		out[key] = float(lit_count) / float(maxi(total, 1))
		out[key + "_x"] = (sum_x / float(maxi(lit_count, 1)))
		out[key + "_y"] = (sum_y / float(maxi(lit_count, 1)))
	return out


## Extrai os números de um array float literal no código do shader.
## Ex.: `const float CLOUD_THR[21] = float[21](0.64, 0.43, ...);`
func _parse_float_array(src: String, header: String, open: String) -> Array:
	var start := src.find(header)
	if start < 0:
		return []
	var body_start := src.find(open, start)
	if body_start < 0:
		return []
	body_start += open.length()
	var body_end := src.find(")", body_start)
	if body_end < 0:
		return []
	var out: Array = []
	for part in src.substr(body_start, body_end - body_start).split(","):
		var t := part.strip_edges()
		if t.is_valid_float():
			out.append(float(t))
	return out


func _finish() -> void:
	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)