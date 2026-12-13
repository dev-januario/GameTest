extends RefCounted
class_name GpsRouter
## Calcula a rota até um destino usando a malha viária real.
##
## A rota nunca é uma linha reta: a posição atual e o destino são projetados
## nos cruzamentos mais próximos, o caminho é resolvido com A* no grafo
## DIRECIONADO (respeitando mão única) e depois os trechos até a porta do
## estabelecimento são acrescentados.

## Rota atual: {active, target_name, target_pos, points: PackedVector2Array,
##              segment_roads: PackedInt32Array (via de cada trecho),
##              distance_m, cost}
var route: Dictionary = {"active": false}
## Sobe a cada rota nova ou limpa (consumidores reconstroem o desenho só então).
var revision: int = 0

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

	# Via de cada trecho: arestas do grafo no meio; o primeiro trecho (jogador →
	# cruzamento) e o último (cruzamento → porta) usam a via mais próxima.
	var segment_roads := PackedInt32Array()
	for i in range(points.size() - 1):
		var rid := -1
		if i >= 1 and i <= path.size() - 1:
			rid = _graph.road_between(int(path[i - 1]), int(path[i]))
		if rid < 0:
			rid = _graph.nearest_road((points[i] + points[i + 1]) * 0.5)
		segment_roads.append(rid)

	revision += 1
	route = {
		"active": true,
		"segment_roads": segment_roads,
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
	revision += 1
	route = {"active": false}


func is_active() -> bool:
	return bool(route.get("active", false))


## Ponto da rota mais próximo de `from` (projeção nos trechos):
## {"index": trecho k (de points[k] a points[k+1]), "point": Vector2}.
func closest_on_route(from: Vector2) -> Dictionary:
	if not is_active():
		return {"index": 0, "point": from}
	var points: PackedVector2Array = route["points"]
	if points.size() < 2:
		return {"index": 0, "point": points[0] if points.size() == 1 else from}
	var best_k := 0
	var best_q := points[0]
	var best_d := INF
	for k in range(points.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(from, points[k], points[k + 1])
		var d := q.distance_squared_to(from)
		if d < best_d - 0.0001:
			best_d = d
			best_k = k
			best_q = q
	return {"index": best_k, "point": best_q}


## Distância restante a partir de uma posição, seguindo a rota (da projeção do
## jogador no trecho atual até o destino).
func remaining_distance(from_position: Vector3) -> float:
	if not is_active():
		return 0.0
	var points: PackedVector2Array = route["points"]
	if points.size() < 2:
		return 0.0
	var c := closest_on_route(Vector2(from_position.x, from_position.z))
	var k := int(c["index"])
	var total := (c["point"] as Vector2).distance_to(points[k + 1])
	for i in range(k + 2, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


## Parte da rota ainda à frente: [projeção do jogador, points[k+1], ...].
func points_ahead(from_position: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not is_active():
		return out
	var points: PackedVector2Array = route["points"]
	if points.size() < 2:
		return points
	var c := closest_on_route(Vector2(from_position.x, from_position.z))
	var k := int(c["index"])
	out.append(c["point"])
	for i in range(k + 1, points.size()):
		out.append(points[i])
	return out


## Ruas à frente na rota, agrupando trechos consecutivos de mesmo nome:
## [{"name": String, "points": PackedVector2Array}], a primeira é a rua atual.
## Devolve no máximo `count` ruas (trechos sem nome são pulados).
func road_runs_ahead(from_position: Vector3, count: int = 2) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	if not is_active() or _graph == null:
		return runs
	var points: PackedVector2Array = route["points"]
	var seg_roads: PackedInt32Array = route.get("segment_roads", PackedInt32Array())
	if points.size() < 2 or seg_roads.size() != points.size() - 1:
		return runs
	var c := closest_on_route(Vector2(from_position.x, from_position.z))
	var k := int(c["index"])
	var start: Vector2 = c["point"]
	for i in range(k, seg_roads.size()):
		var road_name := _graph.road_name(seg_roads[i])
		var a := start if i == k else points[i]
		if road_name == "":
			continue
		if not runs.is_empty() and String(runs[-1]["name"]) == road_name:
			var pts: PackedVector2Array = runs[-1]["points"]
			pts.append(points[i + 1])
			runs[-1]["points"] = pts
			continue
		if runs.size() >= count:
			break
		runs.append({"name": road_name, "points": PackedVector2Array([a, points[i + 1]])})
	return runs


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