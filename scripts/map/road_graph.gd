extends RefCounted
class_name RoadGraph
## Grafo viário direcionado, usado pelo GPS.
##
## Cada cruzamento é um nó; cada trecho de via entre dois cruzamentos é uma
## aresta. Vias de mão única geram aresta só no sentido permitido, então uma
## rota nunca "volta pela contramão". O custo é TEMPO (comprimento /
## velocidade de projeto), portanto o A* prefere avenidas e a rodovia mesmo
## quando o caminho geométrico é um pouco mais longo.
##
## Também expõe consultas de proximidade para transformar a posição do
## jogador e o POI de destino em nós do grafo.

## nós: Array[Vector2] (posição no plano XZ)
var nodes: Array[Vector2] = []
## arestas de saída: adjacency[i] = Array[{to: int, road: int, cost: float, len: float}]
var adjacency: Array[Array] = []
## arestas completas: {from, to, road, len, cost, class}
var edges: Array[Dictionary] = []
## arestas CONTRA a mão (vias de mão única percorridas no sentido proibido):
## mesma forma de `adjacency`, com "wrong": true. Só entram na busca de contramão.
var adjacency_ww: Array[Array] = []
## Sobe a cada mudança de disponibilidade de trecho (bloqueio/liberação).
var blocked_revision: int = 0
## Custo multiplicador de um trecho na contramão (a busca prefere o convencional).
const WRONG_WAY_PENALTY := 3.0

var _blocked: Dictionary = {}   # "via:sentido" -> true
var _data: CityMapData
## road_id -> [índices de nós sobre aquela via]
var _road_nodes: Dictionary = {}


func build(data: CityMapData) -> void:
	_data = data
	nodes.clear()
	adjacency.clear()
	adjacency_ww.clear()
	edges.clear()

	# Indexa os nós por via (evita varredura quadrática na construção).
	_road_nodes.clear()
	var road_by_id := {}
	for road in data.roads:
		road_by_id[int(road["id"])] = road
		_road_nodes[int(road["id"])] = []
	for i in data.intersections.size():
		var node_i: Dictionary = data.intersections[i]
		var npos: Vector2 = node_i["pos"]
		for road_id in node_i["roads"]:
			var rid := int(road_id)
			if not road_by_id.has(rid):
				continue
			var road_i: Dictionary = road_by_id[rid]
			var a_i: Vector2 = road_i["a"]
			var b_i: Vector2 = road_i["b"]
			var dir_i := (b_i - a_i).normalized()
			if absf((npos - a_i).cross(dir_i)) <= 0.8:
				(_road_nodes[rid] as Array).append(i)

	var index_by_pos := {}
	for node in data.intersections:
		var pos: Vector2 = node["pos"]
		index_by_pos[_key(pos)] = nodes.size()
		nodes.append(pos)
		adjacency.append([])
		adjacency_ww.append([])

	for node in data.intersections:
		var from_pos: Vector2 = node["pos"]
		var from_idx: int = index_by_pos[_key(from_pos)]
		for road_id in node["roads"]:
			var road := _road_by_id(int(road_id))
			if road.is_empty():
				continue
			# Encontra o cruzamento vizinho nesta mesma via.
			var to_idx := _neighbor_along(road, from_pos, index_by_pos)
			if to_idx < 0 or to_idx == from_idx:
				continue
			_add_edge(from_idx, to_idx, road)


func _key(pos: Vector2) -> String:
	return "%d_%d" % [roundi(pos.x * 10.0), roundi(pos.y * 10.0)]


func _road_by_id(id: int) -> Dictionary:
	for road in _data.roads:
		if int(road["id"]) == id:
			return road
	return {}


## Procura, ao longo da via, o cruzamento mais próximo na direção de b.
func _neighbor_along(road: Dictionary, from_pos: Vector2, index_by_pos: Dictionary) -> int:
	# Índice pré-computado por via (era O(nós²) e custava 6 s).
	var nodes_on_road: Array = _road_nodes.get(int(road["id"]), [])
	var dir := ((road["b"] as Vector2) - (road["a"] as Vector2)).normalized()
	var best := -1
	var best_dist := INF
	for node_idx in nodes_on_road:
		var pos: Vector2 = nodes[int(node_idx)]
		if pos.distance_to(from_pos) < 0.5:
			continue
		var along := (pos - from_pos).dot(dir)
		if along <= 0.5:
			continue
		if along < best_dist:
			best_dist = along
			best = int(node_idx)
	return best


func _add_edge(from_idx: int, to_idx: int, road: Dictionary) -> void:
	var a: Vector2 = nodes[from_idx]
	var b: Vector2 = nodes[to_idx]
	var length := a.distance_to(b)
	var cls := int(road["class"])
	var speed := CityTypes.road_speed(cls)
	var cost := length / maxf(1.0, speed)
	var one_way := bool(road.get("one_way", false))
	var dir: Vector2 = road.get("dir", Vector2.ZERO)

	# Direção permitida (para vias de mão única, respeita o sentido).
	var allowed_forward := true
	var allowed_backward := true
	if one_way:
		var travel := (b - a).normalized()
		var dot := travel.dot(dir)
		allowed_forward = dot >= -0.01
		allowed_backward = dot <= 0.01

	if allowed_forward:
		_register(from_idx, to_idx, road, length, cost, cls)
	else:
		_register(from_idx, to_idx, road, length, cost, cls, true)
	if allowed_backward:
		_register(to_idx, from_idx, road, length, cost, cls)
	else:
		_register(to_idx, from_idx, road, length, cost, cls, true)


func _register(from_idx: int, to_idx: int, road: Dictionary, length: float,
		cost: float, cls: int, wrong: bool = false) -> void:
	var forward := ((road["b"] as Vector2) - (road["a"] as Vector2)).dot(
		nodes[to_idx] - nodes[from_idx]) >= 0.0
	var entry := {
		"to": to_idx,
		"road": int(road["id"]),
		"cost": cost,
		"len": length,
		"dir": 1 if forward else -1,
		"wrong": wrong,
	}
	if wrong:
		adjacency_ww[from_idx].append(entry)
		return
	edges.append({
		"from": from_idx,
		"to": to_idx,
		"road": int(road["id"]),
		"len": length,
		"cost": cost,
		"class": cls,
	})
	adjacency[from_idx].append(entry)


## Bloqueia (ou libera) um trecho: `dir_sign` = +1 só a→b, -1 só b→a, 0 os dois.
func set_road_blocked(road_id: int, blocked: bool, dir_sign: int = 0) -> void:
	var signs: Array = [1, -1] if dir_sign == 0 else [dir_sign]
	for sgn in signs:
		var key := "%d:%d" % [road_id, int(sgn)]
		if blocked:
			_blocked[key] = true
		else:
			_blocked.erase(key)
	blocked_revision += 1


func is_blocked(road_id: int, dir_sign: int) -> bool:
	return _blocked.has("%d:%d" % [road_id, dir_sign])


func map_data() -> CityMapData:
	return _data


## Ir de `from` a `to` ao longo da via é CONTRA a mão (via de mão única)?
func leg_is_wrong(road_id: int, from: Vector2, to: Vector2) -> bool:
	if _data == null or road_id < 0:
		return false
	var road := _road_by_id(road_id)
	if road.is_empty() or not bool(road.get("one_way", false)):
		return false
	var dir: Vector2 = road.get("dir", Vector2.ZERO)
	return (to - from).dot(dir) < -0.01


## O trecho from→to da via está bloqueado nesse sentido?
func is_leg_blocked(road_id: int, from: Vector2, to: Vector2) -> bool:
	if _blocked.is_empty() or road_id < 0 or _data == null or from.distance_to(to) < 0.01:
		return false
	var road := _road_by_id(road_id)
	if road.is_empty():
		return false
	var fwd := ((road["b"] as Vector2) - (road["a"] as Vector2)).dot(to - from) >= 0.0
	return is_blocked(road_id, 1 if fwd else -1)


# ------------------------------------------------------------ Consultas -----

## Nó mais próximo de um ponto do plano (busca linear; o grafo tem poucos nós).
func nearest_node(point: Vector2) -> int:
	var best := -1
	var best_dist := INF
	for i in nodes.size():
		var d := nodes[i].distance_squared_to(point)
		if d < best_dist:
			best_dist = d
			best = i
	return best


func node_position(index: int) -> Vector2:
	if index < 0 or index >= nodes.size():
		return Vector2.ZERO
	return nodes[index]


## A* com heurística de distância/velocidade máxima (admissível).
## Devolve {"found": bool, "path": Array[int], "cost": float}.
##
## `allow_wrong_way` liga as arestas contra a mão (custo × WRONG_WAY_PENALTY);
## trechos bloqueados nunca são usados. O resultado inclui "hops": uma entrada
## {from, to, road, wrong} por aresta do caminho.
func find_path(start_idx: int, goal_idx: int, allow_wrong_way: bool = false) -> Dictionary:
	if start_idx < 0 or goal_idx < 0 or nodes.is_empty():
		return {"found": false, "path": [], "cost": INF, "hops": []}
	if start_idx == goal_idx:
		return {"found": true, "path": [start_idx], "cost": 0.0, "hops": []}
	var came_edge := {}

	var count := nodes.size()
	var open := [start_idx]
	var came_from := {}
	var g_score := {}
	g_score[start_idx] = 0.0
	var f_score := {}
	f_score[start_idx] = _heuristic(start_idx, goal_idx)
	var closed := {}

	while not open.is_empty():
		# Extrai o nó com menor f (lista pequena: busca linear é suficiente).
		var best_i := 0
		var best_f := INF
		for i in open.size():
			var f := float(f_score.get(open[i], INF))
			if f < best_f:
				best_f = f
				best_i = i
		var current: int = open[best_i]
		if current == goal_idx:
			var path := _reconstruct(came_from, current)
			var hops: Array = []
			for i in range(1, path.size()):
				var e: Dictionary = came_edge[path[i]]
				hops.append({"from": path[i - 1], "to": path[i], "road": int(e["road"]),
					"wrong": bool(e["wrong"])})
			return {"found": true, "path": path, "hops": hops,
				"cost": float(g_score.get(current, INF))}
		open.remove_at(best_i)
		closed[current] = true

		var out_edges: Array = adjacency[current]
		if allow_wrong_way and not adjacency_ww[current].is_empty():
			out_edges = out_edges + adjacency_ww[current]
		for edge in out_edges:
			var neighbor := int(edge["to"])
			if closed.has(neighbor):
				continue
			if not _blocked.is_empty() and is_blocked(int(edge["road"]), int(edge["dir"])):
				continue
			var step := float(edge["cost"])
			if bool(edge["wrong"]):
				step *= WRONG_WAY_PENALTY
			var tentative := float(g_score.get(current, INF)) + step
			if tentative < float(g_score.get(neighbor, INF)):
				came_edge[neighbor] = edge
				came_from[neighbor] = current
				g_score[neighbor] = tentative
				f_score[neighbor] = tentative + _heuristic(neighbor, goal_idx)
				if not open.has(neighbor):
					open.append(neighbor)
	return {"found": false, "path": [], "cost": INF, "hops": []}


func _heuristic(a: int, b: int) -> float:
	# Velocidade máxima do mapa => heurística nunca superestima o custo real.
	var dist := nodes[a].distance_to(nodes[b])
	return dist / CityTypes.road_speed(CityTypes.RoadClass.HIGHWAY)


func _reconstruct(came_from: Dictionary, current: int) -> Array[int]:
	var path: Array[int] = [current]
	while came_from.has(current):
		current = int(came_from[current])
		path.push_front(current)
	return path


## Via (id) da aresta from → to, ou -1 se não houver aresta direta.
func road_between(from_idx: int, to_idx: int) -> int:
	if from_idx < 0 or from_idx >= adjacency.size():
		return -1
	for e in adjacency[from_idx]:
		if int(e["to"]) == to_idx:
			return int(e["road"])
	return -1


## Via (id) cujo eixo passa mais perto do ponto, ou -1 sem vias.
func nearest_road(point: Vector2) -> int:
	if _data == null:
		return -1
	var best := -1
	var best_d := INF
	for road in _data.roads:
		var q := Geometry2D.get_closest_point_to_segment(point, road["a"], road["b"])
		var d := q.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = int(road["id"])
	return best


## Dados da via (dicionário de CityMapData.roads; vazio se não existir).
func road_data(id: int) -> Dictionary:
	if _data == null or id < 0:
		return {}
	return _road_by_id(id)


## Índices dos nós (cruzamentos) que ficam sobre a via.
func nodes_on_road(id: int) -> Array:
	return _road_nodes.get(id, [])


## Nome da via (vazio se não houver).
func road_name(id: int) -> String:
	if _data == null or id < 0:
		return ""
	return String(_road_by_id(id).get("name", ""))


## Converte um caminho de nós em pontos de rota para desenho (XZ).
## Aceita Array sem tipo porque o resultado do A* é um Array genérico.
func path_points(path: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for idx in path:
		points.append(nodes[int(idx)])
	return points


## Comprimento total de um caminho de nós (m).
func path_length(path: Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += nodes[int(path[i - 1])].distance_to(nodes[int(path[i])])
	return total


func is_physically_connected() -> bool:
	# Conectividade FÍSICA: ignora o sentido das vias e verifica se todos os
	# nós formam um único componente (nenhum cruzamento isolado).
	if nodes.is_empty():
		return false
	var undirected := _undirected_adjacency()
	var visited := {}
	var stack: Array[int] = [0]
	visited[0] = true
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		for nxt in undirected[cur]:
			if not visited.has(int(nxt)):
				visited[int(nxt)] = true
				stack.append(int(nxt))
	return visited.size() == nodes.size()


## Conectividade DIRIGIDA: todo nó deve ser alcançável a partir do centro.
## Detecta becos sem saída causados por ruas de mão única mal encadeadas.
func is_strongly_reachable() -> bool:
	if nodes.is_empty():
		return false
	var start := nearest_node(Vector2.ZERO)
	var visited := {start: true}
	var stack: Array[int] = [start]
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		for edge in adjacency[cur]:
			var nxt := int(edge["to"])
			if not visited.has(nxt):
				visited[nxt] = true
				stack.append(nxt)
	return visited.size() == nodes.size()


func _undirected_adjacency() -> Array[Array]:
	var undirected: Array[Array] = []
	undirected.resize(nodes.size())
	for i in nodes.size():
		undirected[i] = []
	for i in adjacency.size():
		for edge in adjacency[i]:
			var to := int(edge["to"])
			undirected[i].append(to)
			undirected[to].append(i)
	return undirected


func orphan_nodes() -> Array[int]:
	# Nós sem nenhuma aresta de entrada nem de saída.
	var has_edge := {}
	for i in adjacency.size():
		if not adjacency[i].is_empty():
			has_edge[i] = true
		for e in adjacency[i]:
			has_edge[int(e["to"])] = true
	var orphans: Array[int] = []
	for i in nodes.size():
		if not has_edge.has(i):
			orphans.append(i)
	return orphans