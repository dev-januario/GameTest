extends RefCounted
class_name PoiPlacer
## Distribui os estabelecimentos comerciais pela cidade.
##
## Estratégia: enumera as construções elegíveis uma vez, pondera pela
## afinidade da região e pela área de fachada, e penaliza quadras que já
## receberam muitos POIs. Garante as metas do enunciado (12 postos, 5 a 8 nas
## demais categorias) sem aglomerar tudo no mesmo quarteirão.

var _cfg: CityConfig
var _rng: RandomNumberGenerator


func place(cfg: CityConfig, data: CityMapData) -> void:
	_cfg = cfg
	_rng = RandomNumberGenerator.new()
	_rng.seed = cfg.seed_value + 777
	data.pois.clear()

	var poi_id := 0
	for category in EstablishmentDefs.CATEGORIES:
		var target := EstablishmentDefs.target(category, cfg)
		var placed := 0
		var attempts := 0
		var used_blocks := {}
		var used_buildings := {}
		while placed < target and attempts < target * 80:
			attempts += 1
			var building := _pick_building(data, category, used_blocks, used_buildings)
			if building.is_empty():
				break
			var bid := int(building["id"])
			if int(building.get("poi_id", -1)) >= 0:
				continue
			var rect: Rect2 = building["rect"]
			var front: Vector2 = building["front"]
			var ground := rect.get_center() + front * (rect.size.length() * 0.22)
			data.pois.append({
				"id": poi_id,
				"category": category,
				"name": EstablishmentDefs.display_name(category, placed),
				"pos": Vector3(ground.x, 0.0, ground.y),
				"district": int(building["district"]),
				"block_id": int(building["block_id"]),
				"building_id": bid,
			})
			building["poi_id"] = poi_id
			building["kind"] = category
			var block_key := int(building["block_id"])
			used_blocks[block_key] = int(used_blocks.get(block_key, 0)) + 1
			used_buildings[bid] = true
			poi_id += 1
			placed += 1


func _pick_building(data: CityMapData, category: String, used_blocks: Dictionary,
		used_buildings: Dictionary) -> Dictionary:
	var district_by_block := {}
	for block in data.blocks:
		district_by_block[int(block["id"])] = int(block["district"])

	var best: Dictionary = {}
	var best_weight := -1.0
	for b in data.buildings:
		if int(b.get("poi_id", -1)) >= 0:
			continue
		if used_buildings.has(int(b["id"])):
			continue
		var block_id := int(b["block_id"])
		var district := int(district_by_block.get(block_id, CityTypes.DistrictKind.RESIDENTIAL_MID))
		var weight := float(EstablishmentDefs.affinity(category, district))
		if weight <= 0.0:
			continue
		weight -= float(used_blocks.get(block_id, 0)) * 2.5
		var rect: Rect2 = b["rect"]
		weight += clampf(rect.size.x * rect.size.y / 400.0, 0.0, 1.5)
		weight += _rng.randf() * 0.9
		if weight > best_weight:
			best_weight = weight
			best = b
	return best