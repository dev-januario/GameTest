extends RefCounted
class_name MapMarkings
## Geometria de desenho COMPARTILHADA pelo minimapa e pelo mapa completo
## (change `restyle-map-gta-dark`), calculada UMA vez a partir dos dados:
##
## - traços de faixa: entre faixas de tráfego vizinhas do MESMO sentido, traço
##   de 3 m com vão de 5 m; linha central contínua onde faixas de sentidos
##   opostos se encostam (sem canteiro). Tudo cortado nas caixas de cruzamento,
##   então nada é desenhado dentro do cruzamento nem sobre o canteiro;
## - pegadas dos prédios: retângulos planos com uma grade de baldes de 50 m para
##   achar só os que estão na tela.
##
## Só dados (CityMapData + RoadLanes): não depende de interface.

const DASH_M := 3.0
const GAP_M := 5.0
const BUCKET_M := 50.0
## Tolerância para considerar duas faixas encostadas (m).
const TOUCH_EPS := 0.05

## Traços de faixa: Array[PackedVector2Array] de 2 pontos (plano XZ do mapa).
var dashes: Array = []
## Linhas centrais contínuas: Array[PackedVector2Array] de 2 pontos.
var centre_lines: Array = []
## Pegadas dos prédios (Rect2 no plano XZ).
var buildings: Array[Rect2] = []

var _lanes: RoadLanes
var _buckets: Dictionary = {}        # Vector2i -> Array[int] (índices em `buildings`)


func setup(data: CityMapData, lanes: RoadLanes = null) -> void:
	dashes.clear()
	centre_lines.clear()
	buildings.clear()
	_buckets.clear()
	if data == null:
		return
	_lanes = lanes
	if _lanes == null:
		_lanes = RoadLanes.new()
		_lanes.setup(data)
	_build_lane_markings(data)
	_build_buildings(data)


# ----------------------------------------------------------- Faixas -----------

func _build_lane_markings(data: CityMapData) -> void:
	var by_id: Dictionary = {}
	for road in data.roads:
		by_id[int(road["id"])] = road
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var len := a.distance_to(b)
		if len < 0.5:
			continue
		var d := (b - a) / len
		var n := Vector2(-d.y, d.x)
		var keep := _free_intervals(data, road, by_id, a, d, len)
		if keep.is_empty():
			continue
		var travel: Array = _lanes.all_travel_lanes(road)
		travel.sort_custom(func(l1, l2): return float(l1["offset"]) < float(l2["offset"]))
		for i in range(travel.size() - 1):
			var l1: Dictionary = travel[i]
			var l2: Dictionary = travel[i + 1]
			var edge1 := float(l1["offset"]) + float(l1["width"]) * 0.5
			var edge2 := float(l2["offset"]) - float(l2["width"]) * 0.5
			if absf(edge2 - edge1) > TOUCH_EPS:
				continue            # há canteiro/ciclovia entre elas: sem marcação
			var lat := (edge1 + edge2) * 0.5
			var same_dir := int(l1["dir"]) == int(l2["dir"])
			for iv in keep:
				var t0: float = iv.x
				var t1: float = iv.y
				if same_dir:
					var t := t0
					while t < t1:
						var e := minf(t + DASH_M, t1)
						if e - t > 0.3:
							dashes.append(PackedVector2Array([a + d * t + n * lat, a + d * e + n * lat]))
						t += DASH_M + GAP_M
				else:
					centre_lines.append(PackedVector2Array([a + d * t0 + n * lat, a + d * t1 + n * lat]))


## Trechos [t0, t1] (ao longo da via) FORA das caixas de cruzamento: em cada
## cruzamento com outra via, corta a meia-largura total dela para cada lado.
func _free_intervals(data: CityMapData, road: Dictionary, by_id: Dictionary, a: Vector2,
		d: Vector2, len: float) -> Array:
	var cuts: Array = []
	var rid := int(road["id"])
	for node in data.intersections:
		var ids: Array = node["roads"]
		if not ids.has(rid):
			continue
		var tc := ((node["pos"] as Vector2) - a).dot(d)
		var half := 0.0
		for other_id in ids:
			if int(other_id) == rid or not by_id.has(int(other_id)):
				continue
			half = maxf(half, _lanes.half_extent(by_id[int(other_id)]))
		if half > 0.0:
			cuts.append(Vector2(tc - half, tc + half))
	cuts.sort_custom(func(c1, c2): return c1.x < c2.x)
	var out: Array = []
	var cursor := 0.0
	for c in cuts:
		if c.x > cursor:
			out.append(Vector2(cursor, minf(c.x, len)))
		cursor = maxf(cursor, c.y)
		if cursor >= len:
			break
	if cursor < len:
		out.append(Vector2(cursor, len))
	var clean: Array = []
	for iv in out:
		if iv.y - iv.x > 0.5:
			clean.append(iv)
	return clean


# ---------------------------------------------------------- Prédios -----------

func _build_buildings(data: CityMapData) -> void:
	for bld in data.buildings:
		var r: Rect2 = bld.get("rect", Rect2())
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		var idx := buildings.size()
		buildings.append(r)
		var lo := Vector2i(floori(r.position.x / BUCKET_M), floori(r.position.y / BUCKET_M))
		var hi := Vector2i(floori(r.end.x / BUCKET_M), floori(r.end.y / BUCKET_M))
		for bx in range(lo.x, hi.x + 1):
			for by in range(lo.y, hi.y + 1):
				var key := Vector2i(bx, by)
				if not _buckets.has(key):
					_buckets[key] = []
				(_buckets[key] as Array).append(idx)


## Prédios que tocam `view` (retângulo no plano XZ), sem repetição.
func buildings_in(view: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var seen: Dictionary = {}
	var lo := Vector2i(floori(view.position.x / BUCKET_M), floori(view.position.y / BUCKET_M))
	var hi := Vector2i(floori(view.end.x / BUCKET_M), floori(view.end.y / BUCKET_M))
	for bx in range(lo.x, hi.x + 1):
		for by in range(lo.y, hi.y + 1):
			for idx in _buckets.get(Vector2i(bx, by), []):
				if seen.has(idx):
					continue
				seen[idx] = true
				if buildings[idx].intersects(view):
					out.append(buildings[idx])
	return out
