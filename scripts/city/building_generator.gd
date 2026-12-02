extends RefCounted
class_name BuildingGenerator
## Subdivide cada quadra em lotes e cria as construções.
##
## Forma urbana: anel de lotes voltados para a rua, com miolo de quadra
## livre (pátio ou estacionamento). Isso evita o efeito "parede contínua" e
## dá variedade de alturas e recuos sem custo de artistas.
##
## Cada construção guarda a direção da fachada (`front`) para que o kit
## visual saiba onde colocar porta, toldo e placa.

var _cfg: CityConfig
var _rng: RandomNumberGenerator


func build(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value + 4242
	data.buildings.clear()
	var id := 0
	for block in data.blocks:
		if block.get("park", false):
			continue
		var rect: Rect2 = block["rect"]
		var kind := int(block["district"])
		var profile := DistrictProfile.for_kind(kind, cfg)
		var lot_width: float = profile["lot_width"]
		var setback: float = profile["setback"]
		var depth := minf(cfg.lot_depth_max, maxf(10.0, rect.size.y * 0.42))
		# Bairros baixos têm mais de uma fileira de lotes (quarteirão denso,
		# como em cidade brasileira); o centro financeiro usa uma só.
		var bands := 2 if _is_low_rise(kind) else 1
		var rows := _ring_lots(rect, lot_width, depth, bands)
		var budget := mini(cfg.max_buildings_per_block, rows.size())
		var placed := 0
		for lot in rows:
			if placed >= budget:
				break
			if _rng.randf() > float(profile["fill"]):
				continue
			id = _add_building(data, lot, kind, profile, setback, id, block["id"])
			placed += 1


## Gera lotes no anel externo da quadra (frente para as quatro ruas).
## `bands` = quantas fileiras de lotes ocupam a profundidade disponível.
func _ring_lots(rect: Rect2, lot_width: float, depth: float, bands: int) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	var w := rect.size.x
	var d := rect.size.y
	if w < lot_width or d < lot_width:
		return lots
	var cols := maxi(1, int(floor(w / lot_width)))
	var rows := maxi(1, int(floor(d / lot_width)))
	var cw := w / float(cols)
	var ch := d / float(rows)
	var band_depth := minf(depth / float(bands), d * 0.45 / float(bands))

	# Frente norte e sul, uma faixa por fileira.
	for band in bands:
		for c in cols:
			var x := rect.position.x + c * cw
			lots.append({
				"rect": Rect2(Vector2(x, rect.position.y + band * band_depth),
					Vector2(cw, band_depth)),
				"front": Vector2(0.0, -1.0),
			})
			lots.append({
				"rect": Rect2(Vector2(x, rect.end.y - (band + 1) * band_depth),
					Vector2(cw, band_depth)),
				"front": Vector2(0.0, 1.0),
			})

	# Frente oeste e leste (sem repetir os cantos já cobertos).
	var inner_top := rect.position.y + bands * band_depth
	var inner_bottom := rect.end.y - bands * band_depth
	var inner_h := inner_bottom - inner_top
	if inner_h > 6.0:
		var side_rows := maxi(1, int(floor(inner_h / lot_width)))
		var side_h := inner_h / float(side_rows)
		for r in side_rows:
			var y := inner_top + r * side_h
			lots.append({
				"rect": Rect2(Vector2(rect.position.x, y), Vector2(band_depth, side_h)),
				"front": Vector2(-1.0, 0.0),
			})
			lots.append({
				"rect": Rect2(Vector2(rect.end.x - band_depth, y),
					Vector2(band_depth, side_h)),
				"front": Vector2(1.0, 0.0),
			})
	return lots


func _is_low_rise(kind: int) -> bool:
	return kind == CityTypes.DistrictKind.RESIDENTIAL_LOW \
		or kind == CityTypes.DistrictKind.RESIDENTIAL_MID \
		or kind == CityTypes.DistrictKind.SUBURBAN \
		or kind == CityTypes.DistrictKind.EXPANSION


func _add_building(data: CityMapData, lot: Dictionary, kind: int, profile: Dictionary,
		setback: float, id: int, block_id: int) -> int:
	var lot_rect: Rect2 = lot["rect"]
	var front: Vector2 = lot["front"]
	# Recuo frontal: afasta a construção da calçada.
	var rect := lot_rect.grow(-setback * 0.5)
	rect.position -= front * setback
	if rect.size.x < 5.0 or rect.size.y < 5.0:
		return id

	var height := _roll_height(profile)
	var floors := maxi(1, int(round(height / 3.4)))
	var palette: Array = profile["colors"]
	var color: Color = palette[_rng.randi_range(0, palette.size() - 1)]
	# Variação sutil de tom por construção (evita fachadas idênticas).
	color = color.lightened(_rng.randf_range(-0.06, 0.10))

	data.buildings.append({
		"id": id,
		"rect": rect,
		"height": height,
		"floors": floors,
		"district": kind,
		"color": color,
		"roof": int(profile["roof"]),
		"glass": float(profile["glass"]),
		"block_id": block_id,
		"poi_id": -1,
		"front": front,
		"kind": "generic",
	})
	return id + 1


## Altura com curva por região: centro financeiro concentra torres altas,
## bairros residenciais concentram casas baixas.
func _roll_height(profile: Dictionary) -> float:
	var lo: float = profile["min_height"]
	var hi: float = profile["max_height"]
	var curve: float = float(profile.get("height_curve", 2.0))
	var t := pow(_rng.randf(), curve)
	return lerpf(lo, hi, t)