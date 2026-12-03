extends RefCounted
class_name PoiRegistry
## Registro consultável dos pontos de interesse.
##
## Mantém os POIs em ordem estável e oferece consultas por categoria, por
## proximidade e por índice — usado pelo minimapa (marcadores), pelo GPS
## (destinos), pelo mapa completo (tecla M) e pela HUD.

var _pois: Array[Dictionary] = []
var _by_category: Dictionary = {}
var _data: CityMapData


func build(data: CityMapData) -> void:
	_data = data
	_pois.clear()
	_by_category.clear()
	for poi in data.pois:
		var entry := poi.duplicate()
		_pois.append(entry)
		var cat := String(entry["category"])
		if not _by_category.has(cat):
			_by_category[cat] = []
		(_by_category[cat] as Array).append(entry)


func all() -> Array[Dictionary]:
	return _pois


func count() -> int:
	return _pois.size()


func by_category(category: String) -> Array:
	return _by_category.get(category, [])


func get_poi(index: int) -> Dictionary:
	if index < 0 or index >= _pois.size():
		return {}
	return _pois[index]


## POIs nas proximidades de uma posição (usa o índice espacial do CityMapData).
func near(position: Vector3, radius: float, category: String = "") -> Array[Dictionary]:
	if _data != null:
		return _data.pois_near(position, radius, category)
	# Fallback sem índice (mapa pequeno ou dados não indexados).
	var out: Array[Dictionary] = []
	var r2 := radius * radius
	for poi in _pois:
		if category != "" and String(poi["category"]) != category:
			continue
		var p: Vector3 = poi["pos"]
		var dx := p.x - position.x
		var dz := p.z - position.z
		if dx * dx + dz * dz <= r2:
			out.append(poi)
	return out


## POI mais próximo de uma posição, opcionalmente filtrando por categoria.
func nearest(position: Vector3, category: String = "") -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for poi in _pois:
		if category != "" and String(poi["category"]) != category:
			continue
		var p: Vector3 = poi["pos"]
		var d := Vector2(p.x - position.x, p.z - position.z).length_squared()
		if d < best_d:
			best_d = d
			best = poi
	return best


## Lista de POIs ordenada por distância (útil para ciclar destinos).
func sorted_by_distance(position: Vector3, limit: int = 12) -> Array[Dictionary]:
	var copy := _pois.duplicate()
	copy.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		var da := Vector2(pa.x - position.x, pa.z - position.z).length_squared()
		var db := Vector2(pb.x - position.x, pb.z - position.z).length_squared()
		return da < db)
	var out: Array[Dictionary] = []
	for i in mini(limit, copy.size()):
		out.append(copy[i])
	return out


## Todos os POIs de uma categoria, ordenados por nome (para a legenda do mapa).
func categories_present() -> Array[String]:
	var cats: Array[String] = []
	for c in _by_category.keys():
		if not (_by_category[c] as Array).is_empty():
			cats.append(String(c))
	cats.sort()
	return cats


func label_for(poi: Dictionary) -> String:
	if poi.is_empty():
		return ""
	return "%s — %s" % [String(poi.get("name", "")),
		EstablishmentDefs.label(String(poi.get("category", "")))]
