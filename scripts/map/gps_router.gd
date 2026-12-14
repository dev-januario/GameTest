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
## Distância (m) do jogador até a rota a partir da qual ela é recalculada.
const REROUTE_DISTANCE := 20.0

var _target: Dictionary = {}

var _graph: RoadGraph


func setup(graph: RoadGraph) -> void:
	_graph = graph


## Define um destino a partir da posição do jogador.
##
## A rota parte do PONTO DO JOGADOR NA VIA (projeção no eixo da via mais
## próxima) e segue para o cruzamento, de um lado ou do outro, que chega antes
## ao destino — nunca primeiro na direção contrária.
func set_destination(from_position: Vector3, target: Dictionary) -> Dictionary:
	if _graph == null or target.is_empty():
		return {"active": false}
	_target = target
	var result := _compute_route(from_position, target)
	if not bool(result.get("active", false)):
		return result
	revision += 1
	route = result
	return route


## Velocidade média a pé (m/s) usada nas estimativas de tempo.
const WALK_SPEED := 1.4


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


func _compute_route(from_position: Vector3, target: Dictionary) -> Dictionary:
	var target_pos: Vector3 = target["pos"]
	var start := Vector2(from_position.x, from_position.z)
	var end_pos := Vector2(target_pos.x, target_pos.z)
	var goal_idx := _graph.nearest_node(end_pos)
	if bool(target.get("free", false)):
		# Destino livre (marcado em terreno vazio): a rota vai até o ponto da via
		# mais próximo; o pino continua onde o jogador clicou.
		var trid := _graph.nearest_road(end_pos)
		if trid >= 0:
			var troad := _graph.road_data(trid)
			end_pos = Geometry2D.get_closest_point_to_segment(end_pos, troad["a"], troad["b"])
			var best_d := INF
			for ni in _graph.nodes_on_road(trid):
				var d := _graph.node_position(int(ni)).distance_to(end_pos)
				if d < best_d:
					best_d = d
					goal_idx = int(ni)

	var start_rid := _graph.nearest_road(start)
	var proj := start
	var candidates: Array[int] = []
	if start_rid >= 0:
		var road := _graph.road_data(start_rid)
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		proj = Geometry2D.get_closest_point_to_segment(start, a, b)
		candidates = _bracketing_nodes(start_rid, a, b, proj)
	if candidates.is_empty():
		candidates = [_graph.nearest_node(start)]

	var best_path: Array = []
	var best_cost := INF
	var best_result: Dictionary = {}
	for idx in candidates:
		var res := _graph.find_path(idx, goal_idx)
		if not bool(res["found"]):
			continue
		var cost := proj.distance_to(_graph.node_position(idx)) + _graph.path_length(res["path"])
		if cost < best_cost:
			best_cost = cost
			best_path = res["path"]
			best_result = res
	if best_path.is_empty():
		return {"active": false}
	var path: Array = best_path
	var result := best_result

	var points := PackedVector2Array()
	var first_is_proj := proj.distance_to(_graph.node_position(int(path[0]))) > 0.5
	if first_is_proj:
		points.append(proj)
	for idx in path:
		points.append(_graph.node_position(int(idx)))
	# Último trecho: do cruzamento até a porta do estabelecimento.
	points.append(end_pos)

	# Via de cada trecho: arestas do grafo no meio; o trecho inicial (ponto na
	# via → cruzamento) é a via do jogador; o último usa a via mais próxima.
	var segment_roads := PackedInt32Array()
	var offset := 1 if first_is_proj else 0
	for i in range(points.size() - 1):
		var rid := -1
		if first_is_proj and i == 0:
			rid = start_rid
		elif i - offset >= 0 and i - offset + 1 < path.size():
			rid = _graph.road_between(int(path[i - offset]), int(path[i - offset + 1]))
		if rid < 0:
			rid = _graph.nearest_road((points[i] + points[i + 1]) * 0.5)
		segment_roads.append(rid)

	return {
		"active": true,
		"segment_roads": segment_roads,
		"target_name": String(target.get("name", "")),
		"target_subtitle": String(target.get("subtitle", "")),
		"free": bool(target.get("free", false)),
		"target_category": String(target.get("category", "")),
		"target_pos": target_pos,
		"points": points,
		"distance_m": start.distance_to(points[0]) + _polyline_length(points),
		"road_distance_m": _graph.path_length(path),
		"cost": float(result["cost"]),
		"nodes": path.size(),
	}
	return route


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


## Distância restante a partir de uma posição: comprimento do caminho
## desenhado (do jogador até o destino).
func remaining_distance(from_position: Vector3) -> float:
	if not is_active():
		return 0.0
	return _polyline_length(display_path(from_position))


## Caminho a DESENHAR a partir do jogador: começa na posição dele, sem a parte
## já percorrida, e corre NA PISTA: no primeiro trecho, na faixa lateral do
## jogador (se ele estiver na via); depois das curvas, numa via com canteiro, na
## pista da direita. Nunca ao longo do canteiro, sem diagonal atravessando a via
## e sem voltar para trás. Termina na porta do destino.
func display_path(from_position: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not is_active():
		return out
	var points: PackedVector2Array = route["points"]
	if points.size() < 2:
		return points
	var start := Vector2(from_position.x, from_position.z)
	var c := closest_on_route(start)
	var k := int(c["index"])
	var q: Vector2 = c["point"]
	var seg_roads: PackedInt32Array = route.get("segment_roads", PackedInt32Array())
	var n := points.size()

	# Trechos k..n-2 com o deslocamento lateral de cada um.
	var seg_a: Array[Vector2] = []
	var seg_b: Array[Vector2] = []
	var offs: Array[Vector2] = []
	var prev_rid := -1
	for i in range(k, n - 1):
		var a := q if i == k else points[i]
		var b := points[i + 1]
		var rid := seg_roads[i] if i < seg_roads.size() else -1
		var road: Dictionary = _graph.road_data(rid) if _graph != null else {}
		var o := Vector2.ZERO
		if not road.is_empty() and a.distance_to(b) > 0.01 and _along_axis(a, b, road):
			var ra: Vector2 = road["a"]
			var rb: Vector2 = road["b"]
			var axis := (rb - ra).normalized()
			var half := MapStyle.map_road_width(road) * 0.5
			var med := float(road.get("median", 0.0))
			var seg_dir := (b - a).normalized()
			var right := Vector2(-seg_dir.y, seg_dir.x) * _lane_offset(road)
			if i == k:
				var rel := start - ra
				var off := rel - axis * rel.dot(axis)
				var on_road := off.length() <= half + 2.0
				if med > 0.0:
					o = off if on_road and off.length() >= med * 0.5 else right
				elif on_road:
					o = off
			elif rid == prev_rid and not offs.is_empty() \
					and absf(seg_dir.cross(seg_b[-1] - seg_a[-1]) ) < 0.01 * (seg_b[-1] - seg_a[-1]).length():
				o = offs[-1]
			elif med > 0.0:
				o = right
		seg_a.append(a)
		seg_b.append(b)
		offs.append(o)
		prev_rid = rid

	out.append(start)
	var first := seg_a[0] + offs[0]
	if first.distance_to(start) > 0.5:
		out.append(first)
	for j in range(seg_a.size() - 1):
		var a1 := seg_a[j] + offs[j]
		var b1 := seg_b[j] + offs[j]
		var a2 := seg_a[j + 1] + offs[j + 1]
		var b2 := seg_b[j + 1] + offs[j + 1]
		var d1 := b1 - a1
		var d2 := b2 - a2
		if d1.length() < 0.01 or d2.length() < 0.01 or absf(d1.normalized().cross(d2.normalized())) < 0.02:
			out.append(b1)
			if b1.distance_to(a2) > 0.5:
				out.append(a2)
			continue
		var x = Geometry2D.line_intersects_line(a1, d1, a2, d2)
		if x != null and (x as Vector2).distance_to(seg_b[j]) < 40.0:
			out.append(x)
		else:
			out.append(b1)
			out.append(a2)
	# Destino livre: termina na pista (último ponto deslocado), sem a diagonal do
	# eixo da via até o ponto; destino de lugar: termina na porta.
	if bool(route.get("free", false)) and not seg_b.is_empty():
		out.append(seg_b[-1] + offs[-1])
	else:
		out.append(points[n - 1])
	return _drop_backtracks(out)


## Onde desenhar o pino do destino: para lugares, a porta; para destino livre,
## o fim da rota na pista (o pino acompanha a linha, não o ponto clicado).
func destination_point(from_position: Vector3) -> Vector2:
	var tp: Vector3 = route.get("target_pos", Vector3.ZERO)
	if is_active() and bool(route.get("free", false)):
		var p := display_path(from_position)
		if p.size() > 0:
			return p[p.size() - 1]
	return Vector2(tp.x, tp.z)


## O trecho a→b corre ao longo do eixo da via (as duas pontas sobre o eixo)?
static func _along_axis(a: Vector2, b: Vector2, road: Dictionary) -> bool:
	var ra: Vector2 = road["a"]
	var rb: Vector2 = road["b"]
	var axis := rb - ra
	if axis.length() < 0.01:
		return false
	axis = axis.normalized()
	for p in [a, b]:
		var rel: Vector2 = (p as Vector2) - ra
		if absf(rel.cross(axis)) > 1.0:
			return false
	return true


## Distância do eixo até o meio da pista de um sentido (via com canteiro);
## 0 para vias sem canteiro (a rota corre no eixo).
static func _lane_offset(road: Dictionary) -> float:
	var med := float(road.get("median", 0.0))
	if med <= 0.0:
		return 0.0
	var w := MapStyle.map_road_width(road)
	return med * 0.5 + maxf(0.0, w - med) * 0.25


## Remove pontos intermediários que fazem a linha voltar para trás.
static func _drop_backtracks(pts: PackedVector2Array) -> PackedVector2Array:
	var res := pts
	var changed := true
	while changed and res.size() >= 3:
		changed = false
		for i in range(1, res.size() - 1):
			var u := res[i] - res[i - 1]
			var v := res[i + 1] - res[i]
			if u.length() < 0.01 or v.length() < 0.01 \
					or u.normalized().dot(v.normalized()) < -0.3:
				res.remove_at(i)
				changed = true
				break
	return res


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