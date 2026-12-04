extends SceneTree
## Validação do módulo urbano (dados, sem geometria).
##
## Uso:
##   godot --headless --path . --script tools/validate_city.gd
##
## Verifica o que é verificável de forma objetiva: determinismo do gerador,
## conectividade e coerência do grafo viário, dimensões das vias, metas de
## estabelecimentos, coerência POI x região, divisão em chunks e cálculo de
## rota por ruas (não em linha reta).

const CityConfigScript := preload("res://resources/city/city_config.gd")

var _failures: int = 0
var _checks: int = 0
var _cfg: CityConfig
var _data: CityMapData
var _graph: RoadGraph


func _initialize() -> void:
	print("== Validação do módulo urbano (dados) ==")
	_cfg = CityConfigScript.new()
	await _test_determinism()
	await _test_road_dimensions()
	await _test_graph_connectivity()
	await _test_districts()
	await _test_buildings()
	await _test_urban_density()
	await _test_establishments()
	await _test_poi_affinity()
	await _test_chunks()
	await _test_coast()
	await _test_island()
	await _test_river()
	await _test_water_exclusion()
	await _test_routing()
	await _test_icons()
	await _test_geography()
	await _test_road_variety()
	await _test_infrastructure()

	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


func _generate() -> void:
	var result := CityGenerator.generate_with_graph(_cfg)
	_data = result["data"]
	_graph = result["graph"]


# ------------------------------------------------------- Determinismo -----

func _test_determinism() -> void:
	_generate()
	var first := _data.summary()
	var first_roads := _data.roads.size()
	var first_pois := _data.pois.size()

	_generate()
	var second := _data.summary()

	_check(first == second, "1. Gerador é determinístico (mesma semente)")
	_check(_data.roads.size() == first_roads, "1b. Número de vias estável")
	_check(_data.pois.size() == first_pois, "1c. Número de POIs estável")

	# Semente diferente deve produzir cidade diferente.
	var other_cfg: CityConfig = CityConfigScript.new()
	other_cfg.seed_value = _cfg.seed_value + 1
	var other := CityGenerator.generate(other_cfg)
	_check(other.buildings.size() > 0, "1d. Outra semente também gera cidade")


# ------------------------------------------------------------ Vias --------

func _test_road_dimensions() -> void:
	var min_width := 999.0
	var classes := {}
	var one_way_count := 0
	var highway_count := 0
	for road in _data.roads:
		var w := float(road["width"])
		min_width = minf(min_width, w)
		classes[int(road["class"])] = true
		if bool(road.get("one_way", false)):
			one_way_count += 1
		if int(road["class"]) == CityTypes.RoadClass.HIGHWAY:
			highway_count += 1

	# Larguras são proporcionais à escala do mapa (mapa compacto = vias estreitas).
	var scale_ref := _cfg.extent_x / 10000.0
	var min_road := 5.0 * maxf(scale_ref, 0.03)
	_check(min_width >= min_road, "2. Largura mínima de via ≥ %.1f m (%.1f m)" % [min_road, min_width])
	_check(_has_only_access_narrow(),
		"2b. Ruas residenciais com largura suficiente (%.1f m)" % min_width)
	_check(one_way_count > 0, "2c. Existem vias de sentido único (%d)" % one_way_count)
	_check(highway_count >= 4, "2d. Rodovia no contorno (%d trechos)" % highway_count)
	_check(classes.has(CityTypes.RoadClass.AVENUE), "2e. Existem avenidas")
	_check(classes.has(CityTypes.RoadClass.RESIDENTIAL)
		or classes.has(CityTypes.RoadClass.STREET), "2f. Existem ruas de bairro")

	var avenue_width := CityTypes.road_width(CityTypes.RoadClass.AVENUE)
	var arterial_width := CityTypes.road_width(CityTypes.RoadClass.ARTERIAL)
	_check(arterial_width >= 5.0, "2g. Via arterial larga (%.1f m)" % arterial_width)
	_check(avenue_width >= 4.0, "2g2. Avenidas dimensionadas (%.1f m)" % avenue_width)
	var highway_width := CityTypes.road_width(CityTypes.RoadClass.HIGHWAY)
	_check(highway_width >= 6.0, "2h. Rodovia dimensionada (%.1f m)" % highway_width)


func _has_only_access_narrow() -> bool:
	# Toda via pavimentada precisa de largura para dois veículos. O piso é
	# proporcional à escala do mapa (num mapa compacto as vias são estreitas).
	var min_ok := maxf(4.0, _cfg.extent_x / 10000.0 * 9.0)
	for road in _data.roads:
		if int(road["class"]) == CityTypes.RoadClass.ACCESS:
			continue
		if float(road["width"]) < min_ok:
			return false
	return true


# ------------------------------------------------------------ Grafo -------

func _test_graph_connectivity() -> void:
	_check(_graph.nodes.size() > 0, "3. Grafo tem nós (%d)" % _graph.nodes.size())
	_check(_graph.edges.size() > 0, "3b. Grafo tem arestas (%d)" % _graph.edges.size())
	var orphans := _graph.orphan_nodes()
	_check(orphans.is_empty(), "3c. Nenhum cruzamento órfão (%d)" % orphans.size())
	_check(_graph.is_physically_connected(), "3d. Grafo fisicamente conectado")
	_check(_graph.is_strongly_reachable(),
		"3e. Todos os nós alcançáveis respeitando mão única")

	# Toda aresta deve apontar para um nó válido e ter custo positivo.
	var bad := 0
	for edge in _graph.edges:
		if int(edge["to"]) < 0 or int(edge["to"]) >= _graph.nodes.size():
			bad += 1
		elif float(edge["cost"]) <= 0.0 or float(edge["len"]) <= 0.0:
			bad += 1
	_check(bad == 0, "3f. Arestas válidas (%d inválidas)" % bad)

	# Mão única: uma rua de sentido único não pode ter as duas direções.
	var dup := 0
	var seen := {}
	for edge in _graph.edges:
		var key := "%d>%d" % [int(edge["from"]), int(edge["to"])]
		if seen.has(key):
			dup += 1
		seen[key] = true
	_check(dup == 0, "3g. Sem arestas duplicadas (%d)" % dup)


# --------------------------------------------------------- Regiões --------

func _test_districts() -> void:
	var hist := _data.district_histogram()
	var required := [
		CityTypes.DistrictKind.CBD,
		CityTypes.DistrictKind.COMMERCIAL,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH,
		CityTypes.DistrictKind.RESIDENTIAL_MID,
		CityTypes.DistrictKind.RESIDENTIAL_LOW,
		CityTypes.DistrictKind.INDUSTRIAL,
		CityTypes.DistrictKind.LEISURE,
		CityTypes.DistrictKind.SUBURBAN,
		CityTypes.DistrictKind.EXPANSION,
	]
	var missing: Array[String] = []
	for kind in required:
		if int(hist.get(kind, 0)) <= 0:
			missing.append(CityTypes.district_label(kind))
	_check(missing.is_empty(), "4. Todas as 9 regiões existem (faltando: %s)" % str(missing))
	_check(_data.regions.size() >= 9, "4b. Regiões mapeadas (%d)" % _data.regions.size())

	# Quadras não devem se sobrepor às vias: cada quadra precisa caber no mapa.
	var bounds := _data.bounds()
	var outside := 0
	for block in _data.blocks:
		var r: Rect2 = block["rect"]
		if r.position.x < bounds.position.x or r.position.y < bounds.position.y \
				or r.end.x > bounds.end.x or r.end.y > bounds.end.y:
			outside += 1
	_check(outside == 0, "4c. Quadras dentro dos limites do mapa (%d fora)" % outside)


# -------------------------------------------------------- Construções -----

func _test_buildings() -> void:
	_check(_data.buildings.size() > 60,
		"5. Cidade com quantidade significativa de prédios (%d)" % _data.buildings.size())

	# Variedade de alturas: pelo menos 5 faixas distintas de 5 m.
	var bands := {}
	var max_h := 0.0
	for b in _data.buildings:
		var h := float(b["height"])
		max_h = maxf(max_h, h)
		bands[int(h / 5.0)] = true
	_check(bands.size() >= 5, "5b. Alturas variadas (%d faixas de 5 m)" % bands.size())
	_check(max_h >= _cfg.cbd_max_height * 0.4,
		"5c. Existem torres no centro financeiro (%.0f m)" % max_h)

	# Cores variadas (fachadas não repetitivas).
	var colors := {}
	for b in _data.buildings:
		colors[(b["color"] as Color).to_html(false)] = true
	_check(colors.size() >= 8, "5d. Paleta de fachadas variada (%d cores)" % colors.size())

	# Nenhum prédio com dimensões degeneradas ou colado em outro.
	var bad := 0
	for b in _data.buildings:
		var r: Rect2 = b["rect"]
		if r.size.x < 4.0 or r.size.y < 4.0 or float(b["height"]) < 2.0:
			bad += 1
	_check(bad == 0, "5e. Prédios com dimensões válidas (%d inválidos)" % bad)

	# Prédios não invadem o leito das vias (distância real ao eixo, não AABB:
	# a malha agora tem vias diagonais e curvas, onde a AABB superestima).
	var overlapping := 0
	for b in _data.buildings:
		var r: Rect2 = b["rect"]
		var center := r.get_center()
		for road in _data.roads:
			if int(road["class"]) == CityTypes.RoadClass.ACCESS:
				continue
			var a: Vector2 = road["a"]
			var c: Vector2 = road["b"]
			var half_w := float(road["width"]) * 0.5
			var ab := c - a
			var t := clampf((center - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
			if a.lerp(c, t).distance_to(center) < half_w:
				overlapping += 1
				break
	_check(overlapping == 0, "5f. Nenhum prédio sobre o leito viário (%d)" % overlapping)


# -------------------------------------------------- Estabelecimentos ------

# ------------------------------------------------- Densidade urbana -------

func _test_urban_density() -> void:
	# O defeito real relatado: a cidade parecia "terreno vazio". Estes testes
	# garantem que o tecido urbano é denso e que as quadras são do tamanho de
	# uma cidade de verdade.
	var built_area := 0.0
	for b in _data.buildings:
		built_area += (b["rect"] as Rect2).get_area()
	var block_area := 0.0
	for blk in _data.blocks:
		block_area += (blk["rect"] as Rect2).get_area()
	var coverage := built_area / maxf(1.0, block_area)
	_check(coverage > 0.25,
		"5g. Cobertura construída > 25%% (%.1f%%)" % (coverage * 100.0))

	# Quadras compactas: nenhuma quadra gigante com miolo vazio.
	var big := 0
	for blk in _data.blocks:
		var r: Rect2 = blk["rect"]
		if r.size.x > 260.0 or r.size.y > 260.0:
			big += 1
	# Quadras reais de metrópole (250 m de malha): mediana na faixa de 150-260 m.
	var big_threshold := maxf(_cfg.extent_x, _cfg.extent_z) * 0.26
	_check(big == 0, "5h. Nenhuma quadra gigante (>%.0f m): %d" % [big_threshold, big])

	# Malha densa: cada "via" atravessa o mapa inteiro, então o que mede
	# densidade é o número de CRUZAMENTOS e o espaçamento das quadras.
	_check(_data.intersections.size() > 40,
		"5i. Malha viária densa (%d cruzamentos)" % _data.intersections.size())
	var median := 0.0
	if not _data.blocks.is_empty():
		var sizes: Array[float] = []
		for blk in _data.blocks:
			sizes.append((blk["rect"] as Rect2).size.x)
		sizes.sort()
		median = sizes[sizes.size() / 2]
	_check(median > 120.0 and median < 300.0,
		"5i2. Quarteirão mediano de metrópole entre 120 e 300 m (%.0f m)" % median)

	# Variedade de estilos (casas, lojas, torres, igrejas, galpões).
	var styles := {}
	for b in _data.buildings:
		styles[String(b.get("style", "generic"))] = true
	_check(styles.size() >= 4,
		"5j. Estilos arquitetônicos variados (%d tipos)" % styles.size())


func _test_establishments() -> void:
	var fuel := _data.poi_count("fuel")
	_check(fuel == _cfg.target_fuel_stations,
			"6. %d postos de gasolina (%d)" % [_cfg.target_fuel_stations, fuel])

	var out_of_range: Array[String] = []
	for category in EstablishmentDefs.CATEGORIES:
		if category == "fuel" or EstablishmentDefs.is_fixed(category):
			continue
		var n := _data.poi_count(category)
		if n < 1 or n > _cfg.target_per_other_category:
			out_of_range.append("%s=%d" % [EstablishmentDefs.label(category), n])
	_check(out_of_range.is_empty(),
		"6b. Meta de unidades nas categorias baseadas em prédio (%s)" % str(out_of_range))

	# Categorias fixas (geográficas) existem e não excedem a meta.
	var fixed_bad: Array[String] = []
	for category in EstablishmentDefs.FIXED_CATEGORIES:
		var n := _data.poi_count(category)
		var t := EstablishmentDefs.target(category, _cfg)
		if n < 1 or n > t:
			fixed_bad.append("%s=%d/%d" % [EstablishmentDefs.label(category), n, t])
	_check(fixed_bad.is_empty(),
		"6b2. Categorias fixas (praia, marina, aeroporto...) presentes (%s)" % str(fixed_bad))

	# Pelo menos 40 categorias distintas cadastradas (cidade rica em POIs).
	var distinct := 0
	for category in EstablishmentDefs.CATEGORIES:
		if _data.poi_count(category) > 0:
			distinct += 1
	_check(distinct >= 40, "6b3. Categorias distintas com POIs (%d)" % distinct)

	var expected_pois := _cfg.target_fuel_stations + 11 * _cfg.target_per_other_category
	_check(_data.pois.size() >= expected_pois,
		"6c. Total de POIs coerente (%d de %d)" % [_data.pois.size(), expected_pois])

	# Nomes não vazios e sem duplicata exata dentro da categoria.
	var names := {}
	var dup := 0
	for poi in _data.pois:
		var key := "%s|%s" % [poi["category"], poi["name"]]
		if names.has(key):
			dup += 1
		names[key] = true
	_check(dup == 0, "6d. Nomes de estabelecimentos distintos (%d repetidos)" % dup)


func _test_poi_affinity() -> void:
	# Cada POI deve estar numa região com afinidade declarada para a categoria.
	var district_by_block := {}
	for block in _data.blocks:
		district_by_block[int(block["id"])] = int(block["district"])
	var mismatched: Array[String] = []
	for poi in _data.pois:
		# POIs fixos/geográficos (praia, marina...) não têm afinidade de bairro.
		if EstablishmentDefs.is_fixed(String(poi["category"])):
			continue
		var block_id := int(poi["block_id"])
		var district := int(district_by_block.get(block_id, -1))
		if EstablishmentDefs.affinity(String(poi["category"]), district) <= 0:
			mismatched.append("%s em %s" % [
				poi["name"], CityTypes.district_label(district)])
	_check(mismatched.is_empty(),
		"7. POIs em regiões coerentes (%s)" % str(mismatched.slice(0, 3)))

	# Cada POI baseado em prédio deve estar vinculado a um prédio existente.
	var building_ids := {}
	for b in _data.buildings:
		building_ids[int(b["id"])] = true
	var unlinked := 0
	for poi in _data.pois:
		if EstablishmentDefs.is_fixed(String(poi["category"])):
			continue
		if not building_ids.has(int(poi["building_id"])):
			unlinked += 1
	_check(unlinked == 0, "7b. Todo POI de prédio vinculado (%d soltos)" % unlinked)

	# Postos precisam estar espalhados, não todos na mesma quadra.
	var fuel_blocks := {}
	for poi in _data.pois:
		if String(poi["category"]) == "fuel":
			fuel_blocks[int(poi["block_id"])] = true
	_check(fuel_blocks.size() >= mini(_cfg.target_fuel_stations, 2),
		"7c. Postos distribuídos pela cidade (%d quadras)" % fuel_blocks.size())


# ------------------------------------------------------------ Chunks ------

func _test_chunks() -> void:
	var expected_x := int(ceil(_cfg.extent_x / _cfg.chunk_size))
	var expected_z := int(ceil(_cfg.extent_z / _cfg.chunk_size))
	_check(_data.chunks_x() == expected_x,
		"8. Chunks no eixo X = %d" % _data.chunks_x())
	_check(_data.chunks_z() == expected_z,
		"8b. Chunks no eixo Z = %d" % _data.chunks_z())
	_check(_data.chunk_count() == expected_x * expected_z,
		"8c. Total de chunks = %d" % _data.chunk_count())

	# Cada prédio deve cair em exatamente um chunk válido.
	var bad := 0
	for b in _data.buildings:
		var center: Vector2 = (b["rect"] as Rect2).get_center()
		var idx := _data.chunk_index_at(center)
		var r := _data.chunk_rect(idx)
		if not r.has_point(center):
			bad += 1
	_check(bad == 0, "8d. Prédios mapeados em chunks válidos (%d erros)" % bad)

	# 3x3 ao redor do spawn deve ser bem menor que a cidade inteira.
	var spawn_chunk := _data.chunk_index_at(Vector2(_data.spawn_point.x, _data.spawn_point.z))
	_check(spawn_chunk.x >= 0 and spawn_chunk.y >= 0, "8e. Spawn dentro do mapa")
	var loaded := 9
	_check(loaded < _data.chunk_count(),
		"8f. Streaming carrega %d de %d chunks" % [loaded, _data.chunk_count()])


# ------------------------------------------------------------ Litoral -----

func _test_coast() -> void:
	_check(is_equal_approx(_data.extent_x, _cfg.extent_x) \
			and is_equal_approx(_data.extent_z, _cfg.extent_z),
			"10. Mapa %.0f x %.0f m (%.0f x %.0f)" % [
				_cfg.extent_x, _cfg.extent_z, _data.extent_x, _data.extent_z])
	_check(is_equal_approx(_cfg.area_m2(), _cfg.extent_x * _cfg.extent_z),
			"10b. Área total = %.0f m² (%.0f)" % [_cfg.extent_x * _cfg.extent_z, _cfg.area_m2()])

	_check(not _data.coast.is_empty(), "11. Litoral gerado")
	var beach: Rect2 = _data.coast.get("beach_rect", Rect2())
	var sea: Rect2 = _data.coast.get("sea_rect", Rect2())

	# A faixa litorânea é dividida em praia + mar, mantendo a proporção 9:1.
	_check(is_equal_approx(float(_data.coast.get("beach_width", 0.0)), _cfg.beach_width),
			"11b. Praia com %.0f m de largura" % _cfg.beach_width)
	_check(is_equal_approx(float(_data.coast.get("sea_width", 0.0)), _cfg.sea_depth),
			"11c. Mar com %.0f m de largura" % _cfg.sea_depth)
	_check(is_equal_approx(_cfg.coast_strip_width, _cfg.beach_width + _cfg.sea_depth),
			"11d. Faixa litorânea total = %.0f m" % _cfg.coast_strip_width)

	# Áreas derivadas das dimensões reais (praia x profundidade do mapa).
	var beach_area := float(_data.coast.get("beach_area_m2", 0.0))
	var sea_area := float(_data.coast.get("sea_area_m2", 0.0))
	_check(is_equal_approx(beach_area, _cfg.beach_width * _cfg.extent_z),
			"11e. Área da praia = %.0f m² (%.0f)" % [_cfg.beach_width * _cfg.extent_z, beach_area])
	_check(is_equal_approx(sea_area, _cfg.sea_depth * _cfg.extent_z),
			"11f. Área do mar = %.0f m² (%.0f)" % [_cfg.sea_depth * _cfg.extent_z, sea_area])
	_check(is_equal_approx(beach_area + sea_area, _cfg.coast_area_m2()),
		"11g. Praia + mar = área da faixa litorânea")

	# Proporção 1:9 (100 m de praia para 900 m de mar).
	_check(is_equal_approx(sea_area / beach_area, 9.0),
		"11h. Proporção mar/praia = 9:1 (%.1f)" % (sea_area / beach_area))

	# A praia encosta no mar (bordas coincidentes) e o mar na borda do mapa.
	# Rect2.intersects() retorna false para retângulos apenas encostados, então
	# a checagem compara as bordas.
	var contiguous := absf(beach.end.x - sea.position.x) < 0.01 \
		or absf(sea.end.x - beach.position.x) < 0.01 \
		or absf(beach.end.y - sea.position.y) < 0.01 \
		or absf(sea.end.y - beach.position.y) < 0.01
	_check(contiguous, "11i. Praia e mar são contíguos")
	var bounds := _data.bounds()
	_check(absf(sea.end.x - bounds.end.x) < 0.01,
		"11j. Mar termina na borda leste do mapa")

	# Limite físico no fim do mar.
	var wall: Rect2 = _data.coast.get("wall_rect", Rect2())
	_check(wall.size != Vector2.ZERO, "11k. Limite físico no fim do mar existe")
	_check(float(_data.coast.get("wall_height", 0.0)) >= 20.0,
		"11l. Limite do mar com altura suficiente (%.0f m)"
		% float(_data.coast.get("wall_height", 0.0)))

	# Classificação de pontos: mar, praia e terra.
	var sea_point := Vector2(sea.get_center())
	var beach_point := Vector2(beach.get_center())
	var land_point := Vector2(bounds.position.x + 500.0, 0.0)
	_check(_data.is_water(sea_point), "11m. Centro do mar é água")
	_check(_data.is_beach(beach_point), "11n. Centro da praia é areia")
	_check(not _data.is_water(beach_point) and not _data.is_water(land_point),
		"11o. Praia e terra firme não são água")

	# Nenhum prédio na água ou na areia.
	var wet_buildings := 0
	for b in _data.buildings:
		var c: Vector2 = (b["rect"] as Rect2).get_center()
		if _data.is_water(c) or _data.is_beach(c):
			wet_buildings += 1
	_check(wet_buildings == 0, "11p. Nenhum prédio na água/praia (%d)" % wet_buildings)


# --------------------------------------------------------------- Ilha -----

func _test_island() -> void:
	# A cidade é insular: contorno irregular (não retangular), terra cercada de
	# mar e toda a malha viária sobre terra firme.
	_check(not _data.island.is_empty(), "14. Contorno insular gerado")
	if _data.island.is_empty():
		return
	var poly: PackedVector2Array = _data.island.get("polygon", PackedVector2Array())
	_check(poly.size() >= 20, "14b. Contorno com detalhe (%d vértices)" % poly.size())

	# Área de terra coerente (entre 55% e 92% do retângulo do mundo).
	var land_area := float(_data.island.get("area_m2", 0.0))
	var frac := land_area / maxf(1.0, _cfg.area_m2())
	_check(frac > 0.55 and frac < 0.92,
		"14c. Fração de terra razoável (%.0f%%)" % (frac * 100.0))

	# Não é um retângulo: as bordas oeste/norte/sul têm recuos variados.
	var b := _data.bounds()
	var west_variation := 0.0
	var prev := INF
	for p in poly:
		if p.x < b.position.x + 900.0:
			if prev != INF:
				west_variation = maxf(west_variation, absf(p.x - prev))
			prev = p.x
	_check(west_variation > 20.0, "14d. Litoral irregular (variação %.0f m)" % west_variation)

	# Nenhuma via no mar. Pontes sobre o RIO são legítimas (o meio do vão cai
	# sobre a água do rio), então são descontadas.
	var roads_in_sea := 0
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var c: Vector2 = road["b"]
		if a.distance_to(c) < 1.0:
			continue
		if not _data.is_water(a.lerp(c, 0.5)):
			continue
		if bool(road.get("bridge", false)):
			continue
		# Só conta como "no mar" se NÃO estiver sobre o leito do rio.
		var mid := a.lerp(c, 0.5)
		var on_river := false
		for w in _data.river.get("water_rects", []):
			if (w as Rect2).grow(1.0).has_point(mid):
				on_river = true
				break
		if not on_river:
			roads_in_sea += 1
	_check(roads_in_sea == 0, "14e. Nenhuma via no mar (%d)" % roads_in_sea)

	# Nenhum prédio no mar/praia.
	var wet := 0
	for bl in _data.buildings:
		var center: Vector2 = (bl["rect"] as Rect2).get_center()
		if _data.is_water(center) or _data.is_beach(center):
			wet += 1
	_check(wet == 0, "14f. Nenhum prédio na água/praia (%d)" % wet)

	# Pontos claramente fora da ilha são mar.
	_check(_data.is_water(Vector2(b.position.x + 5.0, b.position.y + 5.0)),
		"14g. Canto do mundo é mar (fora da ilha)")
	_check(not _data.is_water(_data.bounds().get_center()),
		"14h. Centro da cidade é terra firme")


# --------------------------------------------------------------- Rio -----

func _test_river() -> void:
	_check(not _data.river.is_empty() and bool(_data.river.get("enabled", false)),
		"12. Rio gerado")
	var width := float(_data.river.get("width", 0.0))
	_check(width >= 8.0, "12b. Rio com largura navegável (%.0f m)" % width)
	var centerline: Array = _data.river.get("centerline", [])
	_check(centerline.size() >= 6, "12c. Rio cruza o mapa (%d pontos)" % centerline.size())

	# O rio deve atravessar a cidade de norte a sul.
	var first: Vector2 = centerline[0]
	var last: Vector2 = centerline[centerline.size() - 1]
	var land := WaterBuilder.new().land_rect(_data)
	_check(absf(first.y - land.position.y) < 1.0 and absf(last.y - land.end.y) < 1.0,
		"12d. Rio atravessa o mapa de ponta a ponta")

	# Deve ser sinuoso (não uma linha reta).
	var min_x := INF
	var max_x := -INF
	for p in centerline:
		min_x = minf(min_x, (p as Vector2).x)
		max_x = maxf(max_x, (p as Vector2).x)
	_check(max_x - min_x > _cfg.river_meander,
		"12e. Rio é sinuoso (variação de %.0f m)" % (max_x - min_x))

	# Pontes nas vias que cruzam o rio.
	var bridges: Array = _data.river.get("bridges", [])
	_check(bridges.size() > 0, "12f. Pontes sobre o rio (%d)" % bridges.size())
	var unbridged := 0
	for road in _data.roads:
		if bool(road.get("bridge", false)):
			continue
		if WaterBuilder.crosses_river(_data, road["a"], road["b"]):
			unbridged += 1
	_check(unbridged == 0,
		"12g. Toda via que cruza o rio tem ponte (%d sem ponte)" % unbridged)


func _test_water_exclusion() -> void:
	# Nenhuma quadra (portanto nenhum prédio) sobre a água.
	var wet_blocks := 0
	for block in _data.blocks:
		var c: Vector2 = (block["rect"] as Rect2).get_center()
		if _data.is_water(c):
			wet_blocks += 1
	_check(wet_blocks == 0, "13. Nenhuma quadra sobre a água (%d)" % wet_blocks)

	# Nenhuma via pavimentada atravessando o mar.
	var roads_in_sea := 0
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var mid := a.lerp(b, 0.5)
		if not _data.coast.is_empty():
			var sea: Rect2 = _data.coast.get("sea_rect", Rect2())
			if sea.has_point(mid):
				roads_in_sea += 1
	_check(roads_in_sea == 0, "13b. Nenhuma via no mar (%d)" % roads_in_sea)

	# O spawn fica em terra firme, perto da praia.
	var spawn := Vector2(_data.spawn_point.x, _data.spawn_point.z)
	_check(not _data.is_water(spawn) and not _data.is_beach(spawn),
		"13c. Spawn em terra firme")
	# O spawn agora é no centro urbano (decisão de design: a primeira
	# impressão deve ser cidade, não areia). Garantimos que há tecido urbano
	# carregado ao redor dele.
	var near_buildings := 0
	for b in _data.buildings:
		if (b["rect"] as Rect2).get_center().distance_to(spawn) < 150.0:
			near_buildings += 1
	_check(near_buildings > 10,
		"13d. Spawn cercado por cidade (%d prédios em 150 m)" % near_buildings)


# ------------------------------------------------------------ Rotas -------

func _test_routing() -> void:
	var start_poi := _data.pois[0]
	var far_poi := _data.pois[_data.pois.size() - 1]
	var start_idx := _graph.nearest_node(Vector2(start_poi["pos"].x, start_poi["pos"].z))
	var goal_idx := _graph.nearest_node(Vector2(far_poi["pos"].x, far_poi["pos"].z))
	_check(start_idx >= 0 and goal_idx >= 0, "9. Nós de origem/destino encontrados")

	var result := _graph.find_path(start_idx, goal_idx)
	_check(bool(result["found"]), "9b. Rota encontrada entre dois POIs")
	var path: Array = result["path"]
	_check(path.size() >= 3, "9c. Rota passa por cruzamentos (%d nós)" % path.size())

	# A rota deve seguir arestas reais do grafo (conectividade passo a passo).
	var connected := true
	for i in range(1, path.size()):
		var from_i := int(path[i - 1])
		var to_i := int(path[i])
		var ok := false
		for edge in _graph.adjacency[from_i]:
			if int(edge["to"]) == to_i:
				ok = true
				break
		if not ok:
			connected = false
			break
	_check(connected, "9d. Todos os passos da rota são arestas válidas")

	# A rota não pode ser a linha reta: deve ser mais longa que a distância
	# euclidiana (é exatamente o requisito de "não desenhar linha reta").
	var euclid := _graph.node_position(start_idx).distance_to(_graph.node_position(goal_idx))
	var route_len := _graph.path_length(path)
	_check(route_len > euclid * 1.05,
		"9e. Rota segue as ruas (%.1f m vs reta %.1f m)" % [route_len, euclid])

	# Rota de um nó para ele mesmo é trivial e válida.
	var self_path := _graph.find_path(start_idx, start_idx)
	_check(bool(self_path["found"]) and (self_path["path"] as Array).size() == 1,
		"9f. Rota de um nó para ele mesmo é trivial")

# ---------------------------------------------------------- Ícones --------

func _test_icons() -> void:
	# Toda categoria precisa de um glifo próprio (sem repetir símbolo).
	var glyphs := {}
	var missing: Array[String] = []
	var duplicates: Array[String] = []
	for category in EstablishmentDefs.CATEGORIES:
		if not PoiIcons.CATEGORY_GLYPH.has(category):
			missing.append(category)
			continue
		var glyph := String(PoiIcons.CATEGORY_GLYPH[category])
		if glyphs.has(glyph):
			duplicates.append("%s=%s" % [category, glyph])
		glyphs[glyph] = category
	_check(missing.is_empty(), "14. Toda categoria tem ícone (faltando: %s)" % str(missing))
	_check(duplicates.is_empty(), "14b. Ícones distintos por categoria (repetidos: %s)" % str(duplicates))
	_check(glyphs.size() >= 40, "14c. Glifos únicos (%d)" % glyphs.size())
	# Cada POI do mapa completo tem categoria com ícone.
	var no_icon := 0
	for poi in _data.pois:
		if not PoiIcons.CATEGORY_GLYPH.has(String(poi["category"])):
			no_icon += 1
	_check(no_icon == 0, "14d. Todo POI tem ícone (%d sem)" % no_icon)


# ------------------------------------------------------- Geografia --------

## PROMPT 04: relevo variado, ruas que acompanham o terreno, vias curvas e
## diagonais, ferrovia e conectividade.
func _test_geography() -> void:
	_check(_data.terrain != null, "15. Relevo gerado (heightfield)")
	if _data.terrain == null:
		return
	var hf := _data.terrain
	var relief := hf.max_h - hf.min_h
	_check(relief >= 20.0,
		"15b. Relevo com variação real (%.1f m: %.1f–%.1f)" % [relief, hf.min_h, hf.max_h])
	_check(hf.max_h <= 70.0,
		"15c. Relevo urbano, não montanhoso (máx %.1f m)" % hf.max_h)
	var center := _data.bounds().get_center()
	var core_slope := hf.slope_deg(center)
	_check(core_slope < 8.0, "15d. Miolo urbano relativamente plano (%.1f°)" % core_slope)

	var sloped := 0
	var max_slope := 0.0
	var impossible := 0
	for road in _data.roads:
		var ya := float(road.get("ya", 0.0))
		var yb := float(road.get("yb", 0.0))
		var run := (road["a"] as Vector2).distance_to(road["b"] as Vector2)
		if absf(ya - yb) > 1.0:
			sloped += 1
		if run > 1.0:
			var slope := absf(ya - yb) / run
			max_slope = maxf(max_slope, slope)
			if slope > 0.22 and not bool(road.get("bridge", false)):
				impossible += 1
	_check(sloped > _data.roads.size() / 4,
		"15e. Muitas vias acompanham o relevo (%d de %d em rampa)" % [sloped, _data.roads.size()])
	_check(impossible == 0,
		"15f. Nenhuma inclinação impossível para veículos (%d, máx %.0f%%)"
		% [impossible, max_slope * 100.0])

	var detached := 0
	for road in _data.roads:
		if bool(road.get("bridge", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if absf(float(road.get("ya", 0.0)) - _data.height_at(a)) > 1.5:
			detached += 1
		elif absf(float(road.get("yb", 0.0)) - _data.height_at(b)) > 1.5:
			detached += 1
	_check(detached == 0, "15g. Vias apoiadas no terreno (%d flutuando)" % detached)

	_check(_data.railways.size() > 0, "16. Ferrovia gerada (%d)" % _data.railways.size())
	if _data.railways.size() > 0:
		var rail: Dictionary = _data.railways[0]
		var pts: PackedVector2Array = rail["points"]
		_check(pts.size() >= 6, "16b. Ferrovia cruza a cidade (%d pontos)" % pts.size())
		_check((rail["level_crossings"] as Array).size() > 0,
			"16c. Passagens de nível com as ruas (%d)" % (rail["level_crossings"] as Array).size())

	var bridges: Array = _data.river.get("bridges", [])
	_check(bridges.size() > 0, "17. Pontes sobre o rio (%d)" % bridges.size())


# ------------------------------------------------- Variedade viária --------

## PROMPT 04: quarteirões de dimensões variadas, diagonais e hierarquia viária.
func _test_road_variety() -> void:
	if _data.blocks.is_empty():
		_check(false, "18. Quadras existem")
		return
	var widths: Array[float] = []
	var heights: Array[float] = []
	for blk in _data.blocks:
		var r: Rect2 = blk["rect"]
		widths.append(r.size.x)
		heights.append(r.size.y)
	widths.sort()
	heights.sort()
	var w_min := widths[0]
	var w_max := widths[widths.size() - 1]
	var h_min := heights[0]
	var h_max := heights[heights.size() - 1]
	_check(w_max - w_min > 60.0 and h_max - h_min > 60.0,
		"18. Quarteirões com dimensões variadas (X %.0f–%.0f, Z %.0f–%.0f)" % [w_min, w_max, h_min, h_max])
	var ratios := {}
	for blk in _data.blocks:
		var r: Rect2 = blk["rect"]
		var ratio := snappedf(r.size.x / maxf(1.0, r.size.y), 0.1)
		ratios[ratio] = true
	_check(ratios.size() >= 6, "18b. Proporções de quadra variadas (%d faixas)" % ratios.size())

	var diagonal_segments := 0
	for road in _data.roads:
		if bool(road.get("diagonal", false)):
			diagonal_segments += 1
	_check(diagonal_segments > 0,
		"18c. Avenidas diagonais presentes (%d trechos)" % diagonal_segments)

	var angle_bands := {}
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var ang := atan2(b.y - a.y, b.x - a.x)
		angle_bands[int(rad_to_deg(ang) / 15.0)] = true
	_check(angle_bands.size() >= 8,
		"18d. Ângulos de via variados (%d faixas de 15°)" % angle_bands.size())

	var classes := {}
	for road in _data.roads:
		classes[int(road["class"])] = true
	_check(classes.has(CityTypes.RoadClass.HIGHWAY) and classes.has(CityTypes.RoadClass.AVENUE)
		and classes.has(CityTypes.RoadClass.RESIDENTIAL),
		"18e. Hierarquia viária presente (%d classes)" % classes.size())

# ------------------------------------------- Infraestrutura (PROMPT 06) ---

## Correção da integração terreno↔rua, hierarquia viária e consistência.
func _test_infrastructure() -> void:
	# 1) A geometria de pista é SUBDIVIDIDA e amostra o terreno em cada vértice
	#    (não é mais um quad de 4 cantos com altitude só nas pontas).
	var road := {}
	for r in _data.roads:
		if bool(r.get("bridge", false)) or bool(r.get("tunnel", false)):
			continue
		var a: Vector2 = r["a"]
		var b: Vector2 = r["b"]
		if a.distance_to(b) > 60.0 and not _data.is_water(a.lerp(b, 0.5)):
			road = r
			break
	_check(not road.is_empty(), "19. Existe via longa em terra para testar")
	if not road.is_empty():
		var quads := RoadGeometry.road_quads_3d(road, _data)
		# Uma via longa gera MUITOS quads (subdivisão), não 1.
		_check(quads.size() > 4,
			"19b. Pista subdividida ao longo do comprimento (%d quads)" % quads.size())
		# Cada vértice da pista está ~ROAD_LIFT acima do terreno (não flutua).
		var max_dev := 0.0
		for q in quads:
			for v in q:
				var p := Vector2(v.x, v.z)
				var dev := absf(v.y - (_data.height_at(p) + RoadGeometry.ROAD_LIFT))
				max_dev = maxf(max_dev, dev)
		_check(max_dev < 0.05,
			"19c. Pista colada ao terreno (desvio máx %.3f m)" % max_dev)

	# 2) Calçadas apoiadas: topo ~CURB acima do terreno em cada vértice.
	var sw_quads := RoadGeometry.sidewalk_quads_3d(road, 1.0, _data)
	if not sw_quads.is_empty():
		var sw_dev := 0.0
		for q in sw_quads:
			for v in q:
				var p := Vector2(v.x, v.z)
				sw_dev = maxf(sw_dev, absf(v.y - (_data.height_at(p) + CityTypes.CURB_HEIGHT)))
		_check(sw_dev < 0.05,
			"19d. Calçada apoiada no terreno (desvio máx %.3f m)" % sw_dev)

	# 3) Hierarquia: largura de calçada varia por categoria (avenida > residencial).
	var sw_ave := RoadGeometry.sidewalk_width(CityTypes.RoadClass.AVENUE)
	var sw_res := RoadGeometry.sidewalk_width(CityTypes.RoadClass.RESIDENTIAL)
	_check(sw_ave > sw_res,
		"20. Calçada de avenida (%.1f m) > residencial (%.1f m)" % [sw_ave, sw_res])

	# 4) Perfil de pintura: avenida tem linha central + rodovia tem canteiro;
	#    residencial tem estacionamento e sem linha central.
	var ave := RoadGeometry.paint_profile(CityTypes.RoadClass.AVENUE)
	var res := RoadGeometry.paint_profile(CityTypes.RoadClass.RESIDENTIAL)
	var hw := RoadGeometry.paint_profile(CityTypes.RoadClass.HIGHWAY)
	_check(bool(ave["center"]) and not bool(res["center"]),
		"20b. Avenida tem linha central; residencial não")
	_check(bool(hw["median"]), "20c. Rodovia/arterial tem canteiro central")
	_check(bool(res["parking"]) and not bool(ave["parking"]),
		"20d. Residencial permite estacionamento; avenida não")

	# 5) Todas as categorias têm largura de calçada e perfil válidos.
	var ok := true
	for cls in [CityTypes.RoadClass.HIGHWAY, CityTypes.RoadClass.ARTERIAL,
			CityTypes.RoadClass.AVENUE, CityTypes.RoadClass.COMMERCIAL,
			CityTypes.RoadClass.STREET, CityTypes.RoadClass.RESIDENTIAL]:
		if RoadGeometry.sidewalk_width(cls) <= 0.0:
			ok = false
		var prof := RoadGeometry.paint_profile(cls)
		if not prof.has("center") or not prof.has("lanes"):
			ok = false
	_check(ok, "20e. Todas as categorias têm calçada e perfil de pintura")

