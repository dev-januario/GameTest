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
	RoadNetworkBuilder.new().build(cfg, data)
	DistrictPlanner.new().plan(cfg, data)
	BuildingGenerator.new().build(cfg, data)
	PoiPlacer.new().place(cfg, data)

	return data


## Gera a cidade e devolve também o grafo viário já montado.
static func generate_with_graph(cfg: CityConfig) -> Dictionary:
	var data := generate(cfg)
	var graph := RoadGraph.new()
	graph.build(data)
	return {"data": data, "graph": graph}