extends Resource
class_name CityMapData
## Estrutura de dados completa da cidade.
##
## Fonte única de verdade consumida por: CityChunk/RegionManager (geometria e
## streaming), RoadGraph (rotas do GPS), MinimapProxyBuilder (minimapa) e
## PoiRegistry (pontos de interesse).
##
## Tudo é serializável (primitivos, Vector2/Vector3 e Rect2), então a mesma
## estrutura pode virar arquivo de save no futuro.

var city_name: String = "Cidade Modelo"
var city_seed: int = 0
var extent_x: float = 10000.0
var extent_z: float = 8000.0
var chunk_size: float = 250.0
var spawn_point: Vector3 = Vector3(0.0, 0.2, 0.0)

## Vias: {id, a: Vector2, b: Vector2, class: int, width: float, one_way: bool,
##        dir: Vector2, name: String, lanes: int, elevated: bool, bridge: bool}
var roads: Array[Dictionary] = []
## Cruzamentos: {id, pos: Vector2, roads: Array[int], district: int,
##               signal: bool, roundabout: bool}
var intersections: Array[Dictionary] = []
## Quadras: {id, rect: Rect2, raw_rect: Rect2, district: int, park: bool,
##           parking: bool, park_kind: String, roads: Array[int]}
var blocks: Array[Dictionary] = []
## Construções: {id, rect: Rect2, height, floors, district, color, roof,
##               glass, block_id, poi_id, front, kind}
var buildings: Array[Dictionary] = []
## Pontos de interesse: {id, category, name, pos: Vector3, district,
##                       block_id, building_id}
var pois: Array[Dictionary] = []
## Regiões: {id, kind, rect: Rect2, name: String}
var regions: Array[Dictionary] = []

## Água ---------------------------------------------------------------
## Litoral: {side: String, beach_rect: Rect2, sea_rect: Rect2,
##           shoreline: float, wall_rect: Rect2, beach_area_m2, sea_area_m2}
var coast: Dictionary = {}
## Rio: {enabled, centerline: Array[Vector2], width, water_rects: Array[Rect2],
##       bridges: Array[Dictionary]}
var river: Dictionary = {}
## Rotatória.
var roundabout_center: Vector2 = Vector2.ZERO
var roundabout_radius: float = 0.0
## Trevos: {center, ramp_road, ramp_a, ramp_b}
var trevos: Array[Dictionary] = []
## Viadutos: {start, end, width, height, ramp_length}
var viaducts: Array[Dictionary] = []
## Zona sob o viaduto livre de construções.
var viaduct_park_zone: Rect2 = Rect2()


func bounds() -> Rect2:
	return Rect2(Vector2(-extent_x * 0.5, -extent_z * 0.5), Vector2(extent_x, extent_z))


func chunks_x() -> int:
	return maxi(1, int(ceil(extent_x / maxf(1.0, chunk_size))))


func chunks_z() -> int:
	return maxi(1, int(ceil(extent_z / maxf(1.0, chunk_size))))


func chunk_count() -> int:
	return chunks_x() * chunks_z()


## Índice do chunk que contém um ponto do plano XZ.
func chunk_index_at(point: Vector2) -> Vector2i:
	var origin := bounds().position
	var cx := int(floor((point.x - origin.x) / chunk_size))
	var cz := int(floor((point.y - origin.y) / chunk_size))
	return Vector2i(clampi(cx, 0, chunks_x() - 1), clampi(cz, 0, chunks_z() - 1))


func chunk_rect(index: Vector2i) -> Rect2:
	var origin := bounds().position
	return Rect2(
		Vector2(origin.x + index.x * chunk_size, origin.y + index.y * chunk_size),
		Vector2(chunk_size, chunk_size)
	)


## True se o ponto está dentro da água (mar ou rio).
func is_water(point: Vector2) -> bool:
	if not coast.is_empty():
		var sea_rect: Rect2 = coast.get("sea_rect", Rect2())
		if sea_rect.has_point(point):
			return true
	if not river.is_empty() and bool(river.get("enabled", false)):
		for rect in river.get("water_rects", []):
			if (rect as Rect2).has_point(point):
				return true
	return false


## True se o ponto está na areia da praia.
func is_beach(point: Vector2) -> bool:
	if coast.is_empty():
		return false
	return (coast.get("beach_rect", Rect2()) as Rect2).has_point(point)


## Profundidade da água (m) em um ponto do plano. 0 = terra firme.
##
## Fonte única para: natação (jogador), exclusão de construções e testes.
## - rio: raso (atravessável a pé);
## - faixa rasa da praia: raso (molha os pés);
## - mar aberto: fundo (obriga a nadar).
func water_depth_at(point: Vector2) -> float:
	if not river.is_empty() and bool(river.get("enabled", false)):
		for rect in river.get("water_rects", []):
			if (rect as Rect2).has_point(point):
				return float(river.get("depth", 0.30))
	if coast.is_empty():
		return 0.0
	var wade: Rect2 = coast.get("wade_rect", Rect2())
	if wade.size != Vector2.ZERO and wade.has_point(point):
		return float(coast.get("wade_depth", 0.25))
	var sea: Rect2 = coast.get("sea_rect", Rect2())
	if sea.has_point(point):
		return float(coast.get("deep_depth", 3.4))
	return 0.0


func poi_count(category: String) -> int:
	var total := 0
	for poi in pois:
		if String(poi.get("category", "")) == category:
			total += 1
	return total


func district_histogram() -> Dictionary:
	var hist := {}
	for block in blocks:
		var d := int(block.get("district", 0))
		hist[d] = int(hist.get(d, 0)) + 1
	return hist


func summary() -> String:
	return "%s · %d vias · %d cruzamentos · %d quadras · %d prédios · %d POIs · %s" % [
		city_name, roads.size(), intersections.size(), blocks.size(),
		buildings.size(), pois.size(), water_summary()
	]


func water_summary() -> String:
	var parts: Array[String] = []
	if not coast.is_empty():
		parts.append("praia %.0f m² + mar %.0f m²" % [
			float(coast.get("beach_area_m2", 0.0)),
			float(coast.get("sea_area_m2", 0.0))])
	if not river.is_empty() and bool(river.get("enabled", false)):
		parts.append("rio %.0f m de largura" % float(river.get("width", 0.0)))
	return ", ".join(parts)