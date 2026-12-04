extends RefCounted
class_name RoadNetworkBuilder
## Gera a malha viária da cidade sobre a ilha, seguindo o relevo.
##
## PROMPT 04: a malha deixou de ser uma grade uniforme e reta. Agora é um
## LATTICE IRREGULAR:
##  - espaçamento variável entre linhas (quarteirões curtos/longos/estreitos);
##  - cada nó é deslocado por ruído de baixa frequência => vias com curvas
##    suaves e ângulos variados;
##  - toda via é um SEGMENTO entre dois nós, com altitude `ya`/`yb` lida do
##    relevo (TerrainHeightfield) — a rua sobe e desce com o terreno;
##  - avenidas diagonais cruzam a malha em ângulos não-ortogonais;
##  - ferrovia atravessa a cidade com passagens de nível;
##  - o anel viário segue a borda de terra.
##
## As quadras são o retângulo inscrito no quadrilátero de nós (garante que
## nenhum lote invada a pista, mesmo com as vias tortas). A malha continua
## 100% conectada — há uma rede de segurança que reverte mão única quando ela
## isola um trecho.

const AVENUE_EVERY: int = 4
const ARTERIAL_EVERY: int = 3
const WARP_FRACTION: float = 0.34

const AVENUE_NAMES: Array[String] = [
	"Avenida Central", "Avenida das Palmeiras", "Avenida Brasil",
	"Avenida Independência", "Avenida do Contorno", "Avenida Sete de Setembro",
	"Avenida Rio Verde", "Avenida das Acácias", "Avenida Norte-Sul",
	"Avenida Leste-Oeste", "Avenida Beira-Mar", "Avenida dos Ipês",
]

const STREET_NAMES: Array[String] = [
	"Rua das Flores", "Rua São João", "Rua Tiradentes", "Rua XV de Novembro",
	"Rua Bahia", "Rua Goiás", "Rua Paraná", "Rua Ceará", "Rua Amazonas",
	"Rua dos Ipês", "Rua Alvorada", "Rua Primavera", "Rua das Gaivotas",
	"Rua Bela Vista", "Rua Saudade", "Rua Aurora", "Rua Boa Esperança",
	"Rua Jardim", "Rua das Orquídeas", "Rua do Comércio", "Rua do Sol",
	"Rua da Praia", "Rua do Porto", "Rua das Conchas", "Rua Maré Alta",
]

var _cfg: CityConfig
var _rng: RandomNumberGenerator
var _data: CityMapData
var _land: Rect2

var _xs: Array[float] = []
var _zs: Array[float] = []
var _nodes: Array[Vector2] = []
var _nx: int = 0
var _nz: int = 0
var _class_i: Dictionary = {}
var _class_j: Dictionary = {}
var _h_road: Dictionary = {}
var _v_road: Dictionary = {}
var _next_road_id: int = 0
var _next_block_id: int = 0


func build(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_data = data
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value + 77

	_land = WaterBuilder.new().land_rect(data)
	_build_lattice()
	_build_roads()
	_build_bridges()
	_build_diagonals()
	_build_intersections()
	_ensure_reachability()
	_build_blocks()
	_build_railways()
	_build_viaduct_data()
	_build_spawn()


# --------------------------------------------------------- Lattice --------

func _build_lattice() -> void:
	_xs.clear()
	_zs.clear()
	_nodes.clear()
	_class_i.clear()
	_class_j.clear()
	_h_road.clear()
	_v_road.clear()
	_next_road_id = 0
	_next_block_id = 0

	var spacing: float = maxf(60.0, _cfg.street_spacing)
	_xs = _line_positions(_land.position.x, _land.end.x, spacing, 0)
	_zs = _line_positions(_land.position.y, _land.end.y, spacing, 1)
	_nx = _xs.size()
	_nz = _zs.size()
	_nodes.resize(_nx * _nz)

	for j in _nz:
		for i in _nx:
			var base := Vector2(_xs[i], _zs[j])
			var wx := (_noise(base.x * 0.0042 + 3.1, base.y * 0.0042) - 0.5) * 2.0
			var wz := (_noise(base.x * 0.0042, base.y * 0.0042 + 8.7) - 0.5) * 2.0
			var amp := spacing * WARP_FRACTION
			var edge := 1.0
			if i == 0 or i == _nx - 1 or j == 0 or j == _nz - 1:
				edge = 0.22
			_nodes[j * _nx + i] = base + Vector2(wx, wz) * amp * edge

	for i in _nx:
		_class_i[i] = _classify_index(i, _nx)
	for j in _nz:
		_class_j[j] = _classify_index(j, _nz)


func _line_positions(start: float, end: float, spacing: float, axis: int) -> Array[float]:
	var out: Array[float] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = _cfg.seed_value + 900 + axis * 17
	var p := start
	var first := true
	while p < end - 1.0:
		out.append(p)
		var jitter := rng.randf_range(0.72, 1.34)
		if first:
			jitter = 1.0
			first = false
		p += spacing * jitter
	if out.is_empty() or absf(out[out.size() - 1] - end) > 1.0:
		out.append(end)
	return out


func _node(i: int, j: int) -> Vector2:
	return _nodes[clampi(j, 0, _nz - 1) * _nx + clampi(i, 0, _nx - 1)]


func _classify_index(index: int, count: int) -> int:
	if index == 0 or index == count - 1:
		return CityTypes.RoadClass.HIGHWAY
	if index % (AVENUE_EVERY * ARTERIAL_EVERY) == 0:
		return CityTypes.RoadClass.ARTERIAL
	if index % AVENUE_EVERY == 0:
		return CityTypes.RoadClass.AVENUE
	return CityTypes.RoadClass.COMMERCIAL if (index % 3) == 1 \
		else CityTypes.RoadClass.RESIDENTIAL


func _flow_sign(index: int) -> float:
	return 1.0 if (index % 2) == 0 else -1.0


## A mão única é definida por célula (xadrez) para garantir ciclos no grafo.


# ------------------------------------------------------------- Vias ------

func _build_roads() -> void:
	_data.roads.clear()

	# Arestas horizontais: linha j, entre colunas i e i+1.
	for j in _nz:
		for i in _nx - 1:
			var a := _node(i, j)
			var b := _node(i + 1, j)
			if not _edge_on_land(a, b):
				continue
			var cls: int = _class_j[j]
			var one_way := cls == CityTypes.RoadClass.RESIDENTIAL \
				or cls == CityTypes.RoadClass.COMMERCIAL
			# Mão única em XADREZ: cada quadra circula no mesmo sentido, então
			# o grafo dirigido forma ciclos e nenhum trecho fica inalcançável.
			var sign := 1.0 if ((i + j) % 2) == 0 else -1.0
			var id := _add_road(a, b, cls, one_way,
				Vector2(sign, 0.0), _name_for(cls, j, false))
			_h_road[Vector2i(i, j)] = id

	# Arestas verticais: coluna i, entre linhas j e j+1.
	for j in _nz - 1:
		for i in _nx:
			var a := _node(i, j)
			var b := _node(i, j + 1)
			if not _edge_on_land(a, b):
				continue
			var cls: int = _class_i[i]
			var one_way := cls == CityTypes.RoadClass.RESIDENTIAL \
				or cls == CityTypes.RoadClass.COMMERCIAL
			var sign := 1.0 if ((i + j) % 2) == 1 else -1.0
			var id := _add_road(a, b, cls, one_way,
				Vector2(0.0, sign), _name_for(cls, i, true))
			_v_road[Vector2i(i, j)] = id


func _edge_on_land(a: Vector2, b: Vector2) -> bool:
	if a.distance_to(b) < 6.0:
		return false
	var mid := a.lerp(b, 0.5)
	if _data.is_water(mid) or _data.is_beach(mid):
		return false
	if _data.is_water(a.lerp(b, 0.25)) or _data.is_water(a.lerp(b, 0.75)):
		return false
	if WaterBuilder.crosses_river(_data, a, b):
		return false
	return true


func _add_road(a: Vector2, b: Vector2, cls: int, one_way: bool,
		dir: Vector2, road_name: String) -> int:
	var id := _next_road_id
	_next_road_id += 1
	_data.roads.append({
		"id": id,
		"a": a,
		"b": b,
		"class": cls,
		"width": CityTypes.road_width(cls),
		"one_way": one_way,
		"dir": dir.normalized() if dir != Vector2.ZERO else (b - a).normalized(),
		"name": road_name,
		"lanes": int(CityTypes.ROAD_LANES_PER_DIRECTION.get(cls, 1)),
		"elevated": false,
		"bridge": false,
		"tunnel": false,
		"viaduct": false,
		"ya": _data.height_at(a),
		"yb": _data.height_at(b),
	})
	return id


func _name_for(cls: int, index: int, vertical: bool) -> String:
	if cls == CityTypes.RoadClass.HIGHWAY:
		return "Rodovia do Contorno"
	if cls == CityTypes.RoadClass.AVENUE:
		return String(AVENUE_NAMES[index % AVENUE_NAMES.size()])
	if cls == CityTypes.RoadClass.ARTERIAL:
		return "Via Arterial %d" % (index + 1)
	return String(STREET_NAMES[(index * 3 + (1 if vertical else 0)) % STREET_NAMES.size()])


# ------------------------------------------------------------ Pontes -----

func _build_bridges() -> void:
	_data.river["bridges"] = []
	if _data.river.is_empty() or not bool(_data.river.get("enabled", false)):
		return
	const MIN_BRIDGE_GAP := 60.0
	var candidates: Array[Dictionary] = []
	for j in _nz:
		for i in _nx - 1:
			var a := _node(i, j)
			var b := _node(i + 1, j)
			if not WaterBuilder.crosses_river(_data, a, b):
				continue
			candidates.append({"a": a, "b": b, "cls": _class_j[j]})
	candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x["cls"]) < int(y["cls"]))
	var used_z: Array[float] = []
	for c in candidates:
		var a: Vector2 = c["a"]
		var b: Vector2 = c["b"]
		var z := (a.y + b.y) * 0.5
		var too_close := false
		for uz in used_z:
			if absf(uz - z) < MIN_BRIDGE_GAP:
				too_close = true
				break
		if too_close:
			continue
		used_z.append(z)
		var cls: int = c["cls"]
		var id := _add_road(a, b, cls, false, (b - a).normalized(), "Ponte sobre o Rio")
		var road: Dictionary = _data.roads[_data.roads.size() - 1]
		road["bridge"] = true
		road["ya"] = 0.0
		road["yb"] = 0.0
		_data.river["bridges"].append({
			"road": id, "z": z,
			"width": float(CityTypes.road_width(cls)),
			"a": a, "b": b,
		})


# -------------------------------------------------------- Diagonais ------

func _build_diagonals() -> void:
	var specs := [
		{"start": Vector2i(2, 2), "dir": Vector2(1.0, 0.62), "len": 22},
		{"start": Vector2i(_nx - 3, 3), "dir": Vector2(-0.85, 1.0), "len": 18},
		{"start": Vector2i(3, _nz - 3), "dir": Vector2(0.75, -1.0), "len": 16},
	]
	for spec in specs:
		_build_diagonal_chain(spec["start"], spec["dir"], int(spec["len"]))


func _build_diagonal_chain(start: Vector2i, dir: Vector2, steps: int) -> void:
	var i := start.x
	var j := start.y
	var target := dir.normalized()
	var used: Array[Vector2i] = []
	for _step in steps:
		var best := Vector2i(-1, -1)
		var best_dot := -INF
		for dj: int in [-1, 0, 1]:
			for di: int in [-1, 0, 1]:
				if di == 0 and dj == 0:
					continue
				var ni: int = i + di
				var nj: int = j + dj
				if ni < 0 or nj < 0 or ni >= _nx or nj >= _nz:
					continue
				if used.has(Vector2i(ni, nj)):
					continue
				var a := _node(i, j)
				var b := _node(ni, nj)
				if not _edge_on_land(a, b):
					continue
				var d := (b - a).normalized()
				var dot := d.dot(target)
				if dot > best_dot:
					best_dot = dot
					best = Vector2i(ni, nj)
		if best.x < 0:
			break
		var a := _node(i, j)
		var b := _node(best.x, best.y)
		if _find_road_between(a, b) < 0:
			_add_road(a, b, CityTypes.RoadClass.AVENUE, false,
				(b - a).normalized(), "Avenida Diagonal")
			_data.roads[_data.roads.size() - 1]["diagonal"] = true
		used.append(Vector2i(i, j))
		i = best.x
		j = best.y


func _find_road_between(a: Vector2, b: Vector2) -> int:
	for road in _data.roads:
		var ra: Vector2 = road["a"]
		var rb: Vector2 = road["b"]
		if (ra.distance_to(a) < 2.0 and rb.distance_to(b) < 2.0) \
				or (ra.distance_to(b) < 2.0 and rb.distance_to(a) < 2.0):
			return int(road["id"])
	return -1


# ------------------------------------------------- Rede de segurança ------

## Garante que o grafo dirigido alcança todos os cruzamentos a partir do
## centro. Se a mão única isolar um trecho (ex.: bolsões atrás do rio), as
## vias incidentes aos nós inalcançáveis passam a mão dupla. Executado DEPOIS
## de os cruzamentos existirem, para o grafo refletir a malha real.
func _ensure_reachability() -> void:
	if _data.intersections.is_empty():
		return
	for _pass in 12:
		var graph := RoadGraph.new()
		graph.build(_data)
		if graph.nodes.is_empty() or graph.is_strongly_reachable():
			return
		# BFS a partir do centro.
		var start := graph.nearest_node(Vector2.ZERO)
		var reachable := {start: true}
		var stack: Array[int] = [start]
		while not stack.is_empty():
			var cur: int = stack.pop_back()
			for edge in graph.adjacency[cur]:
				var nxt := int(edge["to"])
				if not reachable.has(nxt):
					reachable[nxt] = true
					stack.append(nxt)
		# Converte em mão dupla as vias que alimentam nós inalcançáveis.
		var road_by_id := {}
		for road in _data.roads:
			road_by_id[int(road["id"])] = road
		var changed := false
		for node in _data.intersections:
			var idx := graph.nearest_node(node["pos"])
			if reachable.has(idx):
				continue
			for rid in node["roads"]:
				var road: Dictionary = road_by_id.get(int(rid), {})
				if road.is_empty() or not bool(road.get("one_way", false)):
					continue
				road["one_way"] = false
				changed = true
		if not changed:
			return


# ------------------------------------------------------ Cruzamentos ------

func _build_intersections() -> void:
	_data.intersections.clear()
	var id := 0
	for j in _nz:
		for i in _nx:
			var pos := _node(i, j)
			if _data.is_water(pos) or _data.is_beach(pos):
				continue
			var incident: Array[int] = []
			var major := 0.0
			for key in [Vector2i(i - 1, j), Vector2i(i, j)]:
				if _h_road.has(key):
					var rid := int(_h_road[key])
					incident.append(rid)
					major = maxf(major, _road_width(rid))
			for key in [Vector2i(i, j - 1), Vector2i(i, j)]:
				if _v_road.has(key):
					var rid2 := int(_v_road[key])
					incident.append(rid2)
					major = maxf(major, _road_width(rid2))
			if incident.size() < 2:
				continue
			_data.intersections.append({
				"id": id,
				"pos": pos,
				"y": _data.height_at(pos),
				"roads": incident,
				"district": CityTypes.DistrictKind.RESIDENTIAL_MID,
				"signal": major >= CityTypes.road_width(CityTypes.RoadClass.AVENUE),
				"roundabout": false,
			})
			id += 1

	# Registra as diagonais nos nós pelos quais passam (para o GPS).
	for road in _data.roads:
		if not bool(road.get("diagonal", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		for node in _data.intersections:
			var p: Vector2 = node["pos"]
			if p.distance_to(a) < 2.0 or p.distance_to(b) < 2.0:
				if not (node["roads"] as Array).has(int(road["id"])):
					(node["roads"] as Array).append(int(road["id"]))


func _road_width(id: int) -> float:
	for road in _data.roads:
		if int(road["id"]) == id:
			return float(road["width"])
	return 0.0


# ------------------------------------------------------------ Quadras -----

func _build_blocks() -> void:
	_data.blocks.clear()
	var sw := CityTypes.SIDEWALK_WIDTH
	for j in _nz - 1:
		for i in _nx - 1:
			var n00 := _node(i, j)
			var n10 := _node(i + 1, j)
			var n11 := _node(i + 1, j + 1)
			var n01 := _node(i, j + 1)
			var quad := PackedVector2Array([n00, n10, n11, n01])
			if not _quad_on_land(quad):
				continue
			if _quad_touches_river(quad):
				continue
			var center := (n00 + n10 + n11 + n01) * 0.25
			# Retângulo INSCRITO no quadrilátero (garante não invadir a pista).
			var inset := sw + 1.0
			var left := maxf(n00.x, n01.x) + inset
			var right := minf(n10.x, n11.x) - inset
			var top := maxf(n00.y, n10.y) + inset
			var bottom := minf(n01.y, n11.y) - inset
			var size := Vector2(right - left, bottom - top)
			if size.x < 16.0 or size.y < 16.0:
				continue
			var rect := Rect2(Vector2(left, top), size)
			if _data.is_water(rect.get_center()):
				continue
			# Avenidas diagonais cortam o interior da quadra: nenhum lote pode
			# ficar sobre elas. Quadras atravessadas viram área aberta.
			if _rect_crossed_by_diagonal(rect):
				continue
			_data.blocks.append({
				"id": _next_block_id,
				"rect": rect,
				"polygon": quad,
				"raw_rect": rect,
				"district": CityTypes.DistrictKind.RESIDENTIAL_MID,
				"park": false,
				"parking": false,
				"roads": _block_roads(i, j),
				"base_y": _data.height_at(center),
			})
			_next_block_id += 1


func _block_roads(i: int, j: int) -> Array[int]:
	var out: Array[int] = []
	for key in [Vector2i(i, j), Vector2i(i + 1, j)]:
		if _v_road.has(key):
			out.append(int(_v_road[key]))
	for key in [Vector2i(i, j), Vector2i(i, j + 1)]:
		if _h_road.has(key):
			out.append(int(_h_road[key]))
	return out


func _quad_on_land(quad: PackedVector2Array) -> bool:
	for p in quad:
		if not IslandBuilder.contains(_data.island, p):
			return false
		if _data.is_water(p) or _data.is_beach(p):
			return false
	var center := (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
	return not (_data.is_water(center) or _data.is_beach(center))


## True se alguma avenida diagonal cruza o retângulo da quadra.
func _rect_crossed_by_diagonal(rect: Rect2) -> bool:
	for road in _data.roads:
		if not bool(road.get("diagonal", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		# Segmento vs. retângulo: verifica os 4 lados.
		var corners := [rect.position,
			Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]
		for k in 4:
			var e0: Vector2 = corners[k]
			var e1: Vector2 = corners[(k + 1) % 4]
			if Geometry2D.segment_intersects_segment(a, b, e0, e1) != null:
				return true
		# Segmento inteiro dentro do retângulo.
		if rect.has_point(a) or rect.has_point(b):
			return true
	return false


func _quad_touches_river(quad: PackedVector2Array) -> bool:
	if _data.river.is_empty() or not bool(_data.river.get("enabled", false)):
		return false
	var grow := float(_data.river.get("width", 0.0)) * 0.5 + 2.0
	var center := (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
	for water in _data.river.get("water_rects", []):
		var r: Rect2 = water
		if r.grow(grow).has_point(center):
			return true
		for p in quad:
			if r.grow(grow).has_point(p):
				return true
	return false


# ------------------------------------------------------------ Ferrovia ---

func _build_railways() -> void:
	_data.railways.clear()
	var b := _data.bounds()
	var p0 := Vector2(b.position.x + b.size.x * 0.16, b.position.y + b.size.y * 0.72)
	var p1 := Vector2(b.position.x + b.size.x * 0.86, b.position.y + b.size.y * 0.30)
	var points := PackedVector2Array()
	var steps := 40
	for k in steps + 1:
		var t := float(k) / float(steps)
		var p := p0.lerp(p1, t)
		var perp := (p1 - p0).normalized().orthogonal()
		p += perp * sin(t * PI) * 40.0
		if IslandBuilder.contains(_data.island, p) and not _data.is_water(p):
			points.append(p)
	if points.size() < 6:
		return

	var crossings: Array[Dictionary] = []
	for k in range(1, points.size()):
		var a := points[k - 1]
		var c := points[k]
		for road in _data.roads:
			if bool(road.get("bridge", false)):
				continue
			var ra: Vector2 = road["a"]
			var rb: Vector2 = road["b"]
			var hit: Variant = Geometry2D.segment_intersects_segment(a, c, ra, rb)
			if hit != null:
				crossings.append({"pos": hit as Vector2, "road": int(road["id"])})

	_data.railways.append({
		"id": 0,
		"points": points,
		"width": 6.0,
		"elevated": false,
		"y": 0.0,
		"level_crossings": crossings,
	})


# ----------------------------------------------------------- Viaduto ------

func _build_viaduct_data() -> void:
	_data.viaducts.clear()
	var center := _land.get_center()
	var ramp := 40.0
	var span := 300.0
	var base_y := _data.height_at(center)
	_data.viaducts.append({
		"start": Vector2(center.x - span * 0.5, center.y),
		"end": Vector2(center.x + span * 0.5, center.y),
		"width": CityTypes.road_width(CityTypes.RoadClass.AVENUE),
		"height": 7.0 + base_y,
		"base_y": base_y,
		"ramp_length": ramp,
	})
	_data.viaduct_park_zone = Rect2(
		Vector2(center.x - span * 0.5 + 6.0, center.y - 18.0),
		Vector2(maxf(10.0, span - 12.0), 36.0))


# -------------------------------------------------------------- Spawn -----

func _build_spawn() -> void:
	var center := _land.get_center()
	var best := Vector3(center.x, 0.2, center.y)
	var best_score := -INF
	for node in _data.intersections:
		var pos: Vector2 = node["pos"]
		if _data.is_water(pos):
			continue
		var score := 0.0
		if bool(node.get("signal", false)):
			score += 100.0
		score -= pos.distance_to(center) * 0.02
		if score > best_score:
			best_score = score
			best = Vector3(pos.x, _data.height_at(pos) + 0.3, pos.y)
	_data.spawn_point = best


# -------------------------------------------------------------- Ruído -----

func _noise(x: float, z: float) -> float:
	var xi := int(floor(x))
	var zi := int(floor(z))
	var xf := x - float(xi)
	var zf := z - float(zi)
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := zf * zf * (3.0 - 2.0 * zf)
	var a := _hash01(xi, zi)
	var b := _hash01(xi + 1, zi)
	var c := _hash01(xi, zi + 1)
	var d := _hash01(xi + 1, zi + 1)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


func _hash01(ix: int, iz: int) -> float:
	var n := ix * 374761393 + iz * 668265263 + _cfg.seed_value * 69069
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0