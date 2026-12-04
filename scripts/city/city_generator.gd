extends RefCounted
class_name CityGenerator
## Orquestrador do gerador urbano.
##
## Executa as etapas em ordem determinística e devolve um CityMapData pronto.
## A mesma CityConfig produz exatamente a mesma cidade — requisito para o
## streaming, o minimapa e o GPS concordarem entre si.

## Gera a cidade completa (dados apenas, sem nós visuais).
static func generate(cfg: CityConfig) -> CityMapData:
	var data := CityMapData.new()
	data.city_name = cfg.city_name
	data.city_seed = cfg.seed_value
	data.extent_x = cfg.extent_x
	data.extent_z = cfg.extent_z
	data.chunk_size = cfg.chunk_size

	# Água primeiro: as vias e as quadras precisam saber onde não construir.
	WaterBuilder.new().build(cfg, data)
	# Ilha: define o contorno irregular de terra ANTES das vias/quadras, para
	# que ruas, lotes e POIs respeitem o litoral.
	IslandBuilder.build(cfg, data)
	# O rio só existe sobre terra: recorta-o ao contorno da ilha.
	IslandBuilder.clip_river_to_island(data)
	# Relevo: campo de altura contínuo. As vias precisam dele para subir e
	# descer com o terreno — por isso é gerado ANTES da malha viária.
	data.terrain = TerrainHeightfield.build(cfg, data)
	RoadNetworkBuilder.new().build(cfg, data)
	DistrictPlanner.new().plan(cfg, data)
	BuildingGenerator.new().build(cfg, data)
	PoiPlacer.new().place(cfg, data)
	# Com a cidade pronta, garante que o spawn fique no tecido urbano denso
	# (a malha viária sozinha não sabe quantos prédios há ao redor).
	_relocate_spawn_to_urban_core(data)

	return data


## Move o spawn para o cruzamento sinalizado com mais prédios ao redor, em
## terra firme. Preserva o spawn original se nenhum candidato for melhor.
static func _relocate_spawn_to_urban_core(data: CityMapData) -> void:
	if data.intersections.is_empty() or data.buildings.is_empty():
		return
	# Índice espacial rápido por célula de ~100 m.
	var cell := 100.0
	var bins := {}
	for b in data.buildings:
		var c := (b["rect"] as Rect2).get_center()
		var key := Vector2i(int(floor(c.x / cell)), int(floor(c.y / cell)))
		bins[key] = int(bins.get(key, 0)) + 1

	var best_spot := data.spawn_point
	var best_score := -INF
	var center := data.bounds().get_center()
	for node in data.intersections:
		var pos: Vector2 = node["pos"]
		if data.is_water(pos):
			continue
		var count := 0
		var cx := int(floor(pos.x / cell))
		var cy := int(floor(pos.y / cell))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				count += int(bins.get(Vector2i(cx + dx, cy + dy), 0))
		# Prefere densidade; empate pela proximidade do centro.
		var score := float(count) * 10.0 - pos.distance_to(center) * 0.01
		if score > best_score:
			best_score = score
			best_spot = Vector3(pos.x, data.height_at(pos) + 0.3, pos.y)
	# Só aceita a mudança se o novo ponto é realmente urbano.
	if best_score > -INF and not data.is_water(Vector2(best_spot.x, best_spot.z)):
		data.spawn_point = best_spot


## Gera a cidade e devolve também o grafo viário já montado.
static func generate_with_graph(cfg: CityConfig) -> Dictionary:
	var data := generate(cfg)
	var graph := RoadGraph.new()
	graph.build(data)
	return {"data": data, "graph": graph}