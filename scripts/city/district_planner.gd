extends RefCounted
class_name DistrictPlanner
## Atribui uma região a cada quadra.
##
## A distância é normalizada por eixo (mapa retangular), então as regiões
## acompanham a forma do mapa em vez de virar um círculo deformado. A orla
## ganha bairros de alto padrão e lazer (frente-mar), e o miolo concentra o
## centro financeiro.

var _cfg: CityConfig
var _rng: RandomNumberGenerator
var _land: Rect2


func plan(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value + 991
	_land = WaterBuilder.new().land_rect(data)

	var center := _land.get_center()
	var half := _land.size * 0.5
	for block in data.blocks:
		var rect: Rect2 = block["rect"]
		var bcenter := rect.get_center()
		# Distância normalizada por eixo (0 = centro, 1 = borda da terra).
		var nx := absf(bcenter.x - center.x) / maxf(1.0, half.x)
		var nz := absf(bcenter.y - center.y) / maxf(1.0, half.y)
		var d := clampf(maxf(nx, nz) * 0.75 + minf(nx, nz) * 0.25, 0.0, 1.0)
		d = clampf(d + _rng.randf_range(-0.06, 0.06), 0.0, 1.0)
		block["district"] = _kind_for_distance(d, rect, data)

	_assign_special_blocks(data)
	_apply_viaduct_zone(data)
	# Por ÚLTIMO: garante os 9 tipos. Precisa rodar DEPOIS da conversão de
	# quadras em praça e da zona do viaduto, senão essas etapas apagam a única
	# quadra de um tipo raro (era o caso de Centro e Subúrbio no mapa pequeno).
	_ensure_all_kinds_present(data)
	_build_regions(data)


func _kind_for_distance(d: float, rect: Rect2, data: CityMapData) -> int:
	# Frente-mar: alto padrão e lazer dominam a orla.
	if not data.coast.is_empty():
		var beach: Rect2 = data.coast.get("beach_rect", Rect2())
		var dist_to_coast := _distance_to_rect(rect, beach)
		if dist_to_coast < 70.0:
			return CityTypes.DistrictKind.RESIDENTIAL_HIGH if _rng.randf() < 0.62 \
				else CityTypes.DistrictKind.LEISURE

	if d < 0.10:
		return CityTypes.DistrictKind.CBD
	if d < 0.22:
		return CityTypes.DistrictKind.COMMERCIAL if _rng.randf() < 0.55 \
			else CityTypes.DistrictKind.RESIDENTIAL_HIGH
	if d < 0.42:
		return CityTypes.DistrictKind.RESIDENTIAL_HIGH if _rng.randf() < 0.28 \
			else CityTypes.DistrictKind.RESIDENTIAL_MID
	if d < 0.62:
		return CityTypes.DistrictKind.RESIDENTIAL_MID
	if d < 0.78:
		return CityTypes.DistrictKind.RESIDENTIAL_LOW
	if d < 0.87:
		return CityTypes.DistrictKind.INDUSTRIAL
	if d < 0.95:
		return CityTypes.DistrictKind.SUBURBAN
	return CityTypes.DistrictKind.EXPANSION


func _distance_to_rect(rect: Rect2, other: Rect2) -> float:
	var dx := maxf(0.0, maxf(other.position.x - rect.end.x, rect.position.x - other.end.x))
	var dz := maxf(0.0, maxf(other.position.y - rect.end.y, rect.position.y - other.end.y))
	return Vector2(dx, dz).length()


func _ensure_all_kinds_present(data: CityMapData) -> void:
	var wanted: Array[int] = [
		CityTypes.DistrictKind.CBD,
		CityTypes.DistrictKind.COMMERCIAL,
		CityTypes.DistrictKind.RESIDENTIAL_HIGH,
		CityTypes.DistrictKind.RESIDENTIAL_MID,
		CityTypes.DistrictKind.RESIDENTIAL_LOW,
		CityTypes.DistrictKind.INDUSTRIAL,
		CityTypes.DistrictKind.LEISURE,
		CityTypes.DistrictKind.SUBURBAN,
		CityTypes.DistrictKind.EXPANSION,
	]
	var present := data.district_histogram()
	var center := _land.get_center()
	var half := _land.size * 0.5
	for kind in wanted:
		if int(present.get(kind, 0)) > 0:
			continue
		var best := -1
		var best_score := INF
		var ideal := _ideal_distance(kind)
		for i in data.blocks.size():
			var block: Dictionary = data.blocks[i]
			if block.get("park", false):
				continue
			# Não roubar a quadra de um tipo que já está no limite: converter a
			# única quadra de outro tipo raro só trocaria uma ausência por outra.
			if int(present.get(int(block["district"]), 0)) <= 1:
				continue
			var bcenter: Vector2 = (block["rect"] as Rect2).get_center()
			var nx := absf(bcenter.x - center.x) / maxf(1.0, half.x)
			var nz := absf(bcenter.y - center.y) / maxf(1.0, half.y)
			var d := maxf(nx, nz) * 0.75 + minf(nx, nz) * 0.25
			var score := absf(d - ideal)
			if score < best_score:
				best_score = score
				best = i
		if best >= 0:
			data.blocks[best]["district"] = kind
			present[kind] = 1


func _ideal_distance(kind: int) -> float:
	match kind:
		CityTypes.DistrictKind.CBD: return 0.05
		CityTypes.DistrictKind.COMMERCIAL: return 0.18
		CityTypes.DistrictKind.RESIDENTIAL_HIGH: return 0.30
		CityTypes.DistrictKind.RESIDENTIAL_MID: return 0.50
		CityTypes.DistrictKind.RESIDENTIAL_LOW: return 0.68
		CityTypes.DistrictKind.INDUSTRIAL: return 0.80
		CityTypes.DistrictKind.SUBURBAN: return 0.90
		CityTypes.DistrictKind.EXPANSION: return 0.97
		_: return 0.45


func _assign_special_blocks(data: CityMapData) -> void:
	var leisure_blocks := 0
	for block in data.blocks:
		if block.get("park", false):
			continue
		var rect: Rect2 = block["rect"]
		if rect.get_area() > 1400.0 and _rng.randf() < 0.30:
			block["park"] = true
			block["park_kind"] = "park"
		elif _rng.randf() < 0.10:
			block["parking"] = true
		elif int(block["district"]) == CityTypes.DistrictKind.LEISURE:
			block["park_kind"] = "plaza"
			leisure_blocks += 1
	while leisure_blocks < 4 and data.blocks.size() > 0:
		var idx := _rng.randi_range(0, data.blocks.size() - 1)
		var b: Dictionary = data.blocks[idx]
		# Não converte em lazer a única quadra de um tipo raro.
		var kind := int(b["district"])
		if kind == CityTypes.DistrictKind.INDUSTRIAL \
				or kind == CityTypes.DistrictKind.CBD:
			continue
		if not b.get("park", false) and not b.get("parking", false):
			b["park"] = true
			b["park_kind"] = "plaza"
			b["district"] = CityTypes.DistrictKind.LEISURE
			leisure_blocks += 1


func _apply_viaduct_zone(data: CityMapData) -> void:
	if data.viaduct_park_zone.size == Vector2.ZERO:
		return
	for block in data.blocks:
		if int(block["district"]) == CityTypes.DistrictKind.CBD:
			continue
		if (block["rect"] as Rect2).intersects(data.viaduct_park_zone):
			block["park"] = true


func _build_regions(data: CityMapData) -> void:
	data.regions.clear()
	var by_kind := {}
	for block in data.blocks:
		var kind := int(block["district"])
		var rect: Rect2 = block["rect"]
		if not by_kind.has(kind):
			by_kind[kind] = rect
		else:
			by_kind[kind] = (by_kind[kind] as Rect2).merge(rect)
	var id := 0
	for kind in by_kind:
		data.regions.append({
			"id": id,
			"kind": kind,
			"rect": by_kind[kind],
			"name": CityTypes.district_label(kind),
		})
		id += 1