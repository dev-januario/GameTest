extends CityWorld
class_name ScenarioWorld
## Raiz do mundo da v0.7.0 — CENÁRIO EXPERIMENTAL de 100 × 100 m.
##
## Substitui o gerador de 25 km² do módulo antigo por um bairro pequeno,
## desenhado à mão, mas MANTÉM a mesma "API de mundo" que o resto do jogo já
## consome (HUD, minimapa, mapa completo, GPS, ciclo dia/noite, tela de
## carregamento). Assim nada de movimentação, câmera, animação ou HUD muda.
##
## Tudo o que os consumidores esperam de `CityMapData` (vias, cruzamentos,
## quadras, POIs, chão) é preenchido aqui a partir de `ScenarioPlan`, e a
## geometria real é construída por `ScenarioBuilder`.

var scenario_root: Node3D
var builder: ScenarioBuilder
var kit: ScenarioKit
## Controlador atmosférico (céu procedural, Sol/Lua, clima dinâmico).
var atmosphere: AtmosphereController
## Qualidade gráfica + limite de FPS.
var graphics: GraphicsSettings
## Modo debug de iluminação (F2): toggles por fonte + medições no HUD.
var lighting_debug: LightingDebug
## Modo debug do céu (F3): força clima/horário/cobertura/vento/camadas.
var sky_debug: SkyDebug


func generate() -> void:
	_report(0.05, "Preparando o bairro…")
	await get_tree().process_frame

	kit = ScenarioKit.new()
	kit.ensure_built()

	_report(0.20, "Construindo vias e calçadas…")
	await get_tree().process_frame

	# 1) Dados mínimos que o resto do jogo lê (mapa, GPS, minimapa).
	data = _build_data()

	_report(0.45, "Erguendo residências…")
	await get_tree().process_frame

	# 2) Geometria do cenário (asfalto, calçadas, casas, sinalização…).
	builder = ScenarioBuilder.new()
	# Detalhe da vegetação: só o preset ALTO usa a geometria refinada. O valor
	# é lido do arquivo de configuração gráfica (antes de existir o nó
	# `GraphicsSettings`), para que o build já saia no nível certo.
	builder.tree_detail = _initial_tree_detail()
	builder.build(self, kit, data.city_seed)
	scenario_root = builder.root

	_report(0.72, "Instalando semáforos e sinalização…")
	await get_tree().process_frame

	# 3) Grafo viário e POIs (GPS + mapa) a partir dos mesmos dados.
	road_graph = RoadGraph.new()
	road_graph.build(data)
	poi_registry = PoiRegistry.new()
	poi_registry.build(data)
	data.build_spatial_index()

	_report(0.86, "Ajustando iluminação…")
	await get_tree().process_frame

	# 4) Ciclo dia/noite (Sol + ambiente), como no mundo antigo.
	day_night = DayNightCycle.new()
	day_night.name = "DayNight"
	if time_config == null:
		time_config = load("res://resources/time_config.tres") as TimeConfig
	if time_config != null:
		day_night.config = time_config
	add_child(day_night)
	var sun := get_node_or_null("../Sun") as DirectionalLight3D
	var we := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	day_night.bind(sun, we.environment if we != null else null)

	# 4a) Sistema atmosférico avançado: céu procedural (sol, lua com fases,
	#     estrelas, via láctea, nuvens em camadas), clima dinâmico, chuva,
	#     relâmpagos e molhagem das superfícies. Ele é o dono da aplicação
	#     visual do ambiente; o DayNightCycle continua dono do relógio.
	atmosphere = AtmosphereController.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	var atmo_cfg := load("res://resources/atmosphere_config.tres") as AtmosphereConfig
	atmosphere.setup(sun, we.environment if we != null else null, kit, atmo_cfg)
	atmosphere.bind_day_night(day_night)
	# A infraestrutura viária reage à chuva: a água corre pela sarjeta
	# até as bocas de lobo. Ligado por sinal para não custar nada em tempo
	# seco.
	atmosphere.wetness_changed.connect(_on_wetness_changed)
	# As árvores balançam com o vento do clima (o shader faz o movimento; aqui
	# só repassamos o valor quando ele muda).
	atmosphere.wind_changed.connect(_on_wind_changed)
	if builder != null:
		builder.set_tree_wind(atmosphere.wind())
	day_night.bind_atmosphere(atmosphere)

	# 4b) Iluminação dos postes (relé fotoelétrico global + pool de luz real).
	#     Recebe o controlador atmosférico (elevação do Sol = gatilho da
	#     fotocélula) e o material do difusor (bulbo branco, compartilhado por
	#     todos os postes, para acenderem juntos).
	var lights := ScenarioLights.new()
	lights.name = "ScenarioLights"
	add_child(lights)
	lights.setup(day_night, atmosphere, kit.lamp_lens)

	# 4c) Qualidade gráfica e limite de FPS (presets econômico/equilibrado/alto).
	graphics = GraphicsSettings.new()
	graphics.name = "GraphicsSettings"
	add_child(graphics)
	var moon := get_node_or_null("../MoonLight") as DirectionalLight3D
	graphics.attach(atmosphere, we.environment if we != null else null, sun, moon)

	# 4d) MODO DEBUG DE ILUMINAÇÃO (F2). Adicionado por ÚLTIMO para que sua
	# aplicação por frame aconteça depois do `AtmosphereController` (que
	# reescreve as luzes a cada frame). Inativo por padrão.
	lighting_debug = LightingDebug.new()
	lighting_debug.name = "LightingDebug"
	add_child(lighting_debug)
	lighting_debug.setup(atmosphere, we.environment if we != null else null, sun,
		moon, lights)

	# 4e) MODO DEBUG DO CÉU (F3): força clima, horário, cobertura, vento e
	# número de camadas de nuvem. Inativo por padrão; só escreve via
	# `AtmosphereController`, nunca no shader diretamente.
	sky_debug = SkyDebug.new()
	sky_debug.name = "SkyDebug"
	add_child(sky_debug)
	sky_debug.setup(atmosphere, day_night)

	# 5) Posiciona o jogador no ponto de nascimento do cenário.
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_method("set_water_source"):
			player.call("set_water_source", data)
		if player is Node3D:
			(player as Node3D).global_position = data.spawn_point

	_report(1.0, "Pronto")
	city_ready.emit(data)


## Reage à mudança de molhagem: liga/atualiza o escoamento da sarjeta.
func _on_wetness_changed(value: float) -> void:
	if builder == null:
		return
	builder.update_gutter_flow(value)


## Repassa o vento atual às árvores.
func _on_wind_changed(value: float) -> void:
	if builder == null:
		return
	builder.set_tree_wind(value)


## Detalhe da vegetação no build. O jogo roda SEMPRE em ULTRA, então a
## vegetação refinada é sempre usada. (Mantido como função para não alterar a
## estrutura e permitir que ferramentas/testes forcem outro nível depois.)
func _initial_tree_detail() -> int:
	return 1


## Preenche `CityMapData` com a malha viária e os POIs do cenário.
##
## As vias são duas (avenida e rua) e os cruzamentos incluem o centro e as
## pontas, para o grafo do GPS ter arestas reais (rota por ruas).
func _build_data() -> CityMapData:
	var d := CityMapData.new()
	d.city_name = "Bairro Experimental"
	d.city_seed = 20261202
	d.extent_x = ScenarioPlan.SIZE
	d.extent_z = ScenarioPlan.SIZE
	d.chunk_size = ScenarioPlan.SIZE
	d.spawn_point = ScenarioPlan.SPAWN
	# O núcleo urbano é plano (height_at()=0) — ruas/casas/GPS/minimapa não
	# mudam. O relevo REAL (com colisão) das praças verdes vive no
	# `ScenarioBuilder.terrain` (malha + trimesh), não no `CityMapData`.
	d.terrain = null

	# --- Vias ---
	var ave_w := ScenarioPlan.AVE_CARRIAGE_OUTER * 2.0 + ScenarioPlan.AVE_MEDIAN_W
	d.roads.append({
		"id": 0, "a": Vector2(-ScenarioPlan.HALF, 0.0),
		"b": Vector2(ScenarioPlan.HALF, 0.0),
		"class": CityTypes.RoadClass.AVENUE, "width": ave_w,
		"median": ScenarioPlan.AVE_MEDIAN_W,
		"one_way": false, "dir": Vector2.RIGHT, "name": "Avenida Principal",
		"lanes": 6, "elevated": false, "bridge": false, "tunnel": false,
		"viaduct": false, "ya": 0.0, "yb": 0.0,
		"lane_layout": RoadLanes.scenario_avenue_layout(),
	})
	d.roads.append({
		"id": 1, "a": Vector2(0.0, -ScenarioPlan.STREET_ASPHALT_END),
		"b": Vector2(0.0, ScenarioPlan.STREET_ASPHALT_END),
		"class": CityTypes.RoadClass.STREET, "width": ScenarioPlan.STREET_ASPHALT_W,
		"one_way": false, "dir": Vector2.DOWN, "name": "Rua Residencial",
		"lanes": 4, "elevated": false, "bridge": false, "tunnel": false,
		"viaduct": false, "ya": 0.0, "yb": 0.0,
		"lane_layout": RoadLanes.scenario_street_layout(),
	})

	# --- Cruzamentos (nós do grafo) ---
	d.intersections.append({"id": 0, "pos": Vector2.ZERO, "roads": [0, 1],
		"district": 0, "signal": true, "roundabout": false})
	d.intersections.append({"id": 1, "pos": Vector2(-ScenarioPlan.HALF, 0.0),
		"roads": [0], "district": 0, "signal": false, "roundabout": false})
	d.intersections.append({"id": 2, "pos": Vector2(ScenarioPlan.HALF, 0.0),
		"roads": [0], "district": 0, "signal": false, "roundabout": false})
	d.intersections.append({"id": 3,
		"pos": Vector2(0.0, -ScenarioPlan.STREET_ASPHALT_END), "roads": [1],
		"district": 0, "signal": false, "roundabout": false})
	d.intersections.append({"id": 4,
		"pos": Vector2(0.0, ScenarioPlan.STREET_ASPHALT_END), "roads": [1],
		"district": 0, "signal": false, "roundabout": false})

	# --- Quadras (leitura do mapa): os 4 quadrantes + as praças internas ---
	for i in ScenarioPlan.quadrant_rects().size():
		d.blocks.append({"id": i, "rect": ScenarioPlan.quadrant_rects()[i],
			"raw_rect": ScenarioPlan.quadrant_rects()[i], "district": 0,
			"park": false, "parking": false, "park_kind": "", "roads": []})
	var bid := d.blocks.size()
	for pr in ScenarioPlan.park_rects():
		d.blocks.append({"id": bid, "rect": pr, "raw_rect": pr, "district": 0,
			"park": true, "parking": false, "park_kind": "plaza", "roads": []})
		bid += 1

	# --- Prédios (pegadas planas para os mapas): casas e edifícios dos lotes ---
	for lot in ScenarioPlan.lot_layout():
		var kind := String(lot.get("kind", "house"))
		d.buildings.append({"id": d.buildings.size(), "rect": ScenarioPlan.building_footprint(lot),
			"height": 9.3 if kind == "building" else 3.0, "floors": 3 if kind == "building" else 1,
			"district": 0, "kind": kind, "block_id": -1, "poi_id": -1})

	# --- POIs (naturais, sem comércio): as duas praças de encerramento ---
	d.pois.append({"id": 0, "category": "park", "name": "Praça Norte",
		"pos": Vector3(0.0, 0.2, ScenarioPlan.STREET_ASPHALT_END + 2.0),
		"district": 0, "block_id": -1, "building_id": -1})
	d.pois.append({"id": 1, "category": "park", "name": "Praça Sul",
		"pos": Vector3(0.0, 0.2, -(ScenarioPlan.STREET_ASPHALT_END + 2.0)),
		"district": 0, "block_id": -1, "building_id": -1})

	return d


## Resumo textual para a HUD de depuração.
func scenario_summary() -> String:
	if builder == null:
		return ""
	var s := builder.stats
	return "%d casas · %d edifícios · %d árvores · %d postes · %d semáforos · %d nós" % [
		int(s.get("houses", 0)), int(s.get("buildings", 0)),
		int(s.get("trees", 0)), int(s.get("lamps", 0)),
		int(s.get("signals", 0)), int(s.get("draw_nodes", 0))]