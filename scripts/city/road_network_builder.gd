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

## Espaçamento da malha viária (m). Vem de CityConfig.street_spacing; numa
## metrópole de 5 km, 250 m produz quadras reais de cidade. É lido em tempo de
## execução (não é const) para acompanhar a escala configurada.
## A cada N ruas, uma avenida (a cada 4 => ~1.000 m).
const AVENUE_EVERY: int = 4
## A cada N avenidas, uma via arterial (a cada 3 => ~3.000 m).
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
	var step: float = maxf(40.0, _cfg.street_spacing)
	var ix := 0
	var x := _land.position.x
	while x <= _land.end.x + 0.01:
		# Não cria via dentro do leito do rio (a cidade é cortada por água).
		if not _inside_river_band(x, river_band):
			_lines_x.append(x)
			_class_x[x] = _classify_index(ix)
			_oneway_x[x] = _class_x[x] == CityTypes.RoadClass.STREET
		x += step
		ix += 1

	var iz := 0
	var z := _land.position.y
	while z <= _land.end.y + 0.01:
		_lines_z.append(z)
		_class_z[z] = _classify_index(iz)
		_oneway_z[z] = _class_z[z] == CityTypes.RoadClass.STREET
		z += step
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
	var has_island := not _data.island.is_empty()

	# Vias verticais (ao longo de Z).
	for i in _lines_x.size():
		var x: float = _lines_x[i]
		var cls: int = _class_x[x]
		var one_way: bool = _oneway_x[x]
		var za := y0
		var zb := y1
		if has_island:
			var ext := IslandBuilder.z_extent_at_x(_data.island, x)
			if ext.x == INF:
				# Sem terra nesta coluna: via degenerada (mantém o id estável).
				za = y0
				zb = y0
			else:
				za = ext.x
				zb = ext.y
		_data.roads.append(_make_road(
			road_id, Vector2(x, za), Vector2(x, zb), cls, one_way,
			Vector2(0.0, _flow_sign(i)), _name_for(cls, i, true)
		))
		road_id += 1

	# Vias horizontais (ao longo de X).
	for j in _lines_z.size():
		var z: float = _lines_z[j]
		var cls: int = _class_z[z]
		var one_way: bool = _oneway_z[z]
		var xa := x0
		var xb := x1
		if has_island:
			var ext := IslandBuilder.x_extent_at_z(_data.island, z)
			if ext.x == INF:
				xa = x0
				xb = x0
			else:
				xa = ext.x
				xb = ext.y
		_data.roads.append(_make_road(
			road_id, Vector2(xa, z), Vector2(xb, z), cls, one_way,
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
	# Nem toda via que cruza o rio ganha ponte: numa malha de 36 m isso daria
	# uma travessia a cada 36 m, e as pontes (largura ~6-10 m) se sobreporiam
	# até cobrir o rio inteiro — o jogador nunca pisaria no leito.
	#
	# Estratégia: pontes nas vias mais importantes primeiro, respeitando um
	# vão mínimo entre travessias. As demais vias param na margem.
	_data.river["bridges"] = []
	if _data.river.is_empty() or not bool(_data.river.get("enabled", false)):
		return
	const MIN_BRIDGE_GAP: float = 46.0
	var candidates: Array[Dictionary] = []
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if absf(b.y - a.y) > 0.5:
			continue  # só vias no sentido X
		if not WaterBuilder.crosses_river(_data, a, b):
			continue
		candidates.append(road)
	# Via mais larga (mais importante) primeiro; empate pela posição no mapa.
	candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if not is_equal_approx(float(x["width"]), float(y["width"])):
			return float(x["width"]) > float(y["width"])
		return float((x["a"] as Vector2).y) < float((y["a"] as Vector2).y))
	var used_z: Array[float] = []
	for road in candidates:
		var z := float((road["a"] as Vector2).y)
		var too_close := false
		for uz in used_z:
			if absf(uz - z) < MIN_BRIDGE_GAP:
				too_close = true
				break
		if too_close:
			# Sem ponte: a via NÃO pode seguir sobre a água (ficaria um
			# tabuleiro flutuante). Ela termina na margem do rio.
			_trim_at_river(road)
			continue
		used_z.append(z)
		road["bridge"] = true
		_data.river["bridges"].append({
			"road": int(road["id"]),
			"z": z,
			"width": float(road["width"]),
		})


## Encurta uma via até a margem do rio (usada quando ela não recebe ponte).
func _trim_at_river(road: Dictionary) -> void:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var half_w := float(road["width"]) * 0.5
	var z := a.y
	var river_left := INF
	for water in _data.river.get("water_rects", []):
		var r: Rect2 = water
		if z >= r.position.y - 1.0 and z <= r.end.y + 1.0:
			river_left = minf(river_left, r.position.x)
	if river_left == INF:
		return
	var new_b_x := river_left - half_w - 1.0
	if new_b_x <= a.x + 8.0:
		# Via curta demais: encolhe a partir do outro lado também.
		road["b"] = Vector2(a.x + 8.0, b.y)
		return
	road["b"] = Vector2(new_b_x, b.y)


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
			# Fora da ilha (mar): não existe cruzamento.
			if not _data.island.is_empty() and not IslandBuilder.contains(_data.island, Vector2(x, z)):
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
			# Com a ilha, a quadra precisa estar INTEIRA em terra (os 4 cantos
			# dentro da máscara): evita lotes flutuando no mar nas bordas.
			if not _data.island.is_empty() and not _rect_fully_on_island(rect):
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
	# Margem enxuta: numa malha de 36 m, uma margem generosa apagava 2-3
	# colunas inteiras de quadras ao longo do rio.
	var grow := float(_data.river.get("width", 0.0)) * 0.5 + 1.0
	for water in _data.river.get("water_rects", []):
		if rect.intersects((water as Rect2).grow(grow)):
			return true
	return false


## True se os 4 cantos (e o centro) da quadra estão dentro da ilha.
func _rect_fully_on_island(rect: Rect2) -> bool:
	var pts := [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		Vector2(rect.position.x, rect.end.y),
		rect.end,
		rect.get_center(),
	]
	for p in pts:
		if not IslandBuilder.contains(_data.island, p):
			return false
	return true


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
	_data.intersections[best]["radius"] = 11.0
	_data.roundabout_center = target
	_data.roundabout_radius = 11.0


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
		var inward := Vector2(-signf(c.x), -signf(c.y)) * 30.0
		var a: Vector2 = c + Vector2(inward.x, 0.0)
		var b: Vector2 = c + Vector2(0.0, inward.y)
		# Cidade insular: os cantos do retângulo do mundo caem no mar. Move o
		# trevo para um ponto de TERRA caminhando do canto em direção ao centro
		# da ilha (preserva as alças de acesso e as vias de mão única).
		if not _data.island.is_empty() and not IslandBuilder.contains(_data.island, c):
			var target := IslandBuilder.center(_data.island)
			var step: Vector2 = c.direction_to(target)
			var found := false
			for k in 400:
				c += step * 12.0
				if IslandBuilder.contains(_data.island, c):
					found = true
					break
			if not found:
				continue
			inward = Vector2(-signf(c.x), -signf(c.y)) * 30.0
			a = c + Vector2(inward.x, 0.0)
			b = c + Vector2(0.0, inward.y)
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
	# Viaduto sobre o eixo central. As rampas precisam caber INTEIRAS em terra:
	# antes iam até x = 106 e a rampa invadia a praia e o mar, criando colisão
	# em cima da faixa rasa (o jogador não conseguia molhar os pés).
	#
	# Numa metrópole de 5 km, o viaduto NÃO atravessa o mapa: é um elevado
	# local de ~400 m sobre o eixo central, perto do miolo urbano.
	var ramp := 40.0
	var span := 400.0
	var center_x := 0.0
	var deck_start := center_x - span * 0.5
	var deck_end := center_x + span * 0.5
	_data.viaducts.append({
		"start": Vector2(deck_start, 0.0),
		"end": Vector2(deck_end, 0.0),
		"width": CityTypes.road_width(CityTypes.RoadClass.AVENUE),
		"height": 7.0,
		"ramp_length": ramp,
	})
	_data.viaduct_park_zone = Rect2(
		Vector2(deck_start + 6.0, -18.0),
		Vector2(maxf(10.0, deck_end - deck_start - 12.0), 36.0))


# -------------------------------------------------------------- Spawn -----

func _build_spawn() -> void:
	# Nasce sobre a PISTA, num cruzamento sinalizado próximo do centro.
	# O bug anterior somava (+14, +14) a partir do cruzamento, o que caía
	# DENTRO de um lote (e de um prédio de 78 m): o jogador nascia enterrado.
	var center := _land.get_center()
	var best := Vector3(center.x, 0.2, center.y)
	var best_score := -INF
	for node in _data.intersections:
		var pos: Vector2 = node["pos"]
		if _data.is_water(pos):
			continue
		var spot := _roadside_point(pos)
		if spot == Vector2.INF:
			continue
		var score := 0.0
		if bool(node.get("signal", false)):
			score += 100.0
		score -= spot.distance_to(center) * 0.02
		if score > best_score:
			best_score = score
			best = Vector3(spot.x, 0.2, spot.y)
	_data.spawn_point = best


## Ponto sobre a pista, a poucos metros de um cruzamento (nunca dentro de lote).
func _roadside_point(node_pos: Vector2) -> Vector2:
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if int(road["class"]) == CityTypes.RoadClass.ACCESS:
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var vertical := absf(b.x - a.x) < 0.01
		if vertical:
			if absf(a.x - node_pos.x) > 0.6:
				continue
			if node_pos.y < minf(a.y, b.y) or node_pos.y > maxf(a.y, b.y):
				continue
			# 12 m ao longo da via, no eixo da pista.
			return Vector2(a.x, node_pos.y + 12.0)
		if absf(a.y - node_pos.y) > 0.6:
			continue
		if node_pos.x < minf(a.x, b.x) or node_pos.x > maxf(a.x, b.x):
			continue
		return Vector2(node_pos.x + 12.0, a.y)
	return Vector2.INF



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