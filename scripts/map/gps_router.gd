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
##              legs: [{road, from, to, wrong}] (trechos sobre o eixo),
##              segment_wrong: PackedByteArray, wrong_way: bool, start, end_pos,
##              distance_m, cost}
var route: Dictionary = {"active": false}
## Sobe a cada rota nova ou limpa (consumidores reconstroem o desenho só então).
var revision: int = 0
## Distância (m) do jogador até a rota a partir da qual ela é recalculada.
const REROUTE_DISTANCE := 20.0

var _target: Dictionary = {}

var _graph: RoadGraph
var _lanes: RoadLanes
## Linha da rota (faixas) em cache: só é refeita quando `revision` muda.
var _line: Dictionary = {}
var _line_revision: int = -1
var _blocked_seen: int = 0
## Contadores (testes e medição): rotas calculadas e linhas montadas.
var route_computes: int = 0
var line_builds: int = 0


func setup(graph: RoadGraph) -> void:
	_graph = graph
	_lanes = RoadLanes.new()
	_lanes.setup(graph.map_data() if graph != null else null)
	_line = {}
	_line_revision = -1


## Define um destino a partir da posição do jogador.
##
## A rota parte do PONTO DO JOGADOR NA VIA (projeção no eixo da via mais
## próxima) e segue para o cruzamento, de um lado ou do outro, que chega antes
## ao destino — nunca primeiro na direção contrária.
func set_destination(from_position: Vector3, target: Dictionary) -> Dictionary:
	if _graph == null or target.is_empty():
		return {"active": false}
	_target = target
	route_computes += 1
	var result := _compute_route(from_position, target)
	if not bool(result.get("active", false)):
		return result
	revision += 1
	route = result
	if _graph != null:
		_blocked_seen = _graph.blocked_revision
	return route


## Velocidade média a pé (m/s) usada nas estimativas de tempo.
const WALK_SPEED := 1.4
## Chegada: a menos disto (m) do ponto do destino (fim da rota desenhada), o
## destino é considerado alcançado (change `restyle-map-gta-dark`).
const ARRIVAL_RADIUS_M := 6.0


## Consulta SEM efeito: distância, tempo a pé e via da rota até `target`, sem
## ativar nem alterar `route`. {"found", "distance_m", "walk_seconds", "via"}.
func preview(from_position: Vector3, target: Dictionary) -> Dictionary:
	var out := {"found": false, "distance_m": 0.0, "walk_seconds": 0.0, "via": ""}
	if _graph == null or target.is_empty():
		return out
	var r := _compute_route(from_position, target)
	if not bool(r.get("active", false)):
		return out
	var dist := float(r["distance_m"])
	out["found"] = true
	out["distance_m"] = dist
	out["walk_seconds"] = dist / WALK_SPEED
	out["via"] = _route_via(r)
	return out


## Nome da via pela qual a rota segue: a via do trecho mais longo.
func _route_via(r: Dictionary) -> String:
	var points: PackedVector2Array = r["points"]
	var seg_roads: PackedInt32Array = r.get("segment_roads", PackedInt32Array())
	var best := ""
	var best_len := -1.0
	for i in seg_roads.size():
		var rid := seg_roads[i]
		if rid < 0 or i + 1 >= points.size():
			continue
		var l := points[i].distance_to(points[i + 1])
		var n := _graph.road_name(rid)
		if l > best_len and n != "":
			best_len = l
			best = n
	return best


## Nome da via mais próxima de um ponto do plano ("" se não houver).
func nearest_road_name(point: Vector2) -> String:
	if _graph == null:
		return ""
	return _graph.road_name(_graph.nearest_road(point))


## Camada D: busca em duas fases. Primeiro só o sentido convencional; se não
## houver caminho (mão única, trecho bloqueado), refaz permitindo a contramão
## com penalidade. A rota sai como PERNAS sobre o eixo das vias; a linha
## desenhada (faixas) é montada por `RouteLine`.
func _compute_route(from_position: Vector3, target: Dictionary) -> Dictionary:
	var target_pos: Vector3 = target["pos"]
	var start := Vector2(from_position.x, from_position.z)
	var door := Vector2(target_pos.x, target_pos.z)
	var free := bool(target.get("free", false))
	var goal_rid := _owner_road(door)
	var foot := door
	if goal_rid >= 0:
		var groad := _graph.road_data(goal_rid)
		foot = Geometry2D.get_closest_point_to_segment(door, groad["a"], groad["b"])
	var start_rid := _owner_road(start)
	var proj := start
	if start_rid >= 0:
		var sroad := _graph.road_data(start_rid)
		proj = Geometry2D.get_closest_point_to_segment(start, sroad["a"], sroad["b"])

	var found: Dictionary = {}
	for allow_wrong in [false, true]:
		found = _search(proj, start_rid, foot, goal_rid, allow_wrong)
		if not found.is_empty():
			break
	if found.is_empty():
		return {"active": false}

	var legs: Array = found["legs"]
	var points := PackedVector2Array()
	var segment_roads := PackedInt32Array()
	var segment_wrong := PackedByteArray()
	var any_wrong := false
	points.append(legs[0]["from"])
	for leg in legs:
		points.append(leg["to"])
		segment_roads.append(int(leg["road"]))
		segment_wrong.append(1 if bool(leg["wrong"]) else 0)
		any_wrong = any_wrong or bool(leg["wrong"])
	var last_to: Vector2 = legs[-1]["to"]
	if not free and door.distance_to(last_to) > 0.5:
		points.append(door)
		segment_roads.append(int(legs[-1]["road"]))
		segment_wrong.append(0)
	elif free:
		door = last_to

	return {
		"active": true,
		"legs": legs,
		"segment_roads": segment_roads,
		"segment_wrong": segment_wrong,
		"wrong_way": any_wrong,
		"start": start,
		"end_pos": door,
		"target_name": String(target.get("name", "")),
		"target_subtitle": String(target.get("subtitle", "")),
		"free": free,
		"target_category": String(target.get("category", "")),
		"target_pos": target_pos,
		"points": points,
		"distance_m": start.distance_to(points[0]) + _polyline_length(points),
		"road_distance_m": float(found["road_distance"]),
		"cost": float(found["cost"]),
		"nodes": int(found["nodes"]),
	}


## Via do ponto: a da faixa sob ele (ou a mais próxima da superfície).
func _owner_road(p: Vector2) -> int:
	if _lanes != null:
		var rid := _lanes.owner_road(p)
		if rid >= 0:
			return rid
	return _graph.nearest_road(p)


## Melhor caminho proj → foot na fase pedida; {} se não houver.
func _search(proj: Vector2, start_rid: int, foot: Vector2, goal_rid: int, allow_wrong: bool) -> Dictionary:
	var pen := RoadGraph.WRONG_WAY_PENALTY
	var best: Dictionary = {}
	var best_cost := INF

	# Os dois pontos na mesma via, sem cruzamento entre eles: trecho direto.
	if start_rid >= 0 and start_rid == goal_rid and not _node_between(start_rid, proj, foot):
		var wrong := _graph.leg_is_wrong(start_rid, proj, foot)
		if (allow_wrong or not wrong) and not _graph.is_leg_blocked(start_rid, proj, foot):
			var dcost := proj.distance_to(foot) * (pen if wrong else 1.0)
			best = {"legs": [_leg(start_rid, proj, foot, wrong)], "cost": dcost,
				"road_distance": 0.0, "nodes": 0}
			best_cost = dcost
			if not wrong:
				return best

	var s_cands := _endpoint_candidates(start_rid, proj, true)
	var g_cands := _endpoint_candidates(goal_rid, foot, false)
	for sc in s_cands:
		if bool(sc["wrong"]) and not allow_wrong:
			continue
		if _graph.is_leg_blocked(start_rid, proj, _graph.node_position(int(sc["node"]))) and start_rid >= 0:
			continue
		for gc in g_cands:
			if bool(gc["wrong"]) and not allow_wrong:
				continue
			if goal_rid >= 0 and _graph.is_leg_blocked(goal_rid, _graph.node_position(int(gc["node"])), foot):
				continue
			var res := _graph.find_path(int(sc["node"]), int(gc["node"]), allow_wrong)
			if not bool(res["found"]):
				continue
			var path: Array = res["path"]
			var first_pos := _graph.node_position(int(path[0]))
			var last_pos := _graph.node_position(int(path[-1]))
			var cost := proj.distance_to(first_pos) * (pen if bool(sc["wrong"]) else 1.0) \
				+ foot.distance_to(last_pos) * (pen if bool(gc["wrong"]) else 1.0)
			for h in res["hops"]:
				var hl := _graph.node_position(int(h["from"])).distance_to(_graph.node_position(int(h["to"])))
				cost += hl * (pen if bool(h["wrong"]) else 1.0)
			if cost >= best_cost:
				continue
			best_cost = cost
			var legs: Array = []
			_add_leg(legs, start_rid, proj, first_pos, bool(sc["wrong"]))
			for h in res["hops"]:
				_add_leg(legs, int(h["road"]), _graph.node_position(int(h["from"])),
					_graph.node_position(int(h["to"])), bool(h["wrong"]))
			_add_leg(legs, goal_rid, last_pos, foot, bool(gc["wrong"]))
			if legs.is_empty():
				legs.append(_leg(maxi(goal_rid, start_rid), proj, foot, false))
			best = {"legs": legs, "cost": best_cost, "road_distance": _graph.path_length(path),
				"nodes": path.size()}
	return best


static func _leg(road: int, from: Vector2, to: Vector2, wrong: bool) -> Dictionary:
	return {"road": road, "from": from, "to": to, "wrong": wrong}


static func _add_leg(legs: Array, road: int, from: Vector2, to: Vector2, wrong: bool) -> void:
	if road >= 0 and from.distance_to(to) > 0.01:
		legs.append(_leg(road, from, to, wrong))


## Nós da via ao redor do ponto, cada um com o sentido (convencional ou não) do
## trecho até ele (início) ou a partir dele (destino).
func _endpoint_candidates(rid: int, p: Vector2, is_start: bool) -> Array:
	var out: Array = []
	if rid >= 0:
		var road := _graph.road_data(rid)
		for idx in _bracketing_nodes(rid, road["a"], road["b"], p):
			var np := _graph.node_position(int(idx))
			var wrong := _graph.leg_is_wrong(rid, p, np) if is_start else _graph.leg_is_wrong(rid, np, p)
			out.append({"node": int(idx), "wrong": wrong})
	if out.is_empty():
		out.append({"node": _graph.nearest_node(p), "wrong": false})
	return out


## Há algum cruzamento estritamente entre os dois pontos da via?
func _node_between(rid: int, p: Vector2, q: Vector2) -> bool:
	var road := _graph.road_data(rid)
	var d := ((road["b"] as Vector2) - (road["a"] as Vector2)).normalized()
	var t0 := minf((p - (road["a"] as Vector2)).dot(d), (q - (road["a"] as Vector2)).dot(d))
	var t1 := maxf((p - (road["a"] as Vector2)).dot(d), (q - (road["a"] as Vector2)).dot(d))
	for idx in _graph.nodes_on_road(rid):
		var t := (_graph.node_position(int(idx)) - (road["a"] as Vector2)).dot(d)
		if t > t0 + 0.05 and t < t1 - 0.05:
			return true
	return false


## Nós da via `rid` imediatamente antes e depois da projeção `proj`.
func _bracketing_nodes(rid: int, a: Vector2, b: Vector2, proj: Vector2) -> Array[int]:
	var d := (b - a).normalized()
	var tp := (proj - a).dot(d)
	var before := -1
	var after := -1
	var tb := -INF
	var ta := INF
	for idx in _graph.nodes_on_road(rid):
		var t := (_graph.node_position(int(idx)) - a).dot(d)
		if t <= tp and t > tb:
			tb = t
			before = int(idx)
		if t >= tp and t < ta:
			ta = t
			after = int(idx)
	var out: Array[int] = []
	if before >= 0:
		out.append(before)
	if after >= 0 and after != before:
		out.append(after)
	return out


func clear() -> void:
	revision += 1
	_target = {}
	route = {"active": false}


## Recalcula a rota a partir do jogador quando ele se afasta mais de
## REROUTE_DISTANCE dela. Devolve true se recalculou.
func reroute_if_needed(from_position: Vector3) -> bool:
	if not is_active() or _target.is_empty():
		return false
	# Trecho bloqueado/liberado desde que a rota foi calculada: refaz.
	if _graph != null and _graph.blocked_revision != _blocked_seen:
		var changed := set_destination(from_position, _target)
		_blocked_seen = _graph.blocked_revision
		return bool(changed.get("active", false))
	var from := Vector2(from_position.x, from_position.z)
	var c := closest_on_route(from)
	if (c["point"] as Vector2).distance_to(from) <= REROUTE_DISTANCE:
		return false
	var target := _target
	var result := set_destination(from_position, target)
	return bool(result.get("active", false))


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


## Linha da rota nas faixas (cache por `revision`): ver `RouteLine.build`.
func route_line() -> Dictionary:
	if not is_active() or _graph == null:
		return {"valid": false, "lane": PackedVector2Array(),
			"end_connector": PackedVector2Array(), "pin": Vector2.ZERO}
	if _line_revision != revision:
		_line = RouteLine.build(route, _graph, _lanes)
		_line_revision = revision
		line_builds += 1
	return _line


## Faixas (RoadLanes) usadas pelo roteador.
func lanes() -> RoadLanes:
	return _lanes


## Partes a DESENHAR a partir do jogador:
## {"start_connector": jogador → entrada na faixa (tracejado, vazio se já está na
##  pista), "lane": parte da linha ainda à frente (sólida), "end_connector":
##  faixa → porta (tracejado, vazio em destino livre)}.
func display_parts(from_position: Vector3) -> Dictionary:
	var parts := {"start_connector": PackedVector2Array(), "lane": PackedVector2Array(),
		"end_connector": PackedVector2Array()}
	var line := route_line()
	if not bool(line.get("valid", false)):
		return parts
	var lane: PackedVector2Array = line["lane"]
	var start := Vector2(from_position.x, from_position.z)
	var c := RouteLine.closest(lane, start)
	var ahead := PackedVector2Array([c["point"]])
	for i in range(int(c["index"]) + 1, lane.size()):
		ahead.append(lane[i])
	parts["lane"] = ahead
	if start.distance_to(c["point"]) > 0.6:
		parts["start_connector"] = PackedVector2Array([start, c["point"]])
	parts["end_connector"] = line["end_connector"]
	return parts


## Distância restante: caminho desenhado (conector + faixa à frente + conector
## final) até o destino.
func remaining_distance(from_position: Vector3) -> float:
	if not is_active():
		return 0.0
	return _polyline_length(display_path(from_position))


## Caminho a desenhar como UMA polilinha: começa na posição do jogador, segue
## pela faixa e termina na porta (ou no fim da pista em destino livre).
func display_path(from_position: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not is_active():
		return out
	var parts := display_parts(from_position)
	var lane: PackedVector2Array = parts["lane"]
	if lane.is_empty():
		return route["points"]
	out.append(Vector2(from_position.x, from_position.z))
	for p in lane:
		if out[out.size() - 1].distance_to(p) > 0.02:
			out.append(p)
	var tail: PackedVector2Array = parts["end_connector"]
	if tail.size() >= 2 and out[out.size() - 1].distance_to(tail[1]) > 0.02:
		out.append(tail[1])
	return out


## O jogador chegou ao destino? (dentro de ARRIVAL_RADIUS_M do ponto do pino,
## que é o fim da rota desenhada — vale para lugar e destino livre).
func has_arrived(from_position: Vector3) -> bool:
	if not is_active():
		return false
	var here := Vector2(from_position.x, from_position.z)
	return here.distance_to(destination_point(from_position)) <= ARRIVAL_RADIUS_M


## Onde desenhar o pino do destino: para lugares, a porta; para destino livre,
## o fim da rota na pista (o pino acompanha a linha, não o ponto clicado).
func destination_point(_from_position: Vector3 = Vector3.ZERO) -> Vector2:
	var tp: Vector3 = route.get("target_pos", Vector3.ZERO)
	if is_active() and bool(route.get("free", false)):
		var line := route_line()
		if bool(line.get("valid", false)):
			return line["pin"]
	return Vector2(tp.x, tp.z)


## Distância do eixo até o meio da pista de um sentido (via com canteiro); 0 em
## vias sem canteiro. Usada só para posicionar rótulos de rua no minimapa.
static func _lane_offset(road: Dictionary) -> float:
	var med := float(road.get("median", 0.0))
	if med <= 0.0:
		return 0.0
	var w := MapStyle.map_road_width(road)
	return med * 0.5 + maxf(0.0, w - med) * 0.25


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
		return "Você chegou ao seu destino!"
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