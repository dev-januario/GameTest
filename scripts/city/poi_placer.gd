extends RefCounted
class_name PoiPlacer
## Distribui os pontos de interesse (POIs) pela cidade.
##
## Duas famílias:
##  - BASEADOS EM PRÉDIO: lojas, serviços, bancos, hospitais etc. Escolhem um
##    prédio elegível ponderado pela afinidade da região (coerência bairro x
##    categoria) e nunca aglomeram na mesma quadra.
##  - FIXOS/GEOGRÁFICOS: praia, marina, doca, aeroporto, heliporto, estação de
##    metrô/trem, ponto de ônibus, parque, área de natação. São posicionados por
##    regra geográfica (orla, centro, parques) e não dependem de um prédio.
##
## Nesta etapa os POIs são APENAS marcadores: cada um tem id, nome, categoria,
## posição no mundo (Vector3) e posição no mapa (Vector2 normalizada 0..1),
## ícone (derivado da categoria) e região. Nada de comércio ou interior.

var _cfg: CityConfig
var _rng: RandomNumberGenerator


func place(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value + 777
	data.pois.clear()

	_place_building_pois(data)
	_place_fixed_pois(data)


# ---------------------------------------------------- Baseados em prédio ---

func _place_building_pois(data: CityMapData) -> void:
	# Índice por região: evita varrer milhares de prédios a cada tentativa.
	var district_by_block := {}
	for block in data.blocks:
		district_by_block[int(block["id"])] = int(block["district"])
	var by_district := {}
	for b in data.buildings:
		var dist_kind := int(district_by_block.get(int(b["block_id"]), -1))
		if not by_district.has(dist_kind):
			by_district[dist_kind] = []
		(by_district[dist_kind] as Array).append(b)

	for category in EstablishmentDefs.CATEGORIES:
		if EstablishmentDefs.is_fixed(category):
			continue
		var target := EstablishmentDefs.target(category, _cfg)
		var placed := 0
		var attempts := 0
		var used_blocks := {}
		var ranked: Array = []
		for kind in by_district.keys():
			var w := EstablishmentDefs.affinity(category, int(kind))
			if w > 0:
				ranked.append({"kind": int(kind), "weight": w, "list": by_district[kind]})
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["weight"]) > int(b["weight"]))
		if ranked.is_empty():
			continue
		var total_weight := 0
		for r in ranked:
			total_weight += int(r["weight"])
		while placed < target and attempts < target * 60:
			attempts += 1
			var pick_w := _rng.randi_range(1, maxi(1, total_weight))
			var chosen: Dictionary = ranked[0]
			var acc := 0
			for r in ranked:
				acc += int(r["weight"])
				if pick_w <= acc:
					chosen = r
					break
			var list: Array = chosen["list"]
			if list.is_empty():
				continue
			var building: Dictionary = list[_rng.randi_range(0, list.size() - 1)]
			if int(building.get("poi_id", -1)) >= 0:
				continue
			var block_id := int(building["block_id"])
			# Limita POIs por quadra para espalhar pela cidade inteira.
			if int(used_blocks.get(block_id, 0)) >= 1:
				continue
			var rect: Rect2 = building["rect"]
			var front: Vector2 = building["front"]
			var ground := rect.get_center() + front * (rect.size.length() * 0.22)
			_add_poi(data, category, placed, Vector3(ground.x, 0.0, ground.y),
				int(building["district"]), block_id, int(building["id"]))
			building["poi_id"] = data.pois.size() - 1
			building["kind"] = category
			used_blocks[block_id] = 1
			placed += 1


# ------------------------------------------------------- Fixos/geográficos -

func _place_fixed_pois(data: CityMapData) -> void:
	_place_coast_pois(data)
	_place_airport(data)
	_place_transit(data)
	_place_parks(data)


## POIs na orla: praias, lazer beira-mar, marina, doca e área de natação.
func _place_coast_pois(data: CityMapData) -> void:
	if data.coast.is_empty():
		return
	var beach: Rect2 = data.coast.get("beach_rect", Rect2())
	var sea: Rect2 = data.coast.get("sea_rect", Rect2())
	var side := String(data.coast.get("side", "east"))
	var along := beach.size.y if side == "east" or side == "west" else beach.size.x
	var base := beach.position.y if side == "east" or side == "west" else beach.position.x

	# Pontos ao longo da orla (fração do comprimento).
	var beach_slots := [0.22, 0.74]
	for i in beach_slots.size():
		var p := _coast_point(beach, side, float(beach_slots[i]), 0.45)
		_add_poi(data, "beach", i, p, CityTypes.DistrictKind.LEISURE, -1, -1)

	var leisure_slots := [0.14, 0.50, 0.86]
	for i in leisure_slots.size():
		var p := _coast_point(beach, side, float(leisure_slots[i]), 0.30)
		_add_poi(data, "waterfront_leisure", i, p, CityTypes.DistrictKind.LEISURE, -1, -1)

	# Área de testes de natação: bem dentro do mar, junto à praia.
	var swim := _coast_point(sea, side, 0.5, 0.06)
	_add_poi(data, "swim_test_area", 0, swim, CityTypes.DistrictKind.LEISURE, -1, -1)

	# Marinas: na borda do mar (junto à praia).
	var marina_slots := [0.36, 0.66]
	for i in marina_slots.size():
		var p := _coast_point(sea, side, float(marina_slots[i]), 0.03)
		_add_poi(data, "marina", i, p, CityTypes.DistrictKind.LEISURE, -1, -1)

	# Docas: dentro do mar, um pouco mais afastadas.
	var dock_slots := [0.10, 0.90]
	for i in dock_slots.size():
		var p := _coast_point(sea, side, float(dock_slots[i]), 0.10)
		_add_poi(data, "dock", i, p, CityTypes.DistrictKind.LEISURE, -1, -1)

	# Evita variável não usada (documenta a intenção de escala).
	if along <= 0.0 or base == 0.0:
		pass


## Ponto dentro de um retângulo (praia/mar), dado lado, fração ao longo e
## fração de profundidade (0 = borda interna, 1 = borda externa).
func _coast_point(rect: Rect2, side: String, along_frac: float, depth_frac: float) -> Vector3:
	match side:
		"west":
			return Vector3(
				lerpf(rect.position.x, rect.end.x, depth_frac), 0.0,
				lerpf(rect.position.y, rect.end.y, along_frac))
		"north":
			return Vector3(
				lerpf(rect.position.x, rect.end.x, along_frac), 0.0,
				lerpf(rect.position.y, rect.end.y, depth_frac))
		"south":
			return Vector3(
				lerpf(rect.position.x, rect.end.x, along_frac), 0.0,
				lerpf(rect.end.y, rect.position.y, depth_frac))
		_:
			return Vector3(
				lerpf(rect.end.x, rect.position.x, depth_frac), 0.0,
				lerpf(rect.position.y, rect.end.y, along_frac))


## Aeroporto: numa quadra grande de expansão, o mais longe possível da orla.
func _place_airport(data: CityMapData) -> void:
	var b := data.bounds()
	var land := WaterBuilder.new().land_rect(data)
	var best := Vector2(land.get_center())
	var best_d := -INF
	for block in data.blocks:
		var kind := int(block.get("district", 0))
		if kind != CityTypes.DistrictKind.EXPANSION and kind != CityTypes.DistrictKind.SUBURBAN:
			continue
		var r: Rect2 = block["rect"]
		var c := r.get_center()
		if data.is_water(c) or data.is_beach(c):
			continue
		var d := c.distance_to(land.get_center())
		if d > best_d:
			best_d = d
			best = c
	# Sem quadra de expansão adequada: canto de terra firme.
	if best_d == -INF:
		best = Vector2(b.position.x + b.size.x * 0.15, b.position.y + b.size.y * 0.15)
	_add_poi(data, "airport", 0, Vector3(best.x, 0.0, best.y),
		CityTypes.DistrictKind.EXPANSION, -1, -1)


## Transporte: metrô/trem (centro/comercial) e pontos de ônibus (grade de vias).
func _place_transit(data: CityMapData) -> void:
	# Estações de metrô em cruzamentos próximos do centro.
	var center := data.bounds().get_center()
	var candidates: Array = []
	for node in data.intersections:
		var pos: Vector2 = node["pos"]
		if data.is_water(pos):
			continue
		candidates.append({"pos": pos, "d": pos.distance_to(center)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))
	var subway_target := EstablishmentDefs.target("subway", _cfg)
	var subway_done := 0
	var used: Array[Vector2] = []
	for c in candidates:
		if subway_done >= subway_target:
			break
		var pos: Vector2 = c["pos"]
		var far_enough := true
		for u in used:
			if pos.distance_to(u) < 600.0:
				far_enough = false
				break
		if not far_enough:
			continue
		used.append(pos)
		_add_poi(data, "subway", subway_done, Vector3(pos.x, 0.0, pos.y),
			CityTypes.DistrictKind.CBD, -1, -1)
		subway_done += 1

	# Estação de trem: um pouco mais afastada do centro.
	var train_done := 0
	for c in candidates:
		if train_done >= EstablishmentDefs.target("train_station", _cfg):
			break
		var pos: Vector2 = c["pos"]
		if pos.distance_to(center) < 900.0:
			continue
		var far_enough := true
		for u in used:
			if pos.distance_to(u) < 700.0:
				far_enough = false
				break
		if not far_enough:
			continue
		used.append(pos)
		_add_poi(data, "train_station", train_done, Vector3(pos.x, 0.0, pos.y),
			CityTypes.DistrictKind.COMMERCIAL, -1, -1)
		train_done += 1

	# Pontos de ônibus espalhados pela malha (amostragem determinística).
	var bus_target := EstablishmentDefs.target("bus_stop", _cfg)
	var bus_done := 0
	var step := maxi(1, candidates.size() / maxi(1, bus_target))
	var i := 0
	while bus_done < bus_target and i < candidates.size():
		var pos: Vector2 = candidates[i]["pos"]
		_add_poi(data, "bus_stop", bus_done, Vector3(pos.x, 0.0, pos.y),
			CityTypes.DistrictKind.RESIDENTIAL_MID, -1, -1)
		bus_done += 1
		i += step


## Parques: sobre quadras marcadas como praça, espalhadas pela cidade.
func _place_parks(data: CityMapData) -> void:
	var park_target := EstablishmentDefs.target("park", _cfg)
	var parks: Array = []
	for block in data.blocks:
		if bool(block.get("park", false)):
			parks.append((block["rect"] as Rect2).get_center())
	if parks.is_empty():
		return
	parks.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x)
	var step := maxi(1, parks.size() / maxi(1, park_target))
	var done := 0
	var i := 0
	while done < park_target and i < parks.size():
		var c: Vector2 = parks[i]
		_add_poi(data, "park", done, Vector3(c.x, 0.0, c.y),
			CityTypes.DistrictKind.LEISURE, -1, -1)
		done += 1
		i += step


# ------------------------------------------------------------- Helper -----

func _add_poi(data: CityMapData, category: String, index: int, pos: Vector3,
		district: int, block_id: int, building_id: int) -> void:
	data.pois.append({
		"id": data.pois.size(),
		"category": category,
		"name": EstablishmentDefs.display_name(category, index),
		"pos": pos,
		"map_pos": _map_pos(data, pos),
		"district": district,
		"block_id": block_id,
		"building_id": building_id,
	})


## Posição normalizada no mapa (0..1 em X e Z) — usada pelo mapa completo.
func _map_pos(data: CityMapData, pos: Vector3) -> Vector2:
	var b := data.bounds()
	return Vector2(
		clampf((pos.x - b.position.x) / maxf(1.0, b.size.x), 0.0, 1.0),
		clampf((pos.z - b.position.y) / maxf(1.0, b.size.y), 0.0, 1.0))
