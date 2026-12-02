extends RefCounted
class_name PoiRegistry
## Registro consultável dos pontos de interesse.
##
## Mantém os POIs em ordem estável e oferece consultas por categoria, por
## proximidade e por índice — usado pelo minimapa (marcadores), pelo GPS
## (destinos) e pela HUD.

var _pois: Array[Dictionary] = []
var _by_category: Dictionary = {}


func build(data: CityMapData) -> void:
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


func label_for(poi: Dictionary) -> String:
	if poi.is_empty():
		return ""
	return "%s — %s" % [String(poi.get("name", "")),
		EstablishmentDefs.label(String(poi.get("category", "")))]