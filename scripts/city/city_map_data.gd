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
##        dir: Vector2, name: String, lanes: int, elevated: bool, bridge: bool,
##        ya: float, yb: float, tunnel: bool, viaduct: bool}
## `ya`/`yb` são as altitudes (m) do terreno nas pontas — a rua acompanha o
## relevo em rampa. `tunnel`/`viaduct` marcam trechos fora do nível do chão.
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
## Ilha (contorno irregular): {polygon: PackedVector2Array, grid: PackedByteArray,
##   grid_origin, grid_cell, grid_w, grid_h, area_m2, east_x}.
## Fonte ÚNICA de verdade da forma da cidade. Vazio = cidade retangular legada.
var island: Dictionary = {}

## Relevo: campo de altura contínuo (TerrainHeightfield). Fonte única da
## altitude do terreno consultada por vias, prédios, chão, mapa e GPS.
var terrain: TerrainHeightfield = null
## Ferrovias: {id, points: PackedVector2Array, width: float, elevated: bool,
##   y: float, level_crossings: Array[Dictionary]}
var railways: Array[Dictionary] = []


func bounds() -> Rect2:
	return Rect2(Vector2(-extent_x * 0.5, -extent_z * 0.5), Vector2(extent_x, extent_z))


## Altitude do terreno (m) num ponto XZ do mundo. 0 se não houver relevo.
func height_at(point: Vector2) -> float:
	return terrain.height_at(point) if terrain != null else 0.0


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
	# Fora da ilha = mar (a cidade é insular). A praia fica DENTRO da ilha.
	if not island.is_empty() and not IslandBuilder.contains(island, point):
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
	var beach: Rect2 = coast.get("beach_rect", Rect2())
	if not beach.has_point(point):
		return false
	# Com a ilha, a praia é a interseção entre a faixa litorânea e a terra.
	if not island.is_empty() and not IslandBuilder.contains(island, point):
		return false
	return true


## True se o ponto é terra firme (dentro da ilha, fora do rio e do mar).
func is_land(point: Vector2) -> bool:
	return not is_water(point)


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
	# Fora da ilha (mar aberto): fundo — obriga nadar.
	if not island.is_empty() and not IslandBuilder.contains(island, point):
		# Faixa rasa de transição logo após a costa, para molhar os pés.
		if _near_island_edge(point, 6.0):
			return 0.25
		return 3.4
	if coast.is_empty():
		return 0.0
	var wade: Rect2 = coast.get("wade_rect", Rect2())
	if wade.size != Vector2.ZERO and wade.has_point(point):
		return float(coast.get("wade_depth", 0.25))
	var sea: Rect2 = coast.get("sea_rect", Rect2())
	if sea.has_point(point):
		return float(coast.get("deep_depth", 3.4))
	return 0.0


## True se `point` está a menos de `radius` metros da terra da ilha.
func _near_island_edge(point: Vector2, radius: float) -> bool:
	var probes := 8
	for k in probes:
		var ang := TAU * float(k) / float(probes)
		var p := point + Vector2(cos(ang), sin(ang)) * radius
		if IslandBuilder.contains(island, p):
			return true
	return false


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

## ---------------------------------------------------------------------------
## Índices espaciais (desempenho em 25 km²)
## ---------------------------------------------------------------------------
##
## Com 5.000 x 5.000 m existem milhares de prédios e centenas de quadras.
## Varrer essas listas inteiras a cada chunk (400 chunks) ou a cada atualização
## do minimapa custaria caro. Os índices abaixo são construídos UMA vez, após a
## geração, e mapeiam célula do chunk -> índices de prédios/POIs/quadras.

var _building_index: Dictionary = {}
var _poi_index: Dictionary = {}
var _block_index: Dictionary = {}
var _index_ready: bool = false


## Constrói os índices espaciais. Idempotente; chamado ao fim da geração.
func build_spatial_index() -> void:
	_building_index.clear()
	_poi_index.clear()
	_block_index.clear()
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var key := _cell_key((b["rect"] as Rect2).get_center())
		if not _building_index.has(key):
			_building_index[key] = []
		(_building_index[key] as Array).append(i)
	for i in pois.size():
		var poi: Dictionary = pois[i]
		var p: Vector3 = poi["pos"]
		var key := _cell_key(Vector2(p.x, p.z))
		if not _poi_index.has(key):
			_poi_index[key] = []
		(_poi_index[key] as Array).append(i)
	for i in blocks.size():
		var key := _cell_key((blocks[i]["rect"] as Rect2).get_center())
		if not _block_index.has(key):
			_block_index[key] = []
		(_block_index[key] as Array).append(i)
	_index_ready = true


func _cell_key(point: Vector2) -> Vector2i:
	return chunk_index_at(point)


## Índices dos prédios cujo CENTRO cai no chunk informado.
func buildings_in_chunk(index: Vector2i) -> Array:
	if not _index_ready:
		build_spatial_index()
	return _building_index.get(index, [])


## Índices das quadras cujo centro cai no chunk informado.
func blocks_in_chunk(index: Vector2i) -> Array:
	if not _index_ready:
		build_spatial_index()
	return _block_index.get(index, [])


## POIs dentro de um raio (m) de uma posição, opcionalmente por categoria.
## Usa o índice por célula para evitar varrer a cidade inteira.
func pois_near(position: Vector3, radius: float, category: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r2 := radius * radius
	var min_cell := chunk_index_at(Vector2(position.x - radius, position.z - radius))
	var max_cell := chunk_index_at(Vector2(position.x + radius, position.z + radius))
	for cz in range(min_cell.y, max_cell.y + 1):
		for cx in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(cx, cz)
			if not _poi_index.has(cell):
				continue
			for idx in _poi_index[cell]:
				var poi: Dictionary = pois[int(idx)]
				if category != "" and String(poi.get("category", "")) != category:
					continue
				var p: Vector3 = poi["pos"]
				var dx := p.x - position.x
				var dz := p.z - position.z
				if dx * dx + dz * dz <= r2:
					out.append(poi)
	return out
