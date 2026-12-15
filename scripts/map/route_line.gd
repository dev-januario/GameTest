extends RefCounted
class_name RouteLine
## Camada E do GPS: a LINHA da rota, em coordenadas do mundo (plano XZ).
##
## Transforma as "pernas" do roteador (trechos sobre o eixo de cada via) numa
## polilinha que corre no CENTRO de uma faixa real:
##   * a faixa vem do sentido de marcha e da próxima manobra (curva à direita →
##     faixa externa; à esquerda → interna; contramão → faixa do sentido oposto
##     mais próxima do eixo);
##   * trocas de faixa são rampas suaves (≥ 10 m por faixa, ou o trecho todo);
##   * curvas são arcos entre a faixa de entrada e a de saída, validados contra a
##     superfície dirigível (o raio encolhe até caber);
##   * só os CONECTORES (jogador → faixa, faixa → porta) saem da pista.
## Não conhece interface nem câmera: o mesmo resultado serve ao minimapa e ao
## mapa completo em qualquer zoom.

const LANE_CHANGE_M_PER_LANE := 10.0
const LANE_CHANGE_END_MARGIN := 2.0
const FILLET_RADIUS_RIGHT := 5.0
const FILLET_RADIUS_LEFT := 8.0
const FILLET_SHRINK := 0.65
const FILLET_TRIES := 8
const MIN_TURN_ANGLE := 0.05


## Constrói a linha. Devolve {valid, lane (polilinha na pista), end_connector
## (faixa → porta, vazio em destino livre), pin, wrong_way, runs (depuração)}.
static func build(route: Dictionary, graph: RoadGraph, lanes: RoadLanes) -> Dictionary:
	var out := {"valid": false, "lane": PackedVector2Array(), "end_connector": PackedVector2Array(),
		"pin": Vector2.ZERO, "wrong_way": false, "runs": []}
	if graph == null or lanes == null or not route.has("legs"):
		return out
	var runs := _runs(route["legs"], graph)
	if runs.is_empty():
		return out
	var start_pos: Vector2 = route.get("start", runs[0]["from"])
	_assign_lanes(runs, lanes, start_pos)

	# Arcos nas junções; se uma troca de faixa não couber, a faixa de saída
	# volta a ser a de entrada e os arcos são refeitos.
	var fillets: Array = []
	for pass_i in 3:
		fillets = _fillets(runs, lanes)
		var changed := false
		for i in runs.size():
			var run: Dictionary = runs[i]
			if int(run["entry"]) == int(run["target"]):
				continue
			var span := _span(runs, fillets, i)
			if (span.y - LANE_CHANGE_END_MARGIN) - (span.x + 0.5) < 1.0 * absi(int(run["entry"]) - int(run["target"])):
				run["target"] = run["entry"]
				changed = true
		if not changed:
			break

	var poly := PackedVector2Array()
	for i in runs.size():
		var run: Dictionary = runs[i]
		var span := _span(runs, fillets, i)
		_append_run(poly, run, span.x, span.y)
		if i < fillets.size():
			for p in (fillets[i]["arc"] as PackedVector2Array):
				_push(poly, p)
	var last: Dictionary = runs[-1]
	var end_pt := _lane_point(last, float(last["len"]), _offset(last, int(last["target"])))
	_push(poly, end_pt)

	out["valid"] = poly.size() >= 1
	out["lane"] = poly
	out["wrong_way"] = false
	var info: Array = []
	for run in runs:
		if bool(run["wrong"]):
			out["wrong_way"] = true
		info.append({"road": int(run["rid"]), "wrong": bool(run["wrong"]),
			"entry_offset": _offset(run, int(run["entry"])),
			"offset": _offset(run, int(run["target"]))})
	out["runs"] = info
	var door: Vector2 = route.get("end_pos", end_pt)
	if not bool(route.get("free", false)) and door.distance_to(end_pt) > 0.3:
		out["end_connector"] = PackedVector2Array([end_pt, door])
		out["pin"] = door
	else:
		out["pin"] = end_pt
	return out


# ------------------------------------------------------------------ Trechos ----

## Junta pernas consecutivas na mesma via, no mesmo sentido, num único trecho.
static func _runs(legs: Array, graph: RoadGraph) -> Array:
	var runs: Array = []
	for leg in legs:
		var road: Dictionary = graph.road_data(int(leg["road"]))
		if road.is_empty():
			continue
		var from: Vector2 = leg["from"]
		var to: Vector2 = leg["to"]
		var axis := ((road["b"] as Vector2) - (road["a"] as Vector2)).normalized()
		var move := to - from
		var s := 1
		var u := axis
		if move.length() > 0.001:
			u = move.normalized()
			s = 1 if u.dot(axis) >= 0.0 else -1
		var wrong := bool(leg.get("wrong", false))
		if not runs.is_empty():
			var prev: Dictionary = runs[-1]
			if int(prev["rid"]) == int(leg["road"]) and int(prev["s"]) == s \
					and bool(prev["wrong"]) == wrong and (prev["to"] as Vector2).distance_to(from) < 0.05:
				prev["to"] = to
				prev["len"] = (prev["from"] as Vector2).distance_to(to)
				continue
		runs.append({"rid": int(leg["road"]), "road": road, "from": from, "to": to,
			"u": u, "n": Vector2(-axis.y, axis.x), "s": s, "wrong": wrong,
			"len": from.distance_to(to), "avail": [], "entry": 0, "target": 0})
	return runs


## Faixas disponíveis de cada trecho e as faixas de entrada/alvo.
static func _assign_lanes(runs: Array, lanes: RoadLanes, start_pos: Vector2) -> void:
	for run in runs:
		var s := int(run["s"])
		var want := -s if bool(run["wrong"]) else s
		var avail: Array = lanes.travel_lanes(run["road"], want)
		if avail.is_empty():
			avail = lanes.all_travel_lanes(run["road"])
		if avail.is_empty():
			avail = [RoadLanes.lane(RoadLanes.KIND_TRAVEL, 0.0, RoadLanes.DEFAULT_LANE_W, s)]
		# Esquerda → direita no sentido do movimento.
		avail.sort_custom(func(x, y): return float(x["offset"]) * s < float(y["offset"]) * s)
		run["avail"] = avail
	for i in runs.size():
		var run: Dictionary = runs[i]
		var avail: Array = run["avail"]
		var rightmost := avail.size() - 1
		var turn := _turn_after(runs, i)
		var target := rightmost
		if not bool(run["wrong"]) and turn < 0:
			target = 0
		run["target"] = target
		var entry := target
		if i > 0 and not bool(run["wrong"]):
			var prev_turn := _turn_after(runs, i - 1)
			if prev_turn > 0:
				entry = rightmost
			elif prev_turn < 0:
				entry = 0
		elif i == 0 and not bool(run["wrong"]):
			var lat := (start_pos - (run["road"]["a"] as Vector2)).dot(run["n"])
			var best := INF
			for k in avail.size():
				var d := absf(float(avail[k]["offset"]) - lat)
				if d < best:
					best = d
					entry = k
			if best > 6.0:
				entry = target
		run["entry"] = entry


## +1 curva à direita depois do trecho `i`, -1 à esquerda, 0 em frente/fim.
static func _turn_after(runs: Array, i: int) -> int:
	if i + 1 >= runs.size():
		return 0
	var u: Vector2 = runs[i]["u"]
	var v: Vector2 = runs[i + 1]["u"]
	var rn := Vector2(-u.y, u.x)
	if u.dot(v) < -0.9:
		return -1
	var side := rn.dot(v)
	if side > 0.3:
		return 1
	if side < -0.3:
		return -1
	return 0


static func _offset(run: Dictionary, idx: int) -> float:
	var avail: Array = run["avail"]
	return float(avail[clampi(idx, 0, avail.size() - 1)]["offset"])


static func _lane_point(run: Dictionary, d: float, offset: float) -> Vector2:
	return (run["from"] as Vector2) + (run["u"] as Vector2) * d + (run["n"] as Vector2) * offset


# -------------------------------------------------------------------- Curvas ----

## Arcos entre trecho i e i+1: [{arc: PackedVector2Array (T1..T2), d_end, d_start}].
static func _fillets(runs: Array, lanes: RoadLanes) -> Array:
	var out: Array = []
	for i in runs.size() - 1:
		var r1: Dictionary = runs[i]
		var r2: Dictionary = runs[i + 1]
		var u1: Vector2 = r1["u"]
		var u2: Vector2 = r2["u"]
		var p1 := _lane_point(r1, 0.0, _offset(r1, int(r1["target"])))
		var p2 := _lane_point(r2, 0.0, _offset(r2, int(r2["entry"])))
		var angle := absf(u1.angle_to(u2))
		var x = Geometry2D.line_intersects_line(p1, u1, p2, u2)
		if x == null or angle < MIN_TURN_ANGLE or angle > 2.8:
			# Em frente (ou sem interseção): junta o fim de um ao começo do outro.
			var e1 := _lane_point(r1, float(r1["len"]), _offset(r1, int(r1["target"])))
			var s2 := p2
			out.append({"arc": PackedVector2Array([e1, s2]), "d_end": float(r1["len"]), "d_start": 0.0})
			continue
		var xp: Vector2 = x
		var t_max := 0.45 * minf(float(r1["len"]), float(r2["len"]))
		var turn_right: bool = (Vector2(-u1.y, u1.x)).dot(u2) > 0.0
		var radius := FILLET_RADIUS_RIGHT if turn_right else FILLET_RADIUS_LEFT
		var tan_half := tan(angle * 0.5)
		if radius * tan_half > t_max:
			radius = t_max / tan_half
		var ids := [int(r1["rid"]), int(r2["rid"])]
		var arc := PackedVector2Array([xp])
		var t_len := 0.0
		for _try in FILLET_TRIES:
			var cand := _arc(xp, u1, u2, radius, angle)
			if _all_drivable(cand, lanes, ids):
				arc = cand
				t_len = radius * tan_half
				break
			radius *= FILLET_SHRINK
		if arc.size() == 1:
			arc = PackedVector2Array([xp])   # canto vivo dentro do cruzamento
		var d_end := (arc[0] - (r1["from"] as Vector2)).dot(u1)
		var d_start := (arc[arc.size() - 1] - (r2["from"] as Vector2)).dot(u2)
		out.append({"arc": arc, "d_end": d_end, "d_start": d_start})
	return out


## Arco de raio `radius` tangente às duas retas que se cruzam em `x`.
static func _arc(x: Vector2, u1: Vector2, u2: Vector2, radius: float, angle: float) -> PackedVector2Array:
	var t := radius * tan(angle * 0.5)
	var t1 := x - u1 * t
	var t2 := x + u2 * t
	var rn := Vector2(-u1.y, u1.x)
	var toward := rn if rn.dot(u2) > 0.0 else -rn
	var c := t1 + toward * radius
	var a0 := t1 - c
	var sweep := a0.angle_to(t2 - c)
	var steps := maxi(4, int(ceil(absf(sweep) / (PI / 18.0))))
	var pts := PackedVector2Array()
	for k in steps + 1:
		pts.append(c + a0.rotated(sweep * float(k) / float(steps)))
	return pts


static func _all_drivable(pts: PackedVector2Array, lanes: RoadLanes, ids: Array) -> bool:
	for p in pts:
		if not lanes.is_drivable(p, ids):
			return false
	return true


## Intervalo [início, fim] (m ao longo do trecho i) livre de arcos de curva.
static func _span(runs: Array, fillets: Array, i: int) -> Vector2:
	var s := 0.0
	var e := float(runs[i]["len"])
	if i > 0:
		s = float(fillets[i - 1]["d_start"])
	if i < fillets.size():
		e = float(fillets[i]["d_end"])
	if e < s:
		e = s
	return Vector2(s, e)


## Acrescenta o trecho (com a rampa de troca de faixa, se houver).
static func _append_run(poly: PackedVector2Array, run: Dictionary, d0: float, d1: float) -> void:
	var off_e := _offset(run, int(run["entry"]))
	var off_t := _offset(run, int(run["target"]))
	_push(poly, _lane_point(run, d0, off_e))
	var lanes_crossed := absi(int(run["entry"]) - int(run["target"]))
	if lanes_crossed > 0 and not bool(run["wrong"]):
		var r_end := d1 - LANE_CHANGE_END_MARGIN
		var r_start := maxf(d0 + 0.5, r_end - LANE_CHANGE_M_PER_LANE * lanes_crossed)
		if r_end - r_start >= 1.0:
			var steps := maxi(2, int(ceil(r_end - r_start)))
			for k in steps + 1:
				var f := float(k) / float(steps)
				var sm := f * f * (3.0 - 2.0 * f)
				_push(poly, _lane_point(run, lerpf(r_start, r_end, f), lerpf(off_e, off_t, sm)))
	_push(poly, _lane_point(run, d1, off_t))


static func _push(poly: PackedVector2Array, p: Vector2) -> void:
	if poly.is_empty() or poly[poly.size() - 1].distance_to(p) > 0.02:
		poly.append(p)


# ------------------------------------------------------------- Medições ----

static func polyline_length(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total


## Ponto mais próximo de `p` na polilinha: {index, point, along (m desde o início)}.
static func closest(pts: PackedVector2Array, p: Vector2) -> Dictionary:
	if pts.size() == 0:
		return {"index": 0, "point": p, "along": 0.0}
	if pts.size() == 1:
		return {"index": 0, "point": pts[0], "along": 0.0}
	var best_d := INF
	var best_k := 0
	var best_q := pts[0]
	for k in range(pts.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])
		var d := q.distance_squared_to(p)
		if d < best_d - 0.0001:
			best_d = d
			best_k = k
			best_q = q
	var along := 0.0
	for k in best_k:
		along += pts[k].distance_to(pts[k + 1])
	along += pts[best_k].distance_to(best_q)
	return {"index": best_k, "point": best_q, "along": along}
