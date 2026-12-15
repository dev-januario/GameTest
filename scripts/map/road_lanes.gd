extends RefCounted
class_name RoadLanes
## Camada B do GPS: as FAIXAS de cada via e a superfície onde uma rota pode ir.
##
## Cada via tem uma lista de faixas ordenada por `offset`, a distância
## lateral do eixo medida para a DIREITA de a→b (normal n = (-d.y, d.x)):
##   {kind: "travel"|"parking"|"bike"|"median", offset, width, dir}
## `dir` = +1 trafega de a→b, -1 de b→a, 0 sem tráfego. O trânsito é pela direita
## (Brasil): numa via de mão dupla, as faixas de a→b ficam em offset > 0.
##
## Não depende de interface: só de dados (CityMapData) e das medidas do cenário.

const KIND_TRAVEL := "travel"
const KIND_PARKING := "parking"
const KIND_BIKE := "bike"
const KIND_MEDIAN := "median"
const DEFAULT_LANE_W := 3.0

var _roads: Dictionary = {}          # id -> via
var _layouts: Dictionary = {}        # id -> Array[Dictionary]
var _junctions: Array[Dictionary] = []   # {pos, roads: Array[int]}


func setup(data: CityMapData) -> void:
	_roads.clear()
	_layouts.clear()
	_junctions.clear()
	if data == null:
		return
	for road in data.roads:
		_roads[int(road["id"])] = road
	for node in data.intersections:
		var ids: Array = node["roads"]
		if ids.size() >= 2:
			_junctions.append({"pos": node["pos"], "roads": ids})


# ----------------------------------------------------------------- Faixas -----

## Faixas da via (ordenadas por offset). Usa `lane_layout` da via, se houver.
func layout(road: Dictionary) -> Array:
	var id := int(road.get("id", -1))
	if id >= 0 and _layouts.has(id):
		return _layouts[id]
	var lanes := build_layout(road)
	if id >= 0:
		_layouts[id] = lanes
	return lanes


## Faixas de tráfego no sentido `dir_sign` (+1 de a→b, -1 de b→a), por offset.
func travel_lanes(road: Dictionary, dir_sign: int) -> Array:
	var out: Array = []
	for lane in layout(road):
		if lane["kind"] == KIND_TRAVEL and int(lane["dir"]) == dir_sign:
			out.append(lane)
	return out


## Todas as faixas de tráfego da via (os dois sentidos).
func all_travel_lanes(road: Dictionary) -> Array:
	var out: Array = []
	for lane in layout(road):
		if lane["kind"] == KIND_TRAVEL:
			out.append(lane)
	return out


static func lane(kind: String, offset: float, width: float, dir: int) -> Dictionary:
	return {"kind": kind, "offset": offset, "width": width, "dir": dir}


## Normal direita do sentido a→b da via.
static func right_normal(road: Dictionary) -> Vector2:
	var d := ((road["b"] as Vector2) - (road["a"] as Vector2)).normalized()
	return Vector2(-d.y, d.x)


## Avenida do cenário (medidas de `ScenarioPlan`): canteiro de 6 m, ciclovia de
## 1,6 m e 3 faixas de 3 m por sentido, de cada lado.
static func scenario_avenue_layout() -> Array:
	var lanes: Array = []
	lanes.append(lane(KIND_MEDIAN, 0.0, ScenarioPlan.AVE_MEDIAN_W, 0))
	for side in [1, -1]:
		lanes.append(lane(KIND_BIKE, side * (ScenarioPlan.AVE_BIKE_INNER + ScenarioPlan.AVE_BIKE_W * 0.5),
			ScenarioPlan.AVE_BIKE_W, 0))
		for i in ScenarioPlan.AVE_LANES_PER_SIDE:
			lanes.append(lane(KIND_TRAVEL,
				side * (ScenarioPlan.AVE_CARRIAGE_INNER + ScenarioPlan.AVE_LANE_W * (i + 0.5)),
				ScenarioPlan.AVE_LANE_W, side))
	return _sorted(lanes)


## Rua residencial do cenário: estacionamento / faixa / faixa / estacionamento.
static func scenario_street_layout() -> Array:
	var lanes: Array = []
	for side in [1, -1]:
		lanes.append(lane(KIND_TRAVEL, side * ScenarioPlan.STREET_LANE_W * 0.5,
			ScenarioPlan.STREET_LANE_W, side))
		lanes.append(lane(KIND_PARKING, side * (ScenarioPlan.STREET_LANE_W + ScenarioPlan.STREET_PARKING_W * 0.5),
			ScenarioPlan.STREET_PARKING_W, 0))
	return _sorted(lanes)


## Faixas de uma via: `lane_layout` explícito, ou derivadas da largura, do
## número de faixas, do canteiro e da mão única (vias sem layout próprio).
static func build_layout(road: Dictionary) -> Array:
	if road.has("lane_layout"):
		return road["lane_layout"]
	var width := MapStyle.map_road_width(road)
	var med := float(road.get("median", 0.0))
	var total := maxi(1, int(road.get("lanes", 2)))
	var lanes: Array = []
	if bool(road.get("one_way", false)):
		var n := total
		var lw := clampf(width / float(n), 2.0, 3.5)
		var fwd: bool = (road.get("dir", Vector2.RIGHT) as Vector2).dot(
			(road["b"] as Vector2) - (road["a"] as Vector2)) >= 0.0
		var start := -lw * n * 0.5
		for i in n:
			lanes.append(lane(KIND_TRAVEL, start + lw * (i + 0.5), lw, 1 if fwd else -1))
	else:
		var per_dir := maxi(1, total / 2)
		var avail := maxf(1.0, width * 0.5 - med * 0.5)
		var lw2 := minf(DEFAULT_LANE_W, avail / float(per_dir))
		if med > 0.0:
			lanes.append(lane(KIND_MEDIAN, 0.0, med, 0))
		for side in [1, -1]:
			for i in per_dir:
				lanes.append(lane(KIND_TRAVEL, side * (med * 0.5 + lw2 * (i + 0.5)), lw2, side))
	return _sorted(lanes)


static func _sorted(lanes: Array) -> Array:
	lanes.sort_custom(func(x, y): return float(x["offset"]) < float(y["offset"]))
	return lanes


# -------------------------------------------------------- Superfície pista -----

## O ponto está na superfície por onde uma rota pode passar: faixas de tráfego
## de qualquer via, mais as áreas de cruzamento (inclusive a abertura do
## canteiro onde uma rua cruza a avenida). `only_roads` limita a busca às vias
## indicadas e aos cruzamentos delas (mais barato em mapas grandes).
func is_drivable(p: Vector2, only_roads: Array = []) -> bool:
	var ids: Array = only_roads if not only_roads.is_empty() else _roads.keys()
	for id in ids:
		var road: Dictionary = _roads.get(int(id), {})
		if road.is_empty():
			continue
		if _in_travel_strip(p, road):
			return true
	for j in _junctions:
		var rids: Array = j["roads"]
		if not only_roads.is_empty():
			var relevant := false
			for rid in rids:
				if only_roads.has(int(rid)):
					relevant = true
					break
			if not relevant:
				continue
		for r1 in rids:
			var road1: Dictionary = _roads.get(int(r1), {})
			if road1.is_empty():
				continue
			for r2 in rids:
				if int(r2) == int(r1):
					continue
				var road2: Dictionary = _roads.get(int(r2), {})
				if not road2.is_empty() and _in_junction_box(p, j["pos"], road1, road2):
					return true
	return false


## Faixa de tráfego (índice em `layout`) sob o ponto, ou -1.
func lane_index_at(p: Vector2, road: Dictionary) -> int:
	var a: Vector2 = road["a"]
	var d := ((road["b"] as Vector2) - a).normalized()
	var rel := p - a
	var lat := rel.dot(Vector2(-d.y, d.x))
	var lanes := layout(road)
	for i in lanes.size():
		var l: Dictionary = lanes[i]
		if l["kind"] == KIND_TRAVEL and absf(lat - float(l["offset"])) <= float(l["width"]) * 0.5:
			return i
	return -1


func _in_travel_strip(p: Vector2, road: Dictionary) -> bool:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var len := a.distance_to(b)
	if len < 0.001:
		return false
	var d := (b - a) / len
	var rel := p - a
	var t := rel.dot(d)
	if t < -0.001 or t > len + 0.001:
		return false
	var lat := rel.dot(Vector2(-d.y, d.x))
	for l in layout(road):
		if l["kind"] == KIND_TRAVEL and absf(lat - float(l["offset"])) <= float(l["width"]) * 0.5 + 0.001:
			return true
	return false


## Caixa do cruzamento: a faixa de `road1` (extensão lateral das faixas de
## tráfego, incluindo canteiro/ciclovia entre elas) cortada pela largura TOTAL
## de `road2`. Cobre a abertura do canteiro onde `road2` cruza.
func _in_junction_box(p: Vector2, center: Vector2, road1: Dictionary, road2: Dictionary) -> bool:
	var a: Vector2 = road1["a"]
	var d := ((road1["b"] as Vector2) - a).normalized()
	var rel := p - center
	var along := absf(rel.dot(d))
	if along > _half_extent(road2):
		return false
	var lat := (p - a).dot(Vector2(-d.y, d.x))
	var lo := INF
	var hi := -INF
	for l in layout(road1):
		if l["kind"] == KIND_TRAVEL:
			lo = minf(lo, float(l["offset"]) - float(l["width"]) * 0.5)
			hi = maxf(hi, float(l["offset"]) + float(l["width"]) * 0.5)
	return lat >= lo - 0.001 and lat <= hi + 0.001


## Meia-largura total (eixo até a borda externa) da via.
func half_extent(road: Dictionary) -> float:
	return _half_extent(road)


## Via a que um ponto "pertence": a que tem uma faixa de tráfego sob ele; senão a
## de menor distância até a SUPERFÍCIE (não até o eixo, que engana nos cruzamentos);
## empate → a mais próxima do eixo. -1 se não houver vias.
func owner_road(p: Vector2) -> int:
	var best := -1
	var best_key := Vector3(2.0, INF, INF)
	for id in _roads:
		var road: Dictionary = _roads[id]
		var q := Geometry2D.get_closest_point_to_segment(p, road["a"], road["b"])
		var d_axis := q.distance_to(p)
		var surface := maxf(0.0, d_axis - _half_extent(road))
		var in_lane := 0.0 if lane_index_at(p, road) >= 0 and _along_inside(p, road) else 1.0
		var key := Vector3(in_lane, surface, d_axis)
		if key.x < best_key.x or (key.x == best_key.x and (key.y < best_key.y - 0.001
				or (absf(key.y - best_key.y) <= 0.001 and key.z < best_key.z))):
			best_key = key
			best = int(id)
	return best


func _along_inside(p: Vector2, road: Dictionary) -> bool:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var len := a.distance_to(b)
	if len < 0.001:
		return false
	var t := (p - a).dot((b - a) / len)
	return t >= 0.0 and t <= len


func _half_extent(road: Dictionary) -> float:
	var h := 0.0
	for l in layout(road):
		h = maxf(h, absf(float(l["offset"])) + float(l["width"]) * 0.5)
	return h
