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
		# Ocupação densa: fileiras de lotes preenchendo TODA a quadra, com
		# recuos internos. Antes só havia um anel perimetral e o miolo ficava
		# vazio (4% de cobertura); agora a quadra é loteada em profundidade.
		var lots := _subdivide_block(rect, kind, profile)
		var placed := 0
		# Estilo dominante da quadra (igreja, comércio de rua, casas...).
		var block_style := _pick_block_style(kind)
		for lot in lots:
			if placed >= cfg.max_buildings_per_block:
				break
			# Em bairros de baixa densidade, alguns lotes ficam vazios (pátio).
			if _rng.randf() > float(profile["fill"]):
				continue
			# Segurança: nunca construir sobre água/praia (o contorno da ilha
			# é mais fino que a malha de quadras em alguns pontos da costa).
			var lot_center: Vector2 = (lot["rect"] as Rect2).get_center()
			if data.is_water(lot_center) or data.is_beach(lot_center):
				continue
			var style := block_style if _rng.randf() < 0.75 else _pick_block_style(kind)
			id = _add_building(data, lot, kind, profile, float(profile["setback"]),
				id, block["id"], style)
			placed += 1


## Subdivide uma quadra em lotes que cobrem a área inteira.
##
## Estratégia: fileiras paralelas à via mais longa, cada fileira dividida em
## lotes. O miolo é ocupado por pátios/estacionamentos apenas quando o perfil
## da região pede baixa densidade — nos bairros densos o loteamento vai até o
## centro da quadra.
func _subdivide_block(rect: Rect2, kind: int, profile: Dictionary) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	var lot_w: float = maxf(7.0, float(profile["lot_width"]))
	var depth: float = float(profile.get("lot_depth", 16.0))
	var dense := _is_low_rise(kind) or kind == CityTypes.DistrictKind.COMMERCIAL \
		or kind == CityTypes.DistrictKind.CBD
	# Numa metrópole as quadras têm ~250 m: manter o tamanho de lote do mapa
	# compacto geraria centenas de lotes por quadra (e o teto de prédios
	# cortaria o preenchimento, deixando o resto da quadra vazio). Escalamos
	# o lote para caber ~6-8 lotes por lado, preservando a densidade real.
	var target_cols := 7
	var target_rows := 6 if dense else 5
	var cols := clampi(int(round(rect.size.x / lot_w)), 3, target_cols)
	var rows := clampi(int(round(rect.size.y / depth)), 3, target_rows)
	var col_w := rect.size.x / float(cols)
	var row_depth := rect.size.y / float(rows)
	for r in rows:
		for c in cols:
			# Em quadras pouco densas, pula o miolo (pátio interno).
			if not dense:
				var is_edge := r == 0 or r == rows - 1 or c == 0 or c == cols - 1
				if not is_edge and _rng.randf() < 0.55:
					continue
			var lot_rect := Rect2(
				Vector2(rect.position.x + c * col_w, rect.position.y + r * row_depth),
				Vector2(col_w, row_depth))
			# Fachada aponta para a via mais próxima.
			var center := lot_rect.get_center()
			var front := Vector2.ZERO
			var d_left := center.x - rect.position.x
			var d_right := rect.end.x - center.x
			var d_top := center.y - rect.position.y
			var d_bottom := rect.end.y - center.y
			var m := minf(minf(d_left, d_right), minf(d_top, d_bottom))
			if m == d_top:
				front = Vector2(0, -1)
			elif m == d_bottom:
				front = Vector2(0, 1)
			elif m == d_left:
				front = Vector2(-1, 0)
			else:
				front = Vector2(1, 0)
			lots.append({"rect": lot_rect, "front": front})
	return lots


func _is_low_rise(kind: int) -> bool:
	return kind == CityTypes.DistrictKind.RESIDENTIAL_LOW \
		or kind == CityTypes.DistrictKind.RESIDENTIAL_MID \
		or kind == CityTypes.DistrictKind.SUBURBAN \
		or kind == CityTypes.DistrictKind.EXPANSION


## Estilo arquitetônico da quadra, coerente com a região.
##
## É o que faz a cidade deixar de ser "caixas iguais": casas geminadas em
## bairro popular, sobrados, lojas de rua com toldo, igreja na praça,
## galpões no industrial e torres de escritório no centro.
func _pick_block_style(kind: int) -> String:
	match kind:
		CityTypes.DistrictKind.CBD:
			return "tower"
		CityTypes.DistrictKind.COMMERCIAL:
			return "shopfront" if _rng.randf() < 0.7 else "mixed"
		CityTypes.DistrictKind.RESIDENTIAL_LOW:
			return "terrace" if _rng.randf() < 0.6 else "house"
		CityTypes.DistrictKind.RESIDENTIAL_MID:
			return "house" if _rng.randf() < 0.5 else "mixed"
		CityTypes.DistrictKind.RESIDENTIAL_HIGH:
			return "apartment"
		CityTypes.DistrictKind.INDUSTRIAL:
			return "warehouse"
		CityTypes.DistrictKind.LEISURE:
			return "pavilion"
		_:
			return "house"


func _add_building(data: CityMapData, lot: Dictionary, kind: int, profile: Dictionary,
		setback: float, id: int, block_id: int, style: String = "generic") -> int:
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

	# Altitude do terreno no lote: a construção é apoiada no relevo local.
	var base_y := data.height_at(rect.get_center())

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
		"style": style,
		"base_y": base_y,
		"landmark": style == "church",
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