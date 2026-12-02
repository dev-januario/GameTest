extends RefCounted
class_name RoadNetworkBuilder
## Gera a malha viária da cidade (extensão retangular).
##
## Estrutura:
##  - grade de avenidas (a cada 800 m) e ruas (a cada 400 m) apenas em terra
##    firme, nunca sobre a praia, o mar ou o leito do rio;
##  - anel viário (rodovia) no perímetro de terra, com trevos nos cantos;
##  - avenida marginal acompanhando toda a orla da praia;
##  - pontes onde as vias cruzam o rio;
##  - rotatória e viaduto no miolo urbano.
##
## Toda a geometria nasce de CityConfig: nada de coordenadas mágicas.

## Espaçamento entre ruas (m). Cidade brasileira: quarteirões compactos de
## ~120 m, que é o que dá a sensação de "cidade" (antes eram 400 m: quadras
## gigantes com miolo vazio).
const STREET_STEP: float = 120.0
## A cada N ruas, uma avenida (a cada 4 => 480 m).
const AVENUE_EVERY: int = 4
## A cada N avenidas, uma via arterial (a cada 3 => ~1440 m).
const ARTERIAL_EVERY: int = 3

var _cfg: CityConfig
var _rng: RandomNumberGenerator
var _data: CityMapData
var _land: Rect2

var _lines_x: Array[float] = []
var _lines_z: Array[float] = []
var _class_x: Dictionary = {}
var _class_z: Dictionary = {}
var _oneway_x: Dictionary = {}
var _oneway_z: Dictionary = {}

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


func build(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_data = data
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value

	_land = WaterBuilder.new().land_rect(data)
	_build_lines()
	_build_roads()
	_build_bridges()
	_build_intersections()
	_build_blocks()
	_build_roundabout()
	_build_trevos()
	_build_viaduct_data()
	_build_spawn()


# ------------------------------------------------------------- Grade ------

func _build_lines() -> void:
	_lines_x.clear()
	_lines_z.clear()
	_class_x.clear()
	_class_z.clear()
	_oneway_x.clear()
	_oneway_z.clear()

	var river_band := _river_band_x()
	var ix := 0
	var x := _land.position.x
	while x <= _land.end.x + 0.01:
		# Não cria via dentro do leito do rio (a cidade é cortada por água).
		if not _inside_river_band(x, river_band):
			_lines_x.append(x)
			_class_x[x] = _classify_index(ix)
			_oneway_x[x] = _class_x[x] == CityTypes.RoadClass.STREET
		x += STREET_STEP
		ix += 1

	var iz := 0
	var z := _land.position.y
	while z <= _land.end.y + 0.01:
		_lines_z.append(z)
		_class_z[z] = _classify_index(iz)
		_oneway_z[z] = _class_z[z] == CityTypes.RoadClass.STREET
		z += STREET_STEP
		iz += 1

	# Fecha o anel viário: garante uma via exatamente na borda da terra, mesmo
	# quando a grade não cai no limite.
	_close_ring(_lines_x, _class_x, _oneway_x, _land.position.x, _land.end.x)
	_close_ring(_lines_z, _class_z, _oneway_z, _land.position.y, _land.end.y)

	# Avenida marginal (beira-mar) entra na grade: assim as quadras já são
	# calculadas descontando o leito dela, e nenhum prédio invade a via.
	_add_marginal_line(_lines_x, _class_x, _oneway_x, true)
	_add_marginal_line(_lines_z, _class_z, _oneway_z, false)


## Acrescenta a avenida marginal como linha da grade, no eixo correspondente
## ao lado do litoral.
func _add_marginal_line(lines: Array[float], classes: Dictionary,
		oneways: Dictionary, is_x_axis: bool) -> void:
	if _data.coast.is_empty():
		return
	var beach: Rect2 = _data.coast.get("beach_rect", Rect2())
	var side := String(_data.coast.get("side", "east"))
	var inset := CityTypes.road_width(CityTypes.RoadClass.AVENUE) * 0.5 + 6.0
	var pos := 0.0
	var on_x := false
	match side:
		"west":
			pos = beach.end.x + inset
			on_x = true
		"east":
			pos = beach.position.x - inset
			on_x = true
		"north":
			pos = beach.end.y + inset
			on_x = false
		"south":
			pos = beach.position.y - inset
			on_x = false
	if on_x != is_x_axis:
		return
	lines.append(pos)
	lines.sort()
	classes[pos] = CityTypes.RoadClass.AVENUE
	oneways[pos] = false


## Acrescenta a borda final (se faltar) e classifica as duas pontas como
## rodovia, formando o contorno viário do distrito.
func _close_ring(lines: Array[float], classes: Dictionary, oneways: Dictionary,
		start_pos: float, end_pos: float) -> void:
	if lines.is_empty():
		return
	if absf(lines[lines.size() - 1] - end_pos) > 1.0:
		lines.append(end_pos)
	lines.sort()
	for edge in [0, lines.size() - 1]:
		var p: float = lines[edge]
		classes[p] = CityTypes.RoadClass.HIGHWAY
		oneways[p] = false


## Faixa em X ocupada pelo rio (incluindo margem), ou null se não houver rio.
func _river_band_x() -> Dictionary:
	if not _cfg.river_enabled:
		return {}
	var base_x := _land.position.x + _cfg.extent_x * _cfg.river_x_fraction
	var half := _cfg.river_meander * 1.35 + _cfg.river_width * 0.5
	return {"min": base_x - half, "max": base_x + half}


func _inside_river_band(x: float, band: Dictionary) -> bool:
	if band.is_empty():
		return false
	return x > float(band["min"]) and x < float(band["max"])


func _classify_index(index: int) -> int:
	# Perímetro = rodovia; arteriais e avenidas em intervalos regulares;
	# o resto são ruas de bairro (mão única).
	if index == 0:
		return CityTypes.RoadClass.HIGHWAY
	if index % (AVENUE_EVERY * ARTERIAL_EVERY) == 0:
		return CityTypes.RoadClass.ARTERIAL
	if index % AVENUE_EVERY == 0:
		return CityTypes.RoadClass.AVENUE
	# Ruas internas alternam comercial/residencial para variar o tecido.
	return CityTypes.RoadClass.COMMERCIAL if (index % 3) == 1 \
		else CityTypes.RoadClass.RESIDENTIAL


func _flow_sign(index: int) -> float:
	return 1.0 if (index % 2) == 0 else -1.0


# -------------------------------------------------------------- Vias ------

func _build_roads() -> void:
	_data.roads.clear()
	var road_id := 0
	var y0 := _land.position.y
	var y1 := _land.end.y
	var x0 := _land.position.x
	var x1 := _land.end.x

	# Vias verticais (ao longo de Z).
	for i in _lines_x.size():
		var x: float = _lines_x[i]
		var cls: int = _class_x[x]
		var one_way: bool = _oneway_x[x]
		_data.roads.append(_make_road(
			road_id, Vector2(x, y0), Vector2(x, y1), cls, one_way,
			Vector2(0.0, _flow_sign(i)), _name_for(cls, i, true)
		))
		road_id += 1

	# Vias horizontais (ao longo de X).
	for j in _lines_z.size():
		var z: float = _lines_z[j]
		var cls: int = _class_z[z]
		var one_way: bool = _oneway_z[z]
		_data.roads.append(_make_road(
			road_id, Vector2(x0, z), Vector2(x1, z), cls, one_way,
			Vector2(_flow_sign(j), 0.0), _name_for(cls, j, false)
		))
		road_id += 1


func _make_road(id: int, a: Vector2, b: Vector2, cls: int, one_way: bool,
		dir: Vector2, road_name: String) -> Dictionary:
	return {
		"id": id,
		"a": a,
		"b": b,
		"class": cls,
		"width": CityTypes.road_width(cls),
		"one_way": one_way,
		"dir": dir.normalized(),
		"name": road_name,
		"lanes": int(CityTypes.ROAD_LANES_PER_DIRECTION.get(cls, 1)),
		"elevated": false,
		"bridge": false,
	}


func _name_for(cls: int, index: int, vertical: bool) -> String:
	if cls == CityTypes.RoadClass.HIGHWAY:
		return "Rodovia do Contorno"
	if cls == CityTypes.RoadClass.AVENUE:
		return String(AVENUE_NAMES[index % AVENUE_NAMES.size()])
	return String(STREET_NAMES[(index * 3 + (1 if vertical else 0)) % STREET_NAMES.size()])


# ------------------------------------------------------------ Pontes -----

func _build_bridges() -> void:
	# Toda via horizontal que cruza o leito do rio recebe uma ponte.
	_data.river["bridges"] = []
	if _data.river.is_empty() or not bool(_data.river.get("enabled", false)):
		return
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if absf(b.y - a.y) > 0.5:
			continue  # só vias no sentido X
		if WaterBuilder.crosses_river(_data, a, b):
			road["bridge"] = true
			_data.river["bridges"].append({
				"road": int(road["id"]),
				"z": a.y,
				"width": float(road["width"]),
			})


# ------------------------------------------------------ Cruzamentos ------

func _build_intersections() -> void:
	_data.intersections.clear()
	var id := 0
	for i in _lines_x.size():
		var x: float = _lines_x[i]
		for j in _lines_z.size():
			var z: float = _lines_z[j]
			# O centro fica sob o viaduto: não é cruzamento de nível.
			if absf(x) < 0.01 and absf(z) < 0.01:
				continue
			var cls_x: int = _class_x[x]
			var cls_z: int = _class_z[z]
			var major := maxi(int(CityTypes.ROAD_WIDTH.get(cls_x, 12.0)),
				int(CityTypes.ROAD_WIDTH.get(cls_z, 12.0)))
			_data.intersections.append({
				"id": id,
				"pos": Vector2(x, z),
				"y": 0.0,
				"roads": [_road_id_vertical(x), _road_id_horizontal(z)],
				"district": CityTypes.DistrictKind.RESIDENTIAL_MID,
				"signal": major >= int(CityTypes.ROAD_WIDTH.get(CityTypes.RoadClass.AVENUE, 22.0)),
				"roundabout": false,
			})
			id += 1


func _road_id_vertical(x: float) -> int:
	for i in _lines_x.size():
		if absf(_lines_x[i] - x) < 0.01:
			return i
	return -1


func _road_id_horizontal(z: float) -> int:
	for j in _lines_z.size():
		if absf(_lines_z[j] - z) < 0.01:
			return _lines_x.size() + j
	return -1


# ------------------------------------------------------------ Quadras -----

func _build_blocks() -> void:
	_data.blocks.clear()
	var id := 0
	var inset := CityTypes.SIDEWALK_WIDTH
	for i in _lines_x.size() - 1:
		var x0: float = _lines_x[i]
		var x1: float = _lines_x[i + 1]
		var w0: float = CityTypes.road_width(_class_x[x0])
		var w1: float = CityTypes.road_width(_class_x[x1])
		for j in _lines_z.size() - 1:
			var z0: float = _lines_z[j]
			var z1: float = _lines_z[j + 1]
			var h0: float = CityTypes.road_width(_class_z[z0])
			var h1: float = CityTypes.road_width(_class_z[z1])

			var left := x0 + w0 * 0.5 + inset
			var right := x1 - w1 * 0.5 - inset
			var top := z0 + h0 * 0.5 + inset
			var bottom := z1 - h1 * 0.5 - inset
			var size := Vector2(right - left, bottom - top)
			if size.x < 8.0 or size.y < 8.0:
				continue
			var rect := Rect2(Vector2(left, top), size)
			# Descarta quadras que invadem água (rio) ou a faixa litorânea.
			if _touches_water(rect):
				continue
			_data.blocks.append({
				"id": id,
				"rect": rect,
				"raw_rect": Rect2(
					Vector2(x0 + w0 * 0.5, z0 + h0 * 0.5),
					Vector2((x1 - w1 * 0.5) - (x0 + w0 * 0.5),
						(z1 - h1 * 0.5) - (z0 + h0 * 0.5))),
				"district": CityTypes.DistrictKind.RESIDENTIAL_MID,
				"park": false,
				"parking": false,
				"roads": [
					_road_id_vertical(x0), _road_id_vertical(x1),
					_road_id_horizontal(z0), _road_id_horizontal(z1),
				],
			})
			id += 1


func _touches_water(rect: Rect2) -> bool:
	if not _data.coast.is_empty():
		var strip: Rect2 = _data.coast.get("strip_rect", Rect2())
		if rect.intersects(strip):
			return true
	if _data.river.is_empty() or not bool(_data.river.get("enabled", false)):
		return false
	var grow := float(_data.river.get("width", 0.0)) * 0.5 + CityTypes.SIDEWALK_WIDTH
	for water in _data.river.get("water_rects", []):
		if rect.intersects((water as Rect2).grow(grow)):
			return true
	return false


# --------------------------------------------------------- Rotatória ------

func _build_roundabout() -> void:
	# Rotatória num cruzamento de avenidas próximo ao centro urbano.
	var target := Vector2.ZERO
	var best := -1
	var best_d := INF
	for node in _data.intersections:
		var pos: Vector2 = node["pos"]
		var d := pos.distance_to(Vector2.ZERO)
		if d < best_d and bool(node.get("signal", false)):
			best_d = d
			best = int(node["id"])
	if best < 0:
		return
	target = _data.intersections[best]["pos"]
	_data.intersections[best]["roundabout"] = true
	_data.intersections[best]["signal"] = false
	_data.intersections[best]["radius"] = 20.0
	_data.roundabout_center = target
	_data.roundabout_radius = 20.0


# ------------------------------------------------------------- Trevos -----

func _build_trevos() -> void:
	_data.trevos.clear()
	var next_id := _data.roads.size()
	var corners := [
		Vector2(_land.position.x, _land.position.y),
		Vector2(_land.end.x, _land.position.y),
		Vector2(_land.position.x, _land.end.y),
		Vector2(_land.end.x, _land.end.y),
	]
	for c in corners:
		var inward := Vector2(-signf(c.x), -signf(c.y)) * 60.0
		var a: Vector2 = c + Vector2(inward.x, 0.0)
		var b: Vector2 = c + Vector2(0.0, inward.y)
		_data.roads.append(_make_road(
			next_id, a, b, CityTypes.RoadClass.ACCESS, true,
			(b - a).normalized(), "Alça de Acesso"))
		_data.trevos.append({
			"center": c, "ramp_road": next_id, "ramp_a": a, "ramp_b": b,
		})
		next_id += 1


# ----------------------------------------------------------- Viaduto ------

func _build_viaduct_data() -> void:
	_data.viaducts.clear()
	_data.viaducts.append({
		"start": Vector2(-260.0, 0.0),
		"end": Vector2(260.0, 0.0),
		"width": CityTypes.road_width(CityTypes.RoadClass.AVENUE),
		"height": 7.0,
		"ramp_length": 60.0,
	})
	_data.viaduct_park_zone = Rect2(Vector2(-120.0, -60.0), Vector2(240.0, 120.0))


# -------------------------------------------------------------- Spawn -----

func _build_spawn() -> void:
	# Nasce no tecido urbano (avenida perto do centro), onde há cidade de fato.
	# Antes nascia na praia, longe de tudo: a primeira impressão era de vazio.
	var center := _land.get_center()
	var best := Vector3(center.x, 0.2, center.y)
	var best_score := -INF
	for node in _data.intersections:
		var pos: Vector2 = node["pos"]
		if _data.is_water(pos):
			continue
		# Prefere cruzamentos de avenida/arterial próximos do centro.
		var score := 0.0
		if bool(node.get("signal", false)):
			score += 100.0
		score -= pos.distance_to(center) * 0.02
		if score > best_score:
			best_score = score
			best = Vector3(pos.x + 14.0, 0.2, pos.y + 14.0)
	_data.spawn_point = best
	return


func _build_spawn_beach() -> void:
	# (mantido para uso futuro: nascer na orla)
	if not _data.coast.is_empty():
		var beach: Rect2 = _data.coast.get("beach_rect", Rect2())
		var side := String(_data.coast.get("side", "east"))
		match side:
			"west":
				_data.spawn_point = Vector3(beach.end.x + 14.0, 0.2, 0.0)
			"north":
				_data.spawn_point = Vector3(0.0, 0.2, beach.end.y + 14.0)
			"south":
				_data.spawn_point = Vector3(0.0, 0.2, beach.position.y - 14.0)
			_:
				_data.spawn_point = Vector3(beach.position.x - 14.0, 0.2, 0.0)
		return
	_data.spawn_point = Vector3(0.0, 0.2, 96.0)