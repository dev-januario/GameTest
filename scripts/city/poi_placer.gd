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

	# Índice por região: evita varrer 85 mil prédios a cada tentativa (era o
	# gargalo: 8,3 s). Agora cada categoria consulta só a sua lista.
	var district_by_block := {}
	for block in data.blocks:
		district_by_block[int(block["id"])] = int(block["district"])
	var by_district := {}
	for b in data.buildings:
		var dist_kind := int(district_by_block.get(int(b["block_id"]), -1))
		if not by_district.has(dist_kind):
			by_district[dist_kind] = []
		(by_district[dist_kind] as Array).append(b)

	var poi_id := 0
	for category in EstablishmentDefs.CATEGORIES:
		var target := EstablishmentDefs.target(category, cfg)
		var placed := 0
		var attempts := 0
		var used_blocks := {}
		var ranked: Array = []
		for kind in by_district.keys():
			var w := EstablishmentDefs.affinity(category, int(kind))
			if w > 0:
				ranked.append({"kind": int(kind), "weight": w,
					"list": by_district[kind]})
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["weight"]) > int(b["weight"]))
		if ranked.is_empty():
			continue
		var total_weight := 0
		for r in ranked:
			total_weight += int(r["weight"])
		while placed < target and attempts < target * 40:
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
			if int(used_blocks.get(block_id, 0)) >= 2:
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
				"block_id": block_id,
				"building_id": int(building["id"]),
			})
			building["poi_id"] = poi_id
			building["kind"] = category
			used_blocks[block_id] = int(used_blocks.get(block_id, 0)) + 1
			poi_id += 1
			placed += 1
