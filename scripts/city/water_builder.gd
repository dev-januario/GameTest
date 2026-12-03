extends RefCounted
class_name WaterBuilder
## Gera o litoral (praia + mar) e o rio que corta a cidade.
##
## Litoral: uma faixa de 1000 m de largura no lado escolhido do mapa, dividida
## em 100 m de areia e 900 m de mar, com um limite físico no fim do mar.
## Rio: linha d'água sinuosa cortando o mapa, com pontes nas vias que o
## atravessam.
##
## A água é representada por retângulos (para exclusão de vias/prédios e para
## o minimapa) e por geometria própria no chunk (superfície + leito).

var _cfg: CityConfig
var _rng: RandomNumberGenerator


func build(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value + 555
	_build_coast(data)
	_build_river(data)


# ----------------------------------------------------------- Litoral -----

func _build_coast(data: CityMapData) -> void:
	var b := data.bounds()
	var strip := _cfg.coast_strip_width
	var beach_w := _cfg.beach_width
	var sea_w := _cfg.sea_depth
	var side := _cfg.coast_side.to_lower()

	var beach_rect := Rect2()
	var sea_rect := Rect2()
	var wall_rect := Rect2()

	match side:
		"west":
			beach_rect = Rect2(Vector2(b.position.x, b.position.y),
				Vector2(beach_w, b.size.y))
			sea_rect = Rect2(Vector2(b.position.x + beach_w, b.position.y),
				Vector2(sea_w, b.size.y))
			wall_rect = Rect2(Vector2(b.position.x, b.position.y),
				Vector2(2.0, b.size.y))
		"north":
			beach_rect = Rect2(Vector2(b.position.x, b.position.y),
				Vector2(b.size.x, beach_w))
			sea_rect = Rect2(Vector2(b.position.x, b.position.y + beach_w),
				Vector2(b.size.x, sea_w))
			wall_rect = Rect2(Vector2(b.position.x, b.position.y),
				Vector2(b.size.x, 2.0))
		"south":
			beach_rect = Rect2(Vector2(b.position.x, b.end.y - strip),
				Vector2(b.size.x, beach_w))
			sea_rect = Rect2(Vector2(b.position.x, b.end.y - sea_w),
				Vector2(b.size.x, sea_w))
			wall_rect = Rect2(Vector2(b.position.x, b.end.y - 2.0),
				Vector2(b.size.x, 2.0))
		_:
			# "east" (padrão): litoral à direita do mapa.
			beach_rect = Rect2(Vector2(b.end.x - strip, b.position.y),
				Vector2(beach_w, b.size.y))
			sea_rect = Rect2(Vector2(b.end.x - sea_w, b.position.y),
				Vector2(sea_w, b.size.y))
			wall_rect = Rect2(Vector2(b.end.x - 2.0, b.position.y),
				Vector2(2.0, b.size.y))

	# Faixa rasa junto à praia (onde se pode entrar na água a pé) e a
	# barreira no seu limite. Ficam nos DADOS para que a profundidade da água
	# seja consultável por qualquer sistema (jogador, minimapa, testes).
	var wade_rect := Rect2()
	var barrier_rect := Rect2()
	var wade_w := minf(6.0, sea_w * 0.5)
	var bt := 0.8
	match side:
		"west":
			wade_rect = Rect2(sea_rect.position, Vector2(wade_w, sea_rect.size.y))
			barrier_rect = Rect2(Vector2(sea_rect.position.x + wade_w, sea_rect.position.y),
				Vector2(bt, sea_rect.size.y))
		"north":
			wade_rect = Rect2(sea_rect.position, Vector2(sea_rect.size.x, wade_w))
			barrier_rect = Rect2(Vector2(sea_rect.position.x, sea_rect.position.y + wade_w),
				Vector2(sea_rect.size.x, bt))
		"south":
			wade_rect = Rect2(Vector2(sea_rect.position.x, sea_rect.end.y - wade_w),
				Vector2(sea_rect.size.x, wade_w))
			barrier_rect = Rect2(Vector2(sea_rect.position.x, sea_rect.end.y - wade_w - bt),
				Vector2(sea_rect.size.x, bt))
		_:
			wade_rect = Rect2(sea_rect.position, Vector2(wade_w, sea_rect.size.y))
			barrier_rect = Rect2(Vector2(sea_rect.position.x + wade_w, sea_rect.position.y),
				Vector2(bt, sea_rect.size.y))

	data.coast = {
		"side": side,
		"wade_rect": wade_rect,
		"barrier_rect": barrier_rect,
		"wade_depth": 0.25,
		"deep_depth": 3.4,
		"strip_rect": beach_rect.merge(sea_rect),
		"beach_rect": beach_rect,
		"sea_rect": sea_rect,
		"wall_rect": wall_rect,
		"beach_width": beach_w,
		"sea_width": sea_w,
		"beach_area_m2": beach_rect.get_area(),
		"sea_area_m2": sea_rect.get_area(),
		"wall_height": _cfg.sea_wall_height,
	}


## Área de terra firme (mapa menos a faixa de mar).
func land_rect(data: CityMapData) -> Rect2:
	var b := data.bounds()
	if data.coast.is_empty():
		return b
	var sea: Rect2 = data.coast.get("sea_rect", Rect2())
	var beach: Rect2 = data.coast.get("beach_rect", Rect2())
	var water := sea.merge(beach)
	# Terra = tudo antes do início da faixa litorânea.
	var side := String(data.coast.get("side", "east"))
	match side:
		"west":
			return Rect2(Vector2(water.end.x, b.position.y),
				Vector2(b.end.x - water.end.x, b.size.y))
		"north":
			return Rect2(Vector2(b.position.x, water.end.y),
				Vector2(b.size.x, b.end.y - water.end.y))
		"south":
			return Rect2(b.position, Vector2(b.size.x, water.position.y - b.position.y))
		_:
			return Rect2(b.position, Vector2(water.position.x - b.position.x, b.size.y))


# --------------------------------------------------------------- Rio -----

func _build_river(data: CityMapData) -> void:
	if not _cfg.river_enabled:
		data.river = {"enabled": false}
		return

	var b := data.bounds()
	var width := _cfg.river_width
	var base_x := b.position.x + _cfg.extent_x * _cfg.river_x_fraction
	var points: Array[Vector2] = []
	var water_rects: Array[Rect2] = []
	var step := 40.0
	var z := b.position.y
	var i := 0
	while z <= b.end.y:
		var t := float(i) * 0.55
		var offset := sin(t) * _cfg.river_meander \
			+ sin(t * 2.3 + 1.7) * _cfg.river_meander * 0.35
		var x := base_x + offset
		points.append(Vector2(x, z))
		z += step
		i += 1
	# Fecha exatamente no limite do mapa (o passo fixo pode parar antes),
	# para o rio atravessar de ponta a ponta.
	if points.size() > 0 and absf(points[points.size() - 1].y - b.end.y) > 0.01:
		var t_end := float(i) * 0.55
		var off_end := sin(t_end) * _cfg.river_meander \
			+ sin(t_end * 2.3 + 1.7) * _cfg.river_meander * 0.35
		points.append(Vector2(base_x + off_end, b.end.y))

	# Retângulos aproximados por segmento (usados para exclusão e minimapa).
	for k in range(1, points.size()):
		var a := points[k - 1]
		var c := points[k]
		var half := width * 0.5
		var rect := Rect2(
			Vector2(minf(a.x, c.x) - half, minf(a.y, c.y)),
			Vector2(absf(c.x - a.x) + half * 2.0, absf(c.y - a.y))
		)
		water_rects.append(rect)

	data.river = {
		"enabled": true,
		"centerline": points,
		"width": width,
		# Profundidade EFETIVA do leito do rio: rasa, para atravessar a pé.
		# (_cfg.river_depth é a profundidade visual/estrutural do canal.)
		"depth": 0.30,
		"water_rects": water_rects,
		"bridges": [],
	}


## Testa se um ponto cai no leito do rio (com margem).
func _in_river(data: CityMapData, point: Vector2, margin: float = 0.0) -> bool:
	if data.river.is_empty() or not bool(data.river.get("enabled", false)):
		return false
	var half := float(data.river.get("width", 0.0)) * 0.5 + margin
	for rect in data.river.get("water_rects", []):
		if (rect as Rect2).grow(margin).has_point(point):
			return true
	return false


## True se um segmento de via cruza o leito do rio.
static func crosses_river(data: CityMapData, a: Vector2, b: Vector2) -> bool:
	if data.river.is_empty() or not bool(data.river.get("enabled", false)):
		return false
	var steps := maxi(2, int(a.distance_to(b) / 12.0))
	for s in steps + 1:
		var p := a.lerp(b, float(s) / float(steps))
		for rect in data.river.get("water_rects", []):
			if (rect as Rect2).has_point(p):
				return true
	return false