extends SceneTree
## Validação do GPS por FAIXAS: modelo de faixas, roteamento (convencional,
## contramão, bloqueio, recálculo) e a linha da rota dentro da pista.
## Change `evolve-gps-lanes-and-map-layout`.
##
##   godot --headless --path . --script tools/validate_gps.gd
##
## Não usa interface: só dados do cenário e malhas sintéticas.

var _failures := 0


func _initialize() -> void:
	print("== Validação do GPS por faixas ==")
	var scenario := _scenario_graph()
	_check_lanes(scenario)
	_check_scenario_routes(scenario)
	_check_square()
	_check_recompute(scenario)
	_check_derived_layout()
	_check_markings(scenario)
	_check_arrival(scenario)
	print("")
	if _failures == 0:
		print("TODOS OS TESTES DO GPS PASSARAM")
	else:
		print("FALHAS: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if ok:
		print("  [ok] ", what)
	else:
		print("  [FALHA] ", what)
		_failures += 1


# ------------------------------------------------------------- Montagem ----

func _scenario_graph() -> RoadGraph:
	var world := ScenarioWorld.new()
	var data: CityMapData = world._build_data()
	world.free()
	var g := RoadGraph.new()
	g.build(data)
	return g


func _router(graph: RoadGraph) -> GpsRouter:
	var r := GpsRouter.new()
	r.setup(graph)
	return r


## Quadrado A(0,0) B(100,0) D(100,100) C(0,100): A-B-D e A-C-D têm o mesmo
## comprimento. `cd_one_way`: o trecho C-D só vale de D para C.
func _square(cd_one_way: bool) -> RoadGraph:
	var d := CityMapData.new()
	d.extent_x = 400.0
	d.extent_z = 400.0
	var cls := CityTypes.RoadClass.STREET
	d.roads.append({"id": 0, "a": Vector2(0, 0), "b": Vector2(100, 0), "class": cls,
		"width": 12.0, "one_way": false, "dir": Vector2.RIGHT, "name": "AB", "lanes": 2})
	d.roads.append({"id": 1, "a": Vector2(100, 0), "b": Vector2(100, 100), "class": cls,
		"width": 12.0, "one_way": false, "dir": Vector2.DOWN, "name": "BD", "lanes": 2})
	d.roads.append({"id": 2, "a": Vector2(0, 0), "b": Vector2(0, 100), "class": cls,
		"width": 12.0, "one_way": false, "dir": Vector2.DOWN, "name": "AC", "lanes": 2})
	d.roads.append({"id": 3, "a": Vector2(0, 100), "b": Vector2(100, 100), "class": cls,
		"width": 8.0 if cd_one_way else 12.0, "one_way": cd_one_way,
		"dir": Vector2.LEFT if cd_one_way else Vector2.RIGHT, "name": "CD", "lanes": 2})
	d.intersections.append({"id": 0, "pos": Vector2(0, 0), "roads": [0, 2]})
	d.intersections.append({"id": 1, "pos": Vector2(100, 0), "roads": [0, 1]})
	d.intersections.append({"id": 2, "pos": Vector2(100, 100), "roads": [1, 3]})
	d.intersections.append({"id": 3, "pos": Vector2(0, 100), "roads": [2, 3]})
	var g := RoadGraph.new()
	g.build(d)
	return g


## Pontos da linha (sem conectores) a cada `step` m.
func _sample(line: PackedVector2Array, step: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line.size() == 0:
		return out
	out.append(line[0])
	var carry := 0.0
	for i in range(1, line.size()):
		var a := line[i - 1]
		var b := line[i]
		var len := a.distance_to(b)
		var t := step - carry
		while t <= len:
			out.append(a.lerp(b, t / len))
			t += step
		carry = len - (t - step)
	out.append(line[line.size() - 1])
	return out


func _all_drivable(line: PackedVector2Array, lanes: RoadLanes) -> bool:
	for p in _sample(line):
		if not lanes.is_drivable(p):
			print("         fora da pista: ", p)
			return false
	return true


# ------------------------------------------------------------------ Faixas ----

func _check_lanes(g: RoadGraph) -> void:
	print("-- Faixas")
	var lanes := RoadLanes.new()
	lanes.setup(g.map_data())
	var ave := g.road_data(0)
	var street := g.road_data(1)
	var fwd := lanes.travel_lanes(ave, 1)
	var back := lanes.travel_lanes(ave, -1)
	_check(fwd.size() == 3 and back.size() == 3, "Avenida: 3 faixas por sentido")
	_check(absf(float(fwd[0]["offset"]) - 6.1) < 0.01 and absf(float(fwd[2]["offset"]) - 12.1) < 0.01,
		"Avenida: faixas centradas em 6,1 / 9,1 / 12,1 m do eixo")
	_check(float(fwd[0]["width"]) == 3.0, "Avenida: faixa de 3 m")
	var st_f := lanes.travel_lanes(street, 1)
	var st_b := lanes.travel_lanes(street, -1)
	_check(st_f.size() == 1 and st_b.size() == 1 and absf(float(st_f[0]["offset"]) - 1.5) < 0.01,
		"Rua: uma faixa por sentido, centrada a 1,5 m do eixo")
	_check(float(fwd[0]["offset"]) > 0.0 and float(back[0]["offset"]) < 0.0,
		"Mão dupla: sentido a→b à direita do eixo (trânsito pela direita)")
	var kinds := {}
	for l in lanes.layout(street):
		kinds[l["kind"]] = true
	_check(kinds.has("parking") and kinds.has("travel"), "Rua tem faixas de estacionamento e de tráfego")
	var max_off := 0.0
	for l in lanes.layout(ave):
		max_off = maxf(max_off, absf(float(l["offset"])) + float(l["width"]) * 0.5)
	_check(max_off <= MapStyle.map_road_width(ave) * 0.5 + 0.01, "Faixas cabem na largura da via")
	# Superfície dirigível.
	_check(lanes.is_drivable(Vector2(20, 9.1)), "Centro de faixa da avenida é dirigível")
	_check(not lanes.is_drivable(Vector2(20, 0.0)), "Canteiro central não é dirigível")
	_check(not lanes.is_drivable(Vector2(20, 3.8)), "Ciclovia não é dirigível")
	_check(not lanes.is_drivable(Vector2(20, 15.0)), "Calçada não é dirigível")
	_check(not lanes.is_drivable(Vector2(-4.5, 30.0)), "Faixa de estacionamento não é dirigível")
	_check(lanes.is_drivable(Vector2(0.0, 0.0)), "Abertura do canteiro no cruzamento é dirigível")
	_check(lanes.is_drivable(Vector2(-1.5, 30.0)), "Faixa da rua é dirigível")
	_check(not lanes.is_drivable(Vector2(20, 25.0)), "Gramado/lote não é dirigível")


# ------------------------------------------------ Rotas no cenário real ----

func _door(p: Vector2) -> Dictionary:
	return {"name": "Teste", "pos": Vector3(p.x, 0.2, p.y)}


func _runs_at(line: Dictionary, road_id: int) -> Array:
	var out: Array = []
	for r in line["runs"]:
		if int(r["road"]) == road_id:
			out.append(r)
	return out


func _check_scenario_routes(g: RoadGraph) -> void:
	print("-- Rotas no cenário")
	var gps := _router(g)
	var lanes := gps.lanes()

	# Curva à direita da avenida para a rua (faixa externa, depois faixa da direita).
	gps.set_destination(Vector3(-30, 0.1, 12.1), _door(Vector2(0.0, 40.0)))
	var line := gps.route_line()
	var lane: PackedVector2Array = line["lane"]
	_check(bool(line["valid"]) and lane.size() >= 3, "Rota à direita montada (%d pontos)" % lane.size())
	_check(_all_drivable(lane, lanes), "T6: rota de curva à direita fica toda na pista (amostra a cada 1 m)")
	var ave_run: Dictionary = _runs_at(line, 0)[0]
	var st_run: Dictionary = _runs_at(line, 1)[0]
	_check(absf(float(ave_run["offset"]) - 12.1) < 0.01,
		"Antes da curva à direita a rota está na faixa externa da avenida (z = %.1f)" % float(ave_run["offset"]))
	_check(absf(float(st_run["offset"]) - 1.5) < 0.01,
		"T1: na rua, a rota segue na faixa do sentido (offset %.1f)" % float(st_run["offset"]))
	var on_street := _points_where(lane, func(p): return p.y > 20.0)
	var street_ok := not on_street.is_empty()
	for p in on_street:
		if absf(p.x - (-1.5)) > 0.01:
			street_ok = false
	_check(street_ok, "T1: trecho da rua em x = -1,5 (faixa da direita no sentido sul), não no eixo")
	var on_ave := _points_where(lane, func(p): return p.x < -10.0)
	var ave_ok := not on_ave.is_empty()
	for p in on_ave:
		if absf(p.y - 12.1) > 0.01:
			ave_ok = false
	_check(ave_ok, "T2: trecho reto da avenida em z = 12,1 (faixa externa), longe do canteiro")
	_check(not gps.route["wrong_way"], "Rota convencional não é contramão")

	# Curva à esquerda: faixa interna, com troca de faixa suave desde a externa.
	gps.set_destination(Vector3(-40, 0.1, 12.1), _door(Vector2(0.0, -40.0)))
	line = gps.route_line()
	lane = line["lane"]
	ave_run = _runs_at(line, 0)[0]
	_check(absf(float(ave_run["offset"]) - 6.1) < 0.01 and absf(float(ave_run["entry_offset"]) - 12.1) < 0.01,
		"T2: sai da faixa externa (12,1) e vai para a interna (6,1) antes da curva à esquerda")
	_check(_all_drivable(lane, lanes), "T2/T6: troca de faixa e curva à esquerda ficam na pista")
	var max_step := 0.0
	var prev_z := lane[0].y
	for p in _sample(lane, 1.0):
		if p.x < -7.0:
			max_step = maxf(max_step, absf(p.y - prev_z))
		prev_z = p.y
	_check(max_step < 1.0, "T2: troca de faixa gradual (variação lateral ≤ %.2f m por metro)" % max_step)
	var on_med := false
	for p in _sample(lane):
		if absf(p.y) < 4.6 and p.x < -7.0:
			on_med = true
	_check(not on_med, "A rota não corre sobre canteiro nem ciclovia")

	# Sentido oposto na avenida: faixa do outro lado do canteiro.
	gps.set_destination(Vector3(40, 0.1, -12.1), _door(Vector2(-40.0, -12.0)))
	line = gps.route_line()
	lane = line["lane"]
	var west: Dictionary = _runs_at(line, 0)[0]
	_check(float(west["offset"]) < 0.0, "T1: indo para oeste, a rota usa o lado norte (offset %.1f)" % float(west["offset"]))
	_check(_all_drivable(lane, lanes), "Rota para oeste fica na pista")

	# Várias rotas: nenhum ponto fora da pista.
	var starts := [Vector3(-40, 0.1, 6), Vector3(40, 0.1, -6), Vector3(0, 0.1, 30), Vector3(1.5, 0.1, -30),
		Vector3(-20, 0.1, -12), Vector3(20, 0.1, 12)]
	var ends := [Vector2(0, 48), Vector2(0, -48), Vector2(-44, -12), Vector2(44, 14), Vector2(25, 6.1), Vector2(-3, 20)]
	var all_in := true
	var n := 0
	for s in starts:
		for e in ends:
			var free := {"name": "L", "pos": Vector3(e.x, 0.0, e.y), "free": true}
			gps.set_destination(s, free)
			if not gps.is_active():
				continue
			n += 1
			if not _all_drivable(gps.route_line()["lane"], lanes):
				all_in = false
	_check(all_in and n >= 20, "T6: %d rotas combinadas ficam inteiras na pista" % n)

	# Conectores: jogador na calçada, porta fora da pista.
	gps.set_destination(Vector3(-30, 0.1, 15.5), _door(Vector2(8.0, 40.0)))
	var parts := gps.display_parts(Vector3(-30, 0.1, 15.5))
	_check((parts["start_connector"] as PackedVector2Array).size() == 2,
		"Jogador na calçada: conector tracejado até a faixa")
	_check((parts["end_connector"] as PackedVector2Array).size() == 2, "Lugar fora da pista: conector até a porta")
	var path := gps.display_path(Vector3(-30, 0.1, 15.5))
	_check(path[0].distance_to(Vector2(-30, 15.5)) < 0.01 and path[path.size() - 1].distance_to(Vector2(8, 40)) < 0.01,
		"Caminho desenhado vai do jogador à porta")
	gps.set_destination(Vector3(-30, 0.1, 6.0), {"name": "L", "pos": Vector3(20.0, 0.0, 30.0), "free": true})
	_check((gps.route_line()["end_connector"] as PackedVector2Array).is_empty(),
		"Destino livre: sem conector, o pino fica no fim da linha")
	var pin := gps.destination_point(Vector3(-30, 0.1, 6.0))
	var lane2: PackedVector2Array = gps.route_line()["lane"]
	_check(pin.distance_to(lane2[lane2.size() - 1]) < 0.01 and lanes.is_drivable(pin), "Pino do destino livre está na pista")

	# T9: distância e tempo perto do destino.
	gps.set_destination(Vector3(0, 0.1, -22.0), {"name": "P", "pos": Vector3(0, 0.0, 48.0)})
	var d_far := gps.remaining_distance(Vector3(0, 0.1, -22.0))
	_check(d_far >= 70.0 and d_far < 80.0, "T9: ~70 m até a praça pela rua (%.1f m)" % d_far)
	_check(MapStyle.format_walk_time(d_far / GpsRouter.WALK_SPEED) == "1 min a pé", "T9: 70 m = 1 min a pé")
	var d_near := gps.remaining_distance(Vector3(-1.5, 0.1, 45.0))
	_check(d_near < 6.0, "T9: perto do destino a distância cai (%.1f m)" % d_near)
	var d_a := gps.remaining_distance(Vector3(-1.5, 0.1, 0.0))
	var d_b := gps.remaining_distance(Vector3(-1.5, 0.1, 30.0))
	_check(absf((d_a - d_b) - 30.0) < 1.5, "Andar 30 m na rota reduz ~30 m a distância (%.1f)" % (d_a - d_b))

	# Distância é a do caminho, não a reta.
	gps.set_destination(Vector3(-40, 0.1, 6.0), _door(Vector2(8.0, -40.0)))
	var straight := Vector2(-40, 6).distance_to(Vector2(8, -40))
	_check(gps.remaining_distance(Vector3(-40, 0.1, 6.0)) > straight + 5.0,
		"Distância pelo caminho maior que a reta (%.1f > %.1f)" % [gps.remaining_distance(Vector3(-40, 0.1, 6.0)), straight])


func _points_where(line: PackedVector2Array, pred: Callable) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		if pred.call(p):
			out.append(p)
	return out


# ------------------------------------------------ Alternativas, contramão ----

func _check_square() -> void:
	print("-- Alternativas e contramão")
	var start := Vector3(2.0, 0.0, 0.0)
	var goal := {"name": "D", "pos": Vector3(100.0, 0.0, 100.0), "free": true}

	var g := _square(false)
	var gps := _router(g)
	gps.set_destination(start, goal)
	_check(gps.is_active() and (_passes(gps, Vector2(100, 0)) or _passes(gps, Vector2(0, 100))),
		"T4: rota normal A → D")
	var first_via_b := _passes(gps, Vector2(100, 0))
	g.set_road_blocked(1, true)   # BD indisponível
	_check(gps.reroute_if_needed(start), "T4: bloqueio de trecho refaz a rota")
	_check(_passes(gps, Vector2(0, 100)) and not _passes(gps, Vector2(100, 0)),
		"T4: com B-D bloqueado a rota passa por C (A → C → D)")
	_check(not bool(gps.route["wrong_way"]), "T4: alternativa convencional não é contramão")
	_check(_all_drivable(gps.route_line()["lane"], gps.lanes()), "T4: linha da alternativa fica na pista")
	g.set_road_blocked(1, false)
	_check(gps.reroute_if_needed(start) and (_passes(gps, Vector2(100, 0)) or not first_via_b),
		"T4: liberar o trecho permite voltar a usá-lo")

	# Contramão: C-D só vale de D para C.
	var g2 := _square(true)
	var gps2 := _router(g2)
	gps2.set_destination(start, goal)
	_check(gps2.is_active() and not bool(gps2.route["wrong_way"]) and _passes(gps2, Vector2(100, 0)),
		"T3/T5: há rota convencional (A → B → D) e ela é preferida, sem contramão")
	g2.set_road_blocked(1, true)
	_check(gps2.reroute_if_needed(start), "T5: B-D bloqueado → refaz a rota")
	_check(gps2.is_active() and bool(gps2.route["wrong_way"]) and _passes(gps2, Vector2(0, 100)),
		"T5: sem outra saída usa C-D na contramão (A → C → D)")
	var wrong_runs := 0
	var wrong_offset_ok := false
	var line := gps2.route_line()
	for r in line["runs"]:
		if bool(r["wrong"]):
			wrong_runs += 1
			wrong_offset_ok = absf(float(r["offset"])) > 0.5
	_check(wrong_runs == 1 and bool(line["wrong_way"]), "T5: o trecho em contramão vem marcado na linha")
	_check(wrong_offset_ok, "T5: contramão usa uma faixa da própria via (offset ≠ eixo)")
	var d2 := gps2.remaining_distance(start)
	_check(d2 >= 190.0, "T5: distância é a do caminho alternativo (%.1f m)" % d2)
	# Tudo bloqueado: sem rota.
	g2.set_road_blocked(2, true)
	var gps3 := _router(g2)
	gps3.set_destination(start, goal)
	_check(not gps3.is_active(), "Sem caminho (todas as saídas bloqueadas) não cria rota")
	g2.set_road_blocked(2, false)
	g2.set_road_blocked(1, false)

	# T3: via de mão única respeita o sentido convencional.
	var gps4 := _router(g2)
	gps4.set_destination(Vector3(95.0, 0.0, 100.0), {"name": "C", "pos": Vector3(2.0, 0.0, 100.0), "free": true})
	_check(gps4.is_active() and not bool(gps4.route["wrong_way"]),
		"T3: D → C na mão única segue o sentido convencional")
	gps4.set_destination(Vector3(5.0, 0.0, 100.0), {"name": "D", "pos": Vector3(98.0, 0.0, 100.0), "free": true})
	_check(gps4.is_active() and not bool(gps4.route["wrong_way"]) and _passes(gps4, Vector2(0, 0))
		and _passes(gps4, Vector2(100, 0)),
		"T3: C → D na mão única contorna por A e B em vez de ir contra o sentido")


func _passes(gps: GpsRouter, node: Vector2) -> bool:
	for p in gps.route["points"]:
		if (p as Vector2).distance_to(node) < 0.5:
			return true
	return false


# ---------------------------------------------------- Recálculo e cache ----

func _check_recompute(g: RoadGraph) -> void:
	print("-- Recálculo")
	var gps := _router(g)
	gps.set_destination(Vector3(-30, 0.1, 6.0), _door(Vector2(0.0, 40.0)))
	var computes := gps.route_computes
	var builds := 0
	var pos := Vector3(-30, 0.1, 6.0)
	for i in 300:
		gps.reroute_if_needed(pos)
		gps.display_path(pos)
		gps.remaining_distance(pos)
	builds = gps.line_builds
	_check(gps.route_computes == computes and builds == 1,
		"Parado 300 quadros: 1 cálculo de rota e 1 montagem de linha (%d / %d)" % [gps.route_computes, builds])
	var rev := gps.revision
	var moved := gps.reroute_if_needed(Vector3(-28, 0.1, 6.0))
	_check(not moved and gps.revision == rev, "Andar poucos metros não recalcula")
	# T10: sai da rota (>20 m) e a linha é refeita a partir de onde o jogador está.
	var new_pos := Vector3(0.0, 0.1, -40.0)
	moved = gps.reroute_if_needed(new_pos)
	_check(moved and gps.revision > rev, "T10: afastar-se mais de 20 m recalcula a rota")
	var lane: PackedVector2Array = gps.route_line()["lane"]
	_check(lane.size() > 1 and lane[0].distance_to(Vector2(new_pos.x, new_pos.z)) < 6.0,
		"T10: a nova linha começa onde o jogador está (%.1f m)" % lane[0].distance_to(Vector2(new_pos.x, new_pos.z)))
	_check(gps.line_builds == 2, "T10: a linha foi remontada uma única vez")
	var pin_before := gps.destination_point(new_pos)
	_check(pin_before.distance_to(Vector2(0.0, 40.0)) < 0.01, "T10: o destino não muda no recálculo")


func _check_derived_layout() -> void:
	print("-- Faixas derivadas")
	var road := {"id": 9, "a": Vector2(0, 0), "b": Vector2(100, 0),
		"class": CityTypes.RoadClass.STREET, "width": 12.0, "lanes": 4,
		"one_way": false, "dir": Vector2.RIGHT}
	var l := RoadLanes.build_layout(road)
	var travel := 0
	var inside := true
	for lane in l:
		if lane["kind"] == RoadLanes.KIND_TRAVEL:
			travel += 1
			if absf(float(lane["offset"])) + float(lane["width"]) * 0.5 > 6.01:
				inside = false
	_check(travel == 4 and inside, "Via sem layout: 2 faixas por sentido dentro dos 12 m")
	road["one_way"] = true
	road["lanes"] = 3
	l = RoadLanes.build_layout(road)
	var dirs := {}
	for lane in l:
		dirs[int(lane["dir"])] = true
	_check(l.size() == 3 and dirs.size() == 1, "Mão única derivada: 3 faixas, todas no mesmo sentido")


# ------------------------------------- Traços de faixa e prédios do mapa ----
# Change `restyle-map-gta-dark`: geometria compartilhada pelos dois mapas.

func _check_markings(g: RoadGraph) -> void:
	print("-- Marcações do mapa (faixas e prédios) --")
	var data := g.map_data()
	var lanes := RoadLanes.new()
	lanes.setup(data)
	var mk := MapMarkings.new()
	mk.setup(data, lanes)
	var avenue: Dictionary = data.roads[0]
	var street: Dictionary = data.roads[1]
	var ave_half := lanes.half_extent(avenue)
	var str_half := lanes.half_extent(street)
	# Avenida: 3 faixas por sentido → 2 linhas tracejadas por lado (|z| ≈ 7,6 e
	# 10,6); canteiro → sem linha central.
	var ave_lats := {}
	var ave_dashes := 0
	var str_dashes := 0
	for seg in mk.dashes:
		var p: Vector2 = seg[0]
		var q: Vector2 = seg[1]
		if is_equal_approx(p.y, q.y):
			ave_dashes += 1
			ave_lats[snappedf(p.y, 0.1)] = true
		else:
			str_dashes += 1
	_check(ave_lats.size() == 4 and ave_dashes > 10,
		"Avenida: traços entre as 3 faixas de cada sentido (%d linhas, %d traços)" % [ave_lats.size(), ave_dashes])
	_check(str_dashes == 0, "Rua de mão dupla com 1 faixa por sentido: sem tracejado")
	var ave_centre := 0
	var str_centre := 0
	for seg in mk.centre_lines:
		if is_equal_approx((seg[0] as Vector2).y, (seg[1] as Vector2).y):
			ave_centre += 1
		elif is_zero_approx((seg[0] as Vector2).x):
			str_centre += 1
	_check(ave_centre == 0, "Avenida com canteiro: sem linha central")
	_check(str_centre == 2, "Rua: linha central contínua nos dois trechos (%d)" % str_centre)
	# Nenhum ponto no cruzamento nem no canteiro; traço de 3 m.
	var bad := 0
	var lens_ok := true
	var all_segs: Array = mk.dashes + mk.centre_lines
	for seg in all_segs:
		for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var p: Vector2 = (seg[0] as Vector2).lerp(seg[1], t)
			var in_box := absf(p.x) < str_half - 0.01 and absf(p.y) < ave_half - 0.01
			var on_median := absf(p.y) < 3.0 and absf(p.x) > str_half
			if in_box or on_median or not lanes.is_drivable(p):
				bad += 1
	for seg in mk.dashes:
		lens_ok = lens_ok and (seg[0] as Vector2).distance_to(seg[1]) <= MapMarkings.DASH_M + 0.001
	_check(bad == 0, "Marcações fora do cruzamento e do canteiro, sobre a pista (%d pontos ruins)" % bad)
	_check(lens_ok, "Traços com no máximo %.0f m" % MapMarkings.DASH_M)
	# Prédios: pegadas dos lotes e consulta por balde = força bruta.
	_check(mk.buildings.size() == data.buildings.size() and mk.buildings.size() > 8,
		"Pegadas planas de todos os prédios do cenário (%d)" % mk.buildings.size())
	var same := true
	for view in [Rect2(-60, -60, 120, 120), Rect2(10, 10, 30, 25), Rect2(-45, 5, 20, 40),
			Rect2(200, 200, 10, 10)]:
		var fast := mk.buildings_in(view)
		var brute: Array[Rect2] = []
		for r in mk.buildings:
			if r.intersects(view):
				brute.append(r)
		same = same and fast.size() == brute.size()
		for r in brute:
			same = same and fast.has(r)
	_check(same, "Prédios na tela pela grade de baldes = força bruta")
	var on_road := 0
	for r in mk.buildings:
		for c in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]:
			if lanes.is_drivable(c):
				on_road += 1
	_check(on_road == 0, "Nenhuma pegada de prédio sobre a pista")


# --------------------------------------------------- Chegada ao destino ----

func _check_arrival(g: RoadGraph) -> void:
	print("-- Chegada ao destino --")
	var gps := _router(g)
	_check(not gps.has_arrived(Vector3.ZERO), "Sem destino, nunca 'chegou'")
	# Lugar (porta): o pino fica na porta.
	gps.set_destination(Vector3(-30, 0.1, 12.1), _door(Vector2(0.0, 40.0)))
	var pin := gps.destination_point()
	_check(gps.has_arrived(Vector3(pin.x + 5.0, 0.1, pin.y)), "Lugar: a 5 m do pino já chegou")
	_check(not gps.has_arrived(Vector3(pin.x + 10.0, 0.1, pin.y)), "Lugar: a 10 m do pino ainda não chegou")
	_check(not gps.has_arrived(Vector3(-30, 0.1, 12.1)), "Lugar: na origem, longe, não chegou")
	# Destino livre: o pino é o fim da rota na pista.
	gps.set_destination(Vector3(-30, 0.1, 6.0), {"name": "L", "pos": Vector3(20.0, 0.0, 30.0), "free": true})
	var fpin := gps.destination_point()
	_check(gps.has_arrived(Vector3(fpin.x, 0.1, fpin.y + 5.0)), "Destino livre: a 5 m do pino já chegou")
	_check(not gps.has_arrived(Vector3(fpin.x, 0.1, fpin.y + 10.0)), "Destino livre: a 10 m ainda não chegou")
	_check(GpsRouter.ARRIVAL_RADIUS_M == 6.0, "Raio de chegada de 6 m")
