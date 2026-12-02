extends RefCounted
class_name GpsRouter
## Calcula a rota até um destino usando a malha viária real.
##
## A rota nunca é uma linha reta: a posição atual e o destino são projetados
## nos cruzamentos mais próximos, o caminho é resolvido com A* no grafo
## DIRECIONADO (respeitando mão única) e depois os trechos até a porta do
## estabelecimento são acrescentados.

## Rota atual: {active, target_name, target_pos, points: PackedVector2Array,
##              distance_m, cost}
var route: Dictionary = {"active": false}

var _graph: RoadGraph


func setup(graph: RoadGraph) -> void:
	_graph = graph


## Define um destino a partir da posição do jogador.
func set_destination(from_position: Vector3, target: Dictionary) -> Dictionary:
	if _graph == null or target.is_empty():
		return {"active": false}
	var target_pos: Vector3 = target["pos"]
	var start_idx := _graph.nearest_node(Vector2(from_position.x, from_position.z))
	var goal_idx := _graph.nearest_node(Vector2(target_pos.x, target_pos.z))
	var result := _graph.find_path(start_idx, goal_idx)
	if not bool(result["found"]):
		return {"active": false}

	var path: Array = result["path"]
	var points := PackedVector2Array()
	# Ponto de partida real (posição do jogador) até o primeiro cruzamento.
	points.append(Vector2(from_position.x, from_position.z))
	for idx in path:
		points.append(_graph.node_position(int(idx)))
	# Último trecho: do cruzamento até a porta do estabelecimento.
	points.append(Vector2(target_pos.x, target_pos.z))

	route = {
		"active": true,
		"target_name": String(target.get("name", "")),
		"target_category": String(target.get("category", "")),
		"target_pos": target_pos,
		"points": points,
		"distance_m": _polyline_length(points),
		"road_distance_m": _graph.path_length(path),
		"cost": float(result["cost"]),
		"nodes": path.size(),
	}
	return route


func clear() -> void:
	route = {"active": false}


func is_active() -> bool:
	return bool(route.get("active", false))


## Distância restante a partir de uma posição, seguindo a rota.
func remaining_distance(from_position: Vector3) -> float:
	if not is_active():
		return 0.0
	var points: PackedVector2Array = route["points"]
	var from := Vector2(from_position.x, from_position.z)
	var best_i := 0
	var best_d := INF
	for i in points.size():
		var d := points[i].distance_squared_to(from)
		if d < best_d:
			best_d = d
			best_i = i
	var total := from.distance_to(points[best_i])
	for i in range(best_i + 1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


## Instrução de navegação simples: direção a tomar no próximo cruzamento.
func next_instruction(from_position: Vector3) -> String:
	if not is_active():
		return ""
	var points: PackedVector2Array = route["points"]
	if points.size() < 2:
		return "Siga em frente"
	var from := Vector2(from_position.x, from_position.z)
	var best_i := 0
	var best_d := INF
	for i in points.size():
		var d := points[i].distance_squared_to(from)
		if d < best_d:
			best_d = d
			best_i = i
	var next_i := mini(best_i + 1, points.size() - 1)
	if next_i == best_i:
		return "Você chegou"
	var heading := (points[next_i] - from).normalized()
	var ahead := (points[mini(next_i + 1, points.size() - 1)] - points[next_i]).normalized()
	if ahead.length_squared() < 0.01:
		return "Siga até o destino"
	var turn := heading.cross(ahead)
	if turn > 0.30:
		return "Vire à esquerda"
	if turn < -0.30:
		return "Vire à direita"
	return "Siga em frente"


func _polyline_length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total