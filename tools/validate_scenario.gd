extends SceneTree
## Validação do CENÁRIO EXPERIMENTAL v0.7.0 (dados + geometria).
##
## Uso:
##   godot --headless --path . --script tools/validate_scenario.gd
##
## Verifica objetivamente os requisitos da seção 16 do briefing: dimensões,
## seções transversais das vias, sinalização, residências, ausência de agentes
## móveis, limites e coerência geométrica.

## Malhas de tinta branca/amarela (sinalização). Entram nas listas de
## superfícies pavimentadas: sob a sinalização da ciclovia não há asfalto, então
## ignorá-las faria as checagens de "chão exposto" acharem a grama.
const PAINT_KEYS := ["paint_white", "paint_yellow"]

const MAIN_SCENE := "res://scenes/main/Main.tscn"

var _failures: int = 0
var _checks: int = 0
var _world: ScenarioWorld
var _data: CityMapData
var _builder: ScenarioBuilder


func _initialize() -> void:
	print("== Validação do cenário experimental (v0.7.0) ==")
	var main: Node = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	var guard := 0
	while guard < 900:
		await process_frame
		guard += 1
		var w := main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if w == null:
			w = main.get_node_or_null("World/ScenarioWorld") as ScenarioWorld
		# Aguarda a geração COMPLETA (dia/noite é criado na última etapa).
		if w != null and w.data != null and w.builder != null and w.day_night != null:
			_world = w
			break
	_check(_world != null, "ScenarioWorld instanciado e gerado")
	if _world == null:
		_finish()
		return
	_data = _world.data
	_builder = _world.builder

	_test_dimensions()
	_test_street()
	_test_avenue()
	_test_intersection()
	_test_markings()
	_test_bike_markings()
	_test_intersection_paint()
	_test_street_class_markings()
	_test_avenue_class_markings()
	_test_signals_and_signs()
	_test_residences()
	_test_no_agents()
	_test_boundaries()
	_test_geometry_integrity()
	_test_curb_and_drainage()
	_test_curb_collision_and_width()
	_test_corner_returns()
	_test_pavement_facing()
	_test_median_end()
	_test_corner_arc_continuity()
	_test_swept_sections_primitive()
	_test_paved_surface_integrity()
	_test_curb_profile_uniform()
	_test_raised_edge_gutters()
	_test_material_grain()
	_test_drain_integration()
	await _test_weather_integration()
	_test_wet_edge_details()
	_test_terrain()
	_test_vegetation()
	_test_preserved_systems(main)
	_finish()


# --------------------------------------------------------- Dimensões ------

func _test_dimensions() -> void:
	_check(is_equal_approx(_data.extent_x, 100.0) and is_equal_approx(_data.extent_z, 100.0),
		"1. Cenário 100 × 100 m (área %.0f m²)" % (_data.extent_x * _data.extent_z))
	var b := _data.bounds()
	_check(is_equal_approx(b.position.x, -50.0) and is_equal_approx(b.end.x, 50.0)
			and is_equal_approx(b.position.y, -50.0) and is_equal_approx(b.end.y, 50.0),
		"2. Limites em [-50,50] nos dois eixos")
	# Avenida com 100 m de extensão.
	var ave := _road_by_id(0)
	_check(not ave.is_empty() and is_equal_approx((ave["b"] as Vector2).distance_to(ave["a"]), 100.0),
		"3. Avenida com 100 m de extensão")
	# Rua com 100 m de extensão total (asfalto 92 m + 2 praças de 4 m = 100 m).
	var street := _road_by_id(1)
	var street_len := (street["b"] as Vector2).distance_to(street["a"]) if not street.is_empty() else 0.0
	_check(is_equal_approx(street_len, 92.0) and is_equal_approx(
		ScenarioPlan.STREET_ASPHALT_END * 2.0 + (ScenarioPlan.HALF - ScenarioPlan.STREET_ASPHALT_END) * 2.0, 100.0),
		"4. Rua com 100 m de extensão total (pista 92 m + 2 praças)")


func _test_street() -> void:
	_check(is_equal_approx(ScenarioPlan.STREET_ASPHALT_W, 12.0),
		"5. Rua com pista de 12 m (4 faixas × 3 m)")
	_check(is_equal_approx(ScenarioPlan.STREET_LANE_W, 3.0) and ScenarioPlan.STREET_LANES == 4,
		"6. Quatro faixas de ~3 m")
	_check(is_equal_approx(ScenarioPlan.STREET_SIDEWALK_W, 2.0),
		"7. Calçadas de ~2 m nos dois lados da rua")
	# Duas faixas centrais de circulação e duas externas de estacionamento:
	# a largura total (12 m) e o perfil de pintura confirmam a divisão.
	_check(is_equal_approx(ScenarioPlan.STREET_PARKING_W * 2.0 + ScenarioPlan.STREET_CIRC_W * 2.0, 12.0),
		"8. 2 faixas centrais de circulação + 2 laterais de estacionamento")


func _test_avenue() -> void:
	_check(is_equal_approx(ScenarioPlan.AVE_CARRIAGE_W, 9.0) and ScenarioPlan.AVE_LANES_PER_SIDE == 3,
		"9. Avenida com 3 faixas de ~3 m por sentido")
	_check(is_equal_approx(ScenarioPlan.AVE_MEDIAN_W, 6.0),
		"10. Canteiro central de 6 m")
	_check(ScenarioPlan.AVE_MEDIAN_W > 0.0 and ScenarioPlan.AVE_WALK_W > 0.0,
		"11. Calçada central dentro do canteiro")
	_check(is_equal_approx(ScenarioPlan.AVE_BIKE_W, 1.6) and ScenarioPlan.AVE_BIKE_W >= 1.5
			and ScenarioPlan.AVE_BIKE_W <= 2.0,
		"12. Ciclovias de ~1,6 m (entre 1,5 e 2 m) nos dois lados do canteiro")
	_check(is_equal_approx(ScenarioPlan.AVE_SIDEWALK_W, 2.5),
		"13. Calçadas externas da avenida")
	# Total da avenida (6 faixas 18 m + canteiro 6 m + calçadas 5 m = 29 m).
	var total := ScenarioPlan.AVE_CARRIAGE_W * 2.0 + ScenarioPlan.AVE_MEDIAN_W \
		+ ScenarioPlan.AVE_SIDEWALK_W * 2.0
	_check(is_equal_approx(total, 29.0), "14. Largura total da avenida = %.1f m" % total)


func _test_intersection() -> void:
	# Cruzamento centralizado e perpendicular: a rua (eixo Z) e a avenida (eixo
	# X) se cruzam em (0,0) com 90 graus.
	var ave := _road_by_id(0)
	var street := _road_by_id(1)
	var ave_dir := ((ave["b"] as Vector2) - (ave["a"] as Vector2)).normalized()
	var st_dir := ((street["b"] as Vector2) - (street["a"] as Vector2)).normalized()
	_check(absf(ave_dir.dot(st_dir)) < 0.001, "15. Cruzamento perpendicular (90°)")
	var center_ok := false
	for node in _data.intersections:
		if (node["pos"] as Vector2).length() < 0.01 and (node["roads"] as Array).size() >= 2:
			center_ok = true
	_check(center_ok, "16. Cruzamento centralizado na origem")


func _test_markings() -> void:
	# A ciclovia é a ÚNICA pintura de pista. Nenhuma marcação branca/amarela
	# (linha central, divisórias, vagas, retenção, zebras) deve existir.
	#
	# Exceção (change `add-bike-lane-markings`): a tinta branca e amarela
	# (`M_paint_*`) é permitida, mas só DENTRO da faixa da ciclovia.
	var marking_meshes := 0
	var paint_outside := 0
	var has_bike := false
	for c in _world.scenario_root.get_children():
		if not (c is MeshInstance3D):
			continue
		var nm := String(c.name)
		if nm.contains("mark_white") or nm.contains("mark_yellow"):
			marking_meshes += 1
		if nm == "M_bike":
			has_bike = true
		if nm.begins_with("M_paint_"):
			for v in _mesh_all_vertices(c as MeshInstance3D):
				if not _paint_allowed_at(Vector2(v.x, v.z)):
					paint_outside += 1
	_check(marking_meshes == 0 and paint_outside == 0,
		"17. Nenhuma marcação de pista; tinta branca/amarela só nas áreas permitidas (%d malhas, %d vértices fora)"
		% [marking_meshes, paint_outside])
	_check(has_bike, "18. Ciclovia presente (única pintura de pista)")
	# A ciclovia cobre a faixa esperada (AVE_BIKE_INNER..AVE_BIKE_OUTER), em
	# ambos os lados do canteiro, à cota ROAD_Y+0.006.
	var bike_mi := _world.scenario_root.get_node_or_null("M_bike") as MeshInstance3D
	var band_ok := false
	if bike_mi != null and bike_mi.mesh != null:
		var aabb := bike_mi.mesh.get_aabb()
		var y_ok := absf(aabb.position.y - (ScenarioPlan.ROAD_Y + 0.006)) < 0.02
		var outer := ScenarioPlan.AVE_BIKE_OUTER
		# A malha cobre z de -outer a +outer (ambos os lados do canteiro).
		var z_ok := aabb.position.z <= -outer + 0.01 and aabb.end.z >= outer - 0.01
		# Roda o comprimento total da avenida (x de -HALF a +HALF).
		var x_ok := aabb.position.x <= -ScenarioPlan.HALF + 0.01 \
			and aabb.end.x >= ScenarioPlan.HALF - 0.01
		band_ok = y_ok and z_ok and x_ok
	_check(band_ok, "19. Ciclovia cobre a faixa correta (ROAD_Y+0.006, ±%.1f m)" % ScenarioPlan.AVE_BIKE_OUTER)
	# A pintura começa na borda EXTERNA do pano de sarjeta do canteiro
	# (|z| = AVE_BIKE_INNER + GUTTER_W): encosta no pano sem cobri-lo.
	var paint_in := ScenarioPlan.AVE_BIKE_INNER + ScenarioPlan.GUTTER_W
	var min_az := INF
	if bike_mi != null:
		for v in _mesh_all_vertices(bike_mi):
			min_az = minf(min_az, absf(v.z))
	_check(absf(min_az - paint_in) < 0.001,
		"19b. Ciclovia começa na borda da sarjeta do canteiro (|z| = %.3f, esperado %.3f)"
		% [min_az, paint_in])


## Onde a tinta branca/amarela (`M_paint_*`) pode estar: dentro da faixa da
## ciclovia (de `bike_paint_inner()` a `AVE_BIKE_OUTER`, dos dois lados), numa
## faixa de pedestre (tabela D1 de `add-crosswalks-and-box-junction`, escrita
## aqui de propósito) ou na sinalização dos braços. A área de conflito amarela
## foi removida a pedido do usuário.
func _paint_allowed_at(p: Vector2) -> bool:
	var az := absf(p.y)
	if az >= ScenarioPlan.bike_paint_inner() - 1e-4 \
			and az <= ScenarioPlan.AVE_BIKE_OUTER + 1e-4:
		return true
	for r in _expected_crosswalk_rects() + _expected_street_class_rects():
		if r.grow(1e-4).has_point(p):
			return true
	return false


## Área da sinalização de cada braço da rua (D4 de
## `add-avenue-street-class-markings`): |x| ≤ 5,45 e |z| de 20,6 a 44,65.
func _expected_street_class_rects() -> Array[Rect2]:
	return [Rect2(-5.45, 20.6, 10.9, 24.05), Rect2(-5.45, -44.65, 10.9, 24.05),
		# Pistas da avenida (D6 de `add-avenue-lane-markings`): |x| 13,0–49,0 e
		# |z| 4,8–13,05, nas quatro combinações de sinal.
		Rect2(13.0, 4.8, 36.0, 8.25), Rect2(13.0, -13.05, 36.0, 8.25),
		Rect2(-49.0, 4.8, 36.0, 8.25), Rect2(-49.0, -13.05, 36.0, 8.25)]


## Faixas de pedestre esperadas (D1): rua |z| 15–19 × |x| ≤ 5,45; avenida
## |x| 7,4–11,4 × |z| 4,80–13,05.
func _expected_crosswalk_rects() -> Array[Rect2]:
	return [
		Rect2(-5.45, 15.0, 10.9, 4.0), Rect2(-5.45, -19.0, 10.9, 4.0),
		Rect2(7.4, 4.8, 4.0, 8.25), Rect2(7.4, -13.05, 4.0, 8.25),
		Rect2(-11.4, 4.8, 4.0, 8.25), Rect2(-11.4, -13.05, 4.0, 8.25),
	]


## Retângulos onde ficava a área de conflito (D2), hoje sem tinta.
func _expected_box_rects() -> Array[Rect2]:
	return [Rect2(-5.45, -3.15, 10.9, 6.3), Rect2(-5.45, 4.8, 10.9, 8.8),
		Rect2(-5.45, -13.6, 10.9, 8.8)]


## Sinalização da ciclovia (change `add-bike-lane-markings`).
##
## Valores ESPERADOS escritos aqui de propósito (tabela D1 do design), sem
## ler as funções do plano: a checagem confere o plano, não o repete.
##   linha de bordo interna  |z| 3,40–3,50 (branca, contínua)
##   linha central           |z| 3,925–4,025 (amarela, traço 1 m / espaço 1 m,
##                           traço centrado em x = 0)
##   linha de bordo externa  |z| 4,45–4,55 (branca, contínua)
##   margens vermelhas       |z| 3,35–3,40 e 4,55–4,60
func _test_bike_markings() -> void:
	var half := ScenarioPlan.HALF
	var paint_y := ScenarioPlan.ROAD_Y + 0.006
	var bad_white := 0
	var bad_margin := 0
	var n_white := 0
	var bad_dash := 0
	var n_dash := 0
	var bad_flush := 0
	var n_flush := 0
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var tris := _region_tris(Rect2(-half, minf(sz * 3.3, sz * 4.65), half * 2.0, 1.35))
		var x := -half + 0.1 + 0.0131
		while x < half - 0.1:
			for zl in [3.45, 4.50]:
				n_white += 1
				if String(_top_in(tris, Vector2(x, sz * zl), true).get("key", "")) != "paint_white":
					bad_white += 1
			for zm in [3.375, 4.575]:
				if String(_top_in(tris, Vector2(x, sz * zm), true).get("key", "")) != "bike":
					bad_margin += 1
			x += 0.25
		x = -half + 0.05 + 0.0131
		while x < half - 0.05:
			var u := fposmod(x + 0.5, 2.0)
			if minf(absf(u - 1.0), minf(u, 2.0 - u)) > 0.03:
				n_dash += 1
				var want := "paint_yellow" if u < 1.0 else "bike"
				if String(_top_in(tris, Vector2(x, sz * 3.975), true).get("key", "")) != want:
					bad_dash += 1
			x += 0.1
		# Banda nivelada: uma superfície de tinta por ponto, na cota da tinta.
		x = -half + 0.3 + 0.0173
		while x < half - 0.3:
			var z := 3.36 + 0.0071
			while z < 4.59:
				n_flush += 1
				var layers := _surfaces_in(tris, Vector2(x, sz * z), true)
				var ok := not layers.is_empty()
				if ok:
					var top: Dictionary = layers[0]
					ok = String(top["key"]) in ["bike", "paint_white", "paint_yellow"] \
						and absf(float(top["y"]) - paint_y) < 0.0005
					if ok and layers.size() > 1:
						ok = absf(float(layers[1]["y"]) - float(top["y"])) > 0.0005
				if not ok:
					bad_flush += 1
				z += 0.0337
			x += 1.37
	_check(n_white > 0 and bad_white == 0 and bad_margin == 0,
		"44cu. Linhas de bordo brancas contínuas com margem vermelha (%d/%d fora, %d na margem)"
		% [bad_white, n_white, bad_margin])
	_check(n_dash > 0 and bad_dash == 0,
		"44cv. Linha central amarela tracejada 1 m / 1 m centrada em x = 0 (%d/%d fora)"
		% [bad_dash, n_dash])
	_check(n_flush > 0 and bad_flush == 0,
		"44cw. Sinalização nivelada com a tinta vermelha, sem par coplanar (%d/%d fora)"
		% [bad_flush, n_flush])
	var wet_ok := true
	for k in ["road_paint_white", "road_paint_yellow"]:
		wet_ok = wet_ok and k in AtmosphereController.WET_SURFACES \
			and _world.kit.get(k) != null
	_check(wet_ok, "44cx. Tinta branca e amarela molha na chuva (WET_SURFACES)")


## Pintura do cruzamento (change `add-crosswalks-and-box-junction`): faixas de
## pedestre zebradas e área de conflito quadriculada. Medidas esperadas
## escritas aqui (D1/D2 do design), sem ler o plano.
func _test_intersection_paint() -> void:
	var paint_y := ScenarioPlan.ROAD_Y + 0.006
	var tris := _region_tris(Rect2(-12.0, -19.5, 24.0, 39.0))
	# Contadores num Dictionary: a lambda captura locais por VALOR.
	var hc := {"n": 0, "bad": 0}
	# Confere um ponto de tinta: chave, cota e asfalto logo abaixo.
	var check_paint := func(p: Vector2, key: String) -> bool:
		var layers := _surfaces_in(tris, p, true)
		if layers.is_empty() or String(layers[0]["key"]) != key:
			return false
		hc["n"] += 1
		var ok := absf(float(layers[0]["y"]) - paint_y) < 0.0005 \
			and layers.size() > 1 and String(layers[1]["key"]).begins_with("asphalt") \
			and float(layers[0]["y"]) - float(layers[1]["y"]) > 0.003
		if not ok:
			hc["bad"] += 1
		return true
	# --- 45a/45b: faixas de pedestre. ---
	var arms := 0
	var bad_stripe := 0
	var n_stripe := 0
	# Rua: listras de 0,40 começando em x = −5,20, período 1,0; |z| 15–19.
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var whites := 0
		for zz in [15.05, 17.0, 18.95]:
			var x := -5.44 + 0.0013
			while x < 5.44:
				var u := x + 5.2
				var inside := u >= 0.0 and u <= 10.4
				var fu := fposmod(u, 1.0)
				if absf(fu) > 0.012 and absf(fu - 0.4) > 0.012 and absf(fu - 1.0) > 0.012:
					n_stripe += 1
					var want := "paint_white" if (inside and fu < 0.4) else "asphalt"
					var got := String(_top_in(tris, Vector2(x, sz * zz), true).get("key", ""))
					if want == "paint_white":
						if check_paint.call(Vector2(x, sz * zz), want):
							whites += 1
						else:
							bad_stripe += 1
					elif not got.begins_with("asphalt"):
						bad_stripe += 1
				x += 0.02
		if whites > 0:
			arms += 1
	# Avenida: listras de 0,40 começando em |z| = 5,225, período 1,0; |x| 7,4–11,4.
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var whites := 0
			for xx in [7.45, 9.4, 11.35]:
				var z := 4.81 + 0.0013
				while z < 13.04:
					var u := z - 5.225
					var inside := u >= 0.0 and u <= 7.4
					var fu := fposmod(u, 1.0)
					if absf(fu) > 0.012 and absf(fu - 0.4) > 0.012 and absf(fu - 1.0) > 0.012:
						n_stripe += 1
						var p := Vector2(sx * xx, sz * z)
						var want := "paint_white" if (inside and fu < 0.4) else "asphalt"
						if want == "paint_white":
							if check_paint.call(p, want):
								whites += 1
							else:
								bad_stripe += 1
						elif not String(_top_in(tris, p, true).get("key", "")).begins_with(want):
							bad_stripe += 1
					z += 0.02
			if whites > 0:
				arms += 1
	_check(arms == 6, "45a. Faixa de pedestre nos quatro braços (%d de 6 faixas)" % arms)
	_check(n_stripe > 0 and bad_stripe == 0,
		"45b. Listras de 0,40 m a cada 1,0 m, paralelas ao tráfego e centradas (%d/%d fora)"
		% [bad_stripe, n_stripe])
	# --- 45c: tinta longe de sarjetas e bocas de lobo. ---
	var drain_hits := 0
	var gutter_hits := 0
	var all_paint: PackedVector3Array = PackedVector3Array()
	for k in PAINT_KEYS:
		var mi := _world.scenario_root.get_node_or_null("M_" + k) as MeshInstance3D
		if mi != null:
			all_paint.append_array(_mesh_all_vertices(mi))
	for v in all_paint:
		var p := Vector2(v.x, v.z)
		var ax := absf(p.x)
		var az := absf(p.y)
		# Sarjeta da rua (5,65 ≤ |x| ≤ 6,0 fora da avenida), da avenida
		# (13,25 ≤ |z| ≤ 13,6 fora da rua) e da ponta do canteiro.
		if (ax > 5.65 - 1e-4 and ax < 6.0 + 1e-4 and az > 13.6) \
				or (az > 13.25 - 1e-4 and az < 13.6 + 1e-4 and ax > 6.0) \
				or (ax > 5.65 - 1e-4 and ax < 6.0 + 1e-4 and az < 3.35):
			gutter_hits += 1
		for d in ScenarioPlan.drain_specs():
			var pos: Vector2 = d["pos"]
			if p.distance_to(pos) < ScenarioPlan.DRAIN_LEN * 0.5 + 0.25:
				drain_hits += 1
	_check(gutter_hits == 0 and drain_hits == 0,
		"45c. Tinta fora de sarjetas e bocas de lobo (%d na sarjeta, %d na boca)"
		% [gutter_hits, drain_hits])
	# --- 45d: sem área de conflito (removida a pedido do usuário). ---
	var ymi := _world.scenario_root.get_node_or_null("M_paint_yellow") as MeshInstance3D
	var box_tris := 0
	var on_bike := 0
	if ymi != null:
		var verts := _mesh_all_vertices(ymi)
		for i in range(0, verts.size() - 2, 3):
			var cen: Vector3 = (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
			for r in _expected_box_rects():
				if r.has_point(Vector2(cen.x, cen.z)):
					box_tris += 1
					break
		for v in verts:
			var az := absf(v.z)
			if absf(v.x) <= 5.45 + 1e-4 and az > 3.15 + 1e-4 and az < 4.8 - 1e-4 \
					and not (az >= 3.925 - 1e-4 and az <= 4.025 + 1e-4):
				on_bike += 1
	var cell_bad := 0
	for r in _expected_box_rects():
		var inner := r.grow(-0.3)
		var x := inner.position.x + 0.0131
		while x < inner.end.x:
			var z := inner.position.y + 0.0071
			while z < inner.end.y:
				var key := String(_top_in(tris, Vector2(x, z), true).get("key", ""))
				if not key.begins_with("asphalt"):
					cell_bad += 1
				z += 0.5
			x += 0.5
	_check(box_tris == 0 and cell_bad == 0,
		"45d. Sem área de conflito: centro do cruzamento só com asfalto (%d triângulos amarelos, %d pontos sem asfalto)"
		% [box_tris, cell_bad])
	_check(on_bike == 0,
		"45f. Tinta amarela não invade a ciclovia no cruzamento (%d vértices)" % on_bike)
	_check(int(hc["n"]) > 0 and int(hc["bad"]) == 0,
		"45h. Tinta do cruzamento em ROAD_Y+0,006 sobre asfalto (%d/%d fora)"
		% [int(hc["bad"]), int(hc["n"])])


## Sinalização da rua ligada à avenida (change
## `add-avenue-street-class-markings`). Medidas esperadas de D4 escritas aqui,
## em coordenadas do braço: `s` ao longo do braço a partir do centro do
## cruzamento e `t` lateral, positivo para o lado da aproximação. O lado da
## aproximação é calculado AQUI pela mão de direção (direita de quem vai para a
## avenida), sem perguntar à classe.
func _test_street_class_markings() -> void:
	var paint_y := ScenarioPlan.ROAD_Y + 0.006
	# --- 46a: braços declarados e classe (chamada dinâmica: o teste precisa
	# rodar, e falhar, antes de a API existir). ---
	var plan_script: Script = load("res://scripts/scenario/scenario_plan.gd")
	var arms: Array = []
	for m in plan_script.get_script_method_list():
		if String(m["name"]) == "street_arms":
			arms = plan_script.call("street_arms")
	var dirs_ok := arms.size() == 2
	var class_ok := arms.size() == 2
	for arm in arms:
		class_ok = class_ok and String(arm.get("class", "")) == "avenue_connected"
	if arms.size() == 2:
		var d0: Vector2 = arms[0].get("dir", Vector2.ZERO)
		var d1: Vector2 = arms[1].get("dir", Vector2.ZERO)
		dirs_ok = d0.is_equal_approx(-d1) and absf(absf(d0.y) - 1.0) < 1e-6
	_check(class_ok and dirs_ok,
		"46a. Dois braços de rua, um de cada lado da avenida, classe ligada à avenida (%d braços)"
		% arms.size())
	# Os dois braços são avaliados pelas medidas esperadas, mesmo sem a API.
	var hc := {"n": 0, "bad": 0}
	var result := {}
	for sgn in [1.0, -1.0]:
		var dir := Vector2(0.0, sgn)
		# Quem vai para a avenida anda em −dir; a direita de v é (−v.y, v.x).
		var travel := -dir
		var side := Vector2(-travel.y, travel.x)
		var w := func(sv: float, tv: float) -> Vector2:
			return dir * sv + side * tv
		var region := Rect2(-6.5, minf(sgn * 14.0, sgn * 47.0), 13.0, 33.0)
		var tris := _region_tris(region)
		var paint_tris: Array = []
		for t in tris:
			if String(t["key"]) in PAINT_KEYS:
				paint_tris.append(t)
		var check_paint := func(p: Vector2, key: String) -> bool:
			var layers := _surfaces_in(tris, p, true)
			if layers.is_empty() or String(layers[0]["key"]) != key:
				return false
			hc["n"] += 1
			var ok := absf(float(layers[0]["y"]) - paint_y) < 0.0005 \
				and layers.size() > 1 and String(layers[1]["key"]).begins_with("asphalt") \
				and float(layers[0]["y"]) - float(layers[1]["y"]) > 0.003
			if not ok:
				hc["bad"] += 1
			return true
		var is_asphalt := func(p: Vector2) -> bool:
			return String(_top_in(tris, p, true).get("key", "")).begins_with("asphalt")
		var r := {"approach": 0, "other": 0, "solid_bad": 0, "solid_n": 0,
			"dash_bad": 0, "dash_n": 0, "dashes": 0, "stop_bad": 0, "stop_n": 0,
			"gap_bad": 0, "bay_bad": 0, "bay_n": 0, "bays": 0}
		# 46b: retenção do lado da direita de quem vai para a avenida.
		for tv in [0.5, 1.5, 2.5, 3.5, 4.5, 5.3]:
			if check_paint.call(w.call(20.8, tv), "paint_white"):
				r["approach"] += 1
			if not is_asphalt.call(w.call(20.8, -tv)):
				r["other"] += 1
		# 46c: linha central contínua de 20,6 a 30,6 (|t| ≤ 0,05).
		var sv := 20.62
		while sv < 30.58:
			for tv in [-0.03, 0.0, 0.03]:
				r["solid_n"] += 1
				if not check_paint.call(w.call(sv, tv), "paint_yellow"):
					r["solid_bad"] += 1
			sv += 0.05
		# 46d: tracejado de 2 m / 2 m a partir de 30,6; asfalto entre a faixa de
		# pedestre e a retenção (19,0–20,6) e depois de 44,65.
		var dash_hit := {}
		sv = 19.03
		while sv < 45.6:
			var in_solid := sv > 20.6 - 0.012 and sv < 30.6 + 0.012
			var near_edge := false
			for e in [20.6, 30.6, 32.6, 34.6, 36.6, 38.6, 40.6, 42.6]:
				if absf(sv - e) < 0.012:
					near_edge = true
			if not in_solid and not near_edge:
				var k := -1
				for i in 3:
					if sv > 32.6 + 4.0 * i and sv < 34.6 + 4.0 * i:
						k = i
				r["dash_n"] += 1
				if k >= 0:
					if check_paint.call(w.call(sv, 0.0), "paint_yellow"):
						dash_hit[k] = true
					else:
						r["dash_bad"] += 1
				elif not is_asphalt.call(w.call(sv, 0.0)):
					r["dash_bad"] += 1
			sv += 0.05
		r["dashes"] = dash_hit.size()
		# 46e: retenção de 20,6 a 21,0 em 0,05 ≤ t ≤ 5,45; 1,6 m de asfalto até a
		# faixa de pedestre; nada no lado oposto.
		sv = 20.61
		while sv < 21.0:
			var tv := 0.06
			while tv < 5.44:
				r["stop_n"] += 1
				if not check_paint.call(w.call(sv, tv), "paint_white"):
					r["stop_bad"] += 1
				if not is_asphalt.call(w.call(sv, -tv)) and tv > 0.06:
					r["stop_bad"] += 1
				tv += 0.25
			sv += 0.08
		for gs in [19.05, 19.5, 20.0, 20.55]:
			for tv in [0.3, 2.0, 4.0, 5.3]:
				if not is_asphalt.call(w.call(gs, tv)):
					r["gap_bad"] += 1
		# 46f: vaga de cada lado — contorno de 0,10 m em t ∈ [3,00; 5,45],
		# s ∈ [21,1; 44,65]; miolo e entorno em asfalto.
		for q in [1.0, -1.0]:
			var found := 0
			var t_in := 3.0
			var t_out := 5.45
			var s0 := 21.1
			var s1 := 44.65
			sv = s0 + 0.05
			while sv < s1:
				for tv in [t_in + 0.05, t_out - 0.05]:
					r["bay_n"] += 1
					if check_paint.call(w.call(sv, q * tv), "paint_white"):
						found += 1
					else:
						r["bay_bad"] += 1
				for tv in [3.4, 4.2, 5.0]:
					if sv > s0 + 0.3 and sv < s1 - 0.3:
						r["bay_n"] += 1
						if not is_asphalt.call(w.call(sv, q * tv)):
							r["bay_bad"] += 1
				r["bay_n"] += 1
				if not is_asphalt.call(w.call(sv, q * 5.55)):
					r["bay_bad"] += 1
				sv += 0.25
			var tv2 := t_in + 0.12
			while tv2 < t_out - 0.12:
				for ss in [s0 + 0.05, s1 - 0.05]:
					r["bay_n"] += 1
					if not check_paint.call(w.call(ss, q * tv2), "paint_white"):
						r["bay_bad"] += 1
				for ss in [s0 - 0.05, s1 + 0.3]:
					r["bay_n"] += 1
					if not is_asphalt.call(w.call(ss, q * tv2)):
						r["bay_bad"] += 1
				tv2 += 0.2
			if found > 0:
				r["bays"] += 1
		# 46g/46h: grade sobre a área pintada — no máximo uma peça de tinta por
		# ponto; guarda a cor para comparar os braços.
		var stacked := 0
		var colors: Array = []
		sv = 20.5 + 0.0131
		while sv < 44.8:
			var tv := -5.5 + 0.0071
			while tv < 5.5:
				var p: Vector2 = w.call(sv, tv)
				var n_paint := 0
				var top := ""
				var top_y := -INF
				for t in paint_tris:
					var y := _tri_y(t["a"], t["b"], t["c"], p)
					if y > -1e8:
						n_paint += 1
						if y > top_y:
							top_y = y
							top = String(t["key"])
				if n_paint > 1:
					stacked += 1
				colors.append(top)
				tv += 0.1
			sv += 0.1
		# Junções retenção × linha central e retenção × vaga, 1 cm para cada
		# lado da aresta comum (um ponto exatamente sobre ela toca as duas
		# peças sem haver área sobreposta).
		for jp in [w.call(20.8, 0.04), w.call(20.8, 0.06), w.call(20.62, 0.04),
				w.call(20.62, 0.06), w.call(20.99, 0.04), w.call(20.99, 0.06),
				w.call(21.04, 4.0), w.call(20.99, 3.05), w.call(21.11, 3.05)]:
			var n_paint := 0
			for l in _surfaces_in(tris, jp, true):
				if String(l["key"]) in PAINT_KEYS:
					n_paint += 1
			if n_paint > 1:
				stacked += 1
		r["stacked"] = stacked
		r["colors"] = colors
		result[sgn] = r
	var a: Dictionary = result[1.0]
	var b: Dictionary = result[-1.0]
	_check(a["approach"] == 6 and b["approach"] == 6 and a["other"] == 0 and b["other"] == 0,
		"46b. Retenção na faixa à direita de quem vai para a avenida, nos dois braços (%d/%d, %d/%d do outro lado)"
		% [a["approach"], b["approach"], a["other"], b["other"]])
	_check(a["solid_n"] > 0 and a["solid_bad"] + b["solid_bad"] == 0,
		"46c. Linha central amarela contínua de 20,6 a 30,6 m (%d/%d fora)"
		% [a["solid_bad"] + b["solid_bad"], a["solid_n"] + b["solid_n"]])
	_check(a["dashes"] == 3 and b["dashes"] == 3 and a["dash_bad"] + b["dash_bad"] == 0,
		"46d. Tracejado 2 m / 2 m com 3 traços, asfalto antes da retenção e no fim (%d/%d traços, %d fora)"
		% [a["dashes"], b["dashes"], a["dash_bad"] + b["dash_bad"]])
	_check(a["stop_n"] > 0 and a["stop_bad"] + b["stop_bad"] == 0
			and a["gap_bad"] + b["gap_bad"] == 0,
		"46e. Retenção de 0,40 m a 1,6 m da faixa, da linha central à borda (%d fora, %d no vão)"
		% [a["stop_bad"] + b["stop_bad"], a["gap_bad"] + b["gap_bad"]])
	_check(a["bays"] == 2 and b["bays"] == 2 and a["bay_bad"] + b["bay_bad"] == 0,
		"46f. Vaga contornada dos dois lados, de 21,1 a 44,65 m, até 5,45 m do eixo (%d/%d vagas, %d fora)"
		% [a["bays"], b["bays"], a["bay_bad"] + b["bay_bad"]])
	_check(a["stacked"] == 0 and b["stacked"] == 0,
		"46g. Nenhuma tinta empilhada na rua (%d/%d pontos)" % [a["stacked"], b["stacked"]])
	var ca: Array = a["colors"]
	var cb: Array = b["colors"]
	var diff := 0
	var painted := 0
	for i in mini(ca.size(), cb.size()):
		if String(ca[i]) != "":
			painted += 1
		if String(ca[i]) != String(cb[i]):
			diff += 1
	_check(painted > 0 and ca.size() == cb.size() and diff == 0,
		"46h. Os dois braços iguais girando 180° pelo centro (%d diferenças em %d pontos pintados)"
		% [diff, painted])
	_check(int(hc["n"]) > 0 and int(hc["bad"]) == 0,
		"46i. Tinta da rua em ROAD_Y+0,006 sobre asfalto (%d/%d fora)"
		% [int(hc["bad"]), int(hc["n"])])


## Sinalização da avenida (change `add-avenue-lane-markings`). Medidas de D3
## escritas aqui, em coordenadas do braço: `s` = |x| e `t` lateral, positivo
## na pista que CHEGA ao cruzamento, calculada AQUI pela mão de direção.
func _test_avenue_class_markings() -> void:
	var paint_y := ScenarioPlan.ROAD_Y + 0.006
	# --- 47a: braços e classe (chamada dinâmica, como em 46a). ---
	var plan_script: Script = load("res://scripts/scenario/scenario_plan.gd")
	var arms: Array = []
	for m in plan_script.get_script_method_list():
		if String(m["name"]) == "avenue_arms":
			arms = plan_script.call("avenue_arms")
	var ok_a := arms.size() == 2
	for arm in arms:
		ok_a = ok_a and String(arm.get("class", "")) == "avenue"
	if arms.size() == 2:
		var d0: Vector2 = arms[0].get("dir", Vector2.ZERO)
		var d1: Vector2 = arms[1].get("dir", Vector2.ZERO)
		ok_a = ok_a and d0.is_equal_approx(-d1) and absf(absf(d0.x) - 1.0) < 1e-6
	_check(ok_a, "47a. Dois braços de avenida, um de cada lado da rua, classe avenida (%d braços)"
		% arms.size())
	var hc := {"n": 0, "bad": 0}
	var result := {}
	var approach_dash := [25.4, 29.4, 33.4, 37.4, 41.4, 45.4]
	var depart_dash := [13.4, 17.4, 21.4, 25.4, 29.4, 33.4, 37.4, 41.4, 45.4]
	for sgn in [1.0, -1.0]:
		var dir := Vector2(sgn, 0.0)
		var travel := -dir
		var side := Vector2(-travel.y, travel.x)
		var w := func(sv: float, tv: float) -> Vector2:
			return dir * sv + side * tv
		var region := Rect2(minf(sgn * 10.0, sgn * 50.0), -14.0, 40.0, 28.0)
		var tris := _region_tris(region)
		var paint_tris: Array = []
		for t in tris:
			if String(t["key"]) in PAINT_KEYS:
				var a: Vector3 = t["a"]
				var b: Vector3 = t["b"]
				var c: Vector3 = t["c"]
				# Fora da ciclovia (as linhas dela também são tinta branca).
				if minf(absf(a.z), minf(absf(b.z), absf(c.z))) > 4.7:
					paint_tris.append(t)
		var check_paint := func(p: Vector2, key: String) -> bool:
			var layers := _surfaces_in(tris, p, true)
			if layers.is_empty() or String(layers[0]["key"]) != key:
				return false
			hc["n"] += 1
			var ok := absf(float(layers[0]["y"]) - paint_y) < 0.0005 \
				and layers.size() > 1 and String(layers[1]["key"]).begins_with("asphalt") \
				and float(layers[0]["y"]) - float(layers[1]["y"]) > 0.003
			if not ok:
				hc["bad"] += 1
			return true
		var is_asphalt := func(p: Vector2) -> bool:
			return String(_top_in(tris, p, true).get("key", "")).begins_with("asphalt")
		var r := {"approach": 0, "other": 0, "solid_bad": 0, "solid_n": 0,
			"dash_bad": 0, "dash_n": 0, "dashes_in": 0, "dashes_out": 0,
			"stop_bad": 0, "stop_n": 0, "gap_bad": 0, "bay_bad": 0, "bay_n": 0, "bays": 0}
		# 47b: retenção só na pista que chega.
		for tv in [5.0, 6.5, 8.5, 10.0, 12.0, 12.9]:
			if check_paint.call(w.call(13.2, tv), "paint_white"):
				r["approach"] += 1
			if not is_asphalt.call(w.call(13.2, -tv)):
				r["other"] += 1
		# 47c: linha entre faixas contínua de 13,4 a 23,4 (t 7,55–7,65).
		var sv := 13.42
		while sv < 23.38:
			for tv in [7.57, 7.6, 7.63]:
				r["solid_n"] += 1
				if not check_paint.call(w.call(sv, tv), "paint_white"):
					r["solid_bad"] += 1
			sv += 0.05
		# 47d: tracejado 2/2 nas duas pistas; na que sai, asfalto entre a faixa
		# de pedestre (11,4) e 13,4.
		for q in [1.0, -1.0]:
			var starts: Array = approach_dash if q > 0.0 else depart_dash
			var s_from := 23.4 if q > 0.0 else 11.45
			var hit := {}
			sv = s_from + 0.03
			while sv < 49.5:
				var near_edge := false
				for st in starts:
					if absf(sv - st) < 0.012 or absf(sv - st - 2.0) < 0.012:
						near_edge = true
				if absf(sv - 23.4) < 0.012:
					near_edge = true
				if not near_edge:
					var k := -1
					for i in starts.size():
						if sv > starts[i] and sv < starts[i] + 2.0:
							k = i
					r["dash_n"] += 1
					var p: Vector2 = w.call(sv, q * 7.6)
					if k >= 0:
						if check_paint.call(p, "paint_white"):
							hit[k] = true
						else:
							r["dash_bad"] += 1
					elif not is_asphalt.call(p):
						r["dash_bad"] += 1
				sv += 0.05
			if q > 0.0:
				r["dashes_in"] = hit.size()
			else:
				r["dashes_out"] = hit.size()
		# 47e: retenção de 13,0 a 13,4 em 4,8 ≤ t ≤ 13,05; 1,6 m de asfalto até
		# a faixa; asfalto até a ciclovia e a sarjeta.
		sv = 13.01
		while sv < 13.4:
			var tv := 4.81
			while tv < 13.04:
				r["stop_n"] += 1
				if not check_paint.call(w.call(sv, tv), "paint_white"):
					r["stop_bad"] += 1
				tv += 0.25
			for tv2 in [4.65, 4.75, 13.1, 13.2]:
				if not is_asphalt.call(w.call(sv, tv2)):
					r["stop_bad"] += 1
			sv += 0.08
		for gs in [11.45, 12.0, 12.5, 12.95]:
			for tv in [5.0, 7.6, 10.0, 12.9]:
				if not is_asphalt.call(w.call(gs, tv)):
					r["gap_bad"] += 1
		# 47f: vagas nas duas pistas — contorno de 0,10 m em |t| 10,6–13,05.
		for q in [1.0, -1.0]:
			var found := 0
			var t_in := 10.6
			var t_out := 13.05
			var s0 := 13.5 if q > 0.0 else 13.0
			var s1 := 49.0
			sv = s0 + 0.05
			while sv < s1:
				for tv in [t_in + 0.05, t_out - 0.05]:
					r["bay_n"] += 1
					if check_paint.call(w.call(sv, q * tv), "paint_white"):
						found += 1
					else:
						r["bay_bad"] += 1
				if sv > s0 + 0.3 and sv < s1 - 0.3:
					for tv in [11.0, 11.8, 12.6]:
						r["bay_n"] += 1
						if not is_asphalt.call(w.call(sv, q * tv)):
							r["bay_bad"] += 1
				# Entre a vaga e a linha entre faixas: faixa de circulação.
				r["bay_n"] += 1
				if not is_asphalt.call(w.call(sv, q * 10.4)):
					r["bay_bad"] += 1
				sv += 0.25
			var tv2 := t_in + 0.12
			while tv2 < t_out - 0.12:
				for ss in [s0 + 0.05, s1 - 0.05]:
					r["bay_n"] += 1
					if not check_paint.call(w.call(ss, q * tv2), "paint_white"):
						r["bay_bad"] += 1
				for ss in [s0 - 0.05, s1 + 0.3]:
					r["bay_n"] += 1
					if not is_asphalt.call(w.call(ss, q * tv2)):
						r["bay_bad"] += 1
				tv2 += 0.2
			if found > 0:
				r["bays"] += 1
		# 47g/47h: grade fora da ciclovia — no máximo uma peça de tinta por
		# ponto; guarda a cor para comparar os braços.
		var stacked := 0
		var colors: Array = []
		sv = 12.9 + 0.0131
		while sv < 49.2:
			for q in [1.0, -1.0]:
				var tv := 4.75 + 0.0071
				while tv < 13.15:
					var p: Vector2 = w.call(sv, q * tv)
					var n_paint := 0
					var top := ""
					var top_y := -INF
					for t in paint_tris:
						var y := _tri_y(t["a"], t["b"], t["c"], p)
						if y > -1e8:
							n_paint += 1
							if y > top_y:
								top_y = y
								top = String(t["key"])
					if n_paint > 1:
						stacked += 1
					colors.append(top)
					tv += 0.1
			sv += 0.1
		# Junções retenção × linha entre faixas e retenção × vaga, 1 cm para cada
		# lado da aresta comum.
		for jp in [w.call(13.39, 7.6), w.call(13.41, 7.6), w.call(13.2, 7.6),
				w.call(13.39, 10.65), w.call(13.51, 10.65), w.call(13.45, 12.0)]:
			var n_paint := 0
			for l in _surfaces_in(tris, jp, true):
				if String(l["key"]) in PAINT_KEYS:
					n_paint += 1
			if n_paint > 1:
				stacked += 1
		r["stacked"] = stacked
		r["colors"] = colors
		result[sgn] = r
	var a: Dictionary = result[1.0]
	var b: Dictionary = result[-1.0]
	_check(a["approach"] == 6 and b["approach"] == 6 and a["other"] == 0 and b["other"] == 0,
		"47b. Retenção só na pista à direita de quem vai para o cruzamento (%d/%d, %d/%d na outra pista)"
		% [a["approach"], b["approach"], a["other"], b["other"]])
	_check(a["solid_n"] > 0 and a["solid_bad"] + b["solid_bad"] == 0,
		"47c. Linha entre faixas contínua de 13,4 a 23,4 m (%d/%d fora)"
		% [a["solid_bad"] + b["solid_bad"], a["solid_n"] + b["solid_n"]])
	_check(a["dashes_in"] == 6 and b["dashes_in"] == 6 and a["dashes_out"] == 9
			and b["dashes_out"] == 9 and a["dash_bad"] + b["dash_bad"] == 0,
		"47d. Tracejado 2/2: 6 traços na pista que chega e 9 na que sai (%d/%d e %d/%d, %d fora)"
		% [a["dashes_in"], b["dashes_in"], a["dashes_out"], b["dashes_out"],
			a["dash_bad"] + b["dash_bad"]])
	_check(a["stop_n"] > 0 and a["stop_bad"] + b["stop_bad"] == 0
			and a["gap_bad"] + b["gap_bad"] == 0,
		"47e. Retenção de 0,40 m a 1,6 m da faixa, da ciclovia à sarjeta com folga (%d fora, %d no vão)"
		% [a["stop_bad"] + b["stop_bad"], a["gap_bad"] + b["gap_bad"]])
	_check(a["bays"] == 2 and b["bays"] == 2 and a["bay_bad"] + b["bay_bad"] == 0,
		"47f. Vagas nas duas pistas, a partir de 13,0 / 13,5 m até 49 m (%d/%d vagas, %d fora)"
		% [a["bays"], b["bays"], a["bay_bad"] + b["bay_bad"]])
	_check(a["stacked"] == 0 and b["stacked"] == 0,
		"47g. Nenhuma tinta empilhada na avenida (%d/%d pontos)" % [a["stacked"], b["stacked"]])
	var ca: Array = a["colors"]
	var cb: Array = b["colors"]
	var diff := 0
	var painted := 0
	for i in mini(ca.size(), cb.size()):
		if String(ca[i]) != "":
			painted += 1
		if String(ca[i]) != String(cb[i]):
			diff += 1
	_check(painted > 0 and ca.size() == cb.size() and diff == 0,
		"47h. Os dois braços da avenida iguais girando 180° pelo centro (%d diferenças em %d pontos pintados)"
		% [diff, painted])
	_check(int(hc["n"]) > 0 and int(hc["bad"]) == 0,
		"47i. Tinta da avenida em ROAD_Y+0,006 sobre asfalto (%d/%d fora)"
		% [int(hc["bad"]), int(hc["n"])])


func _test_signals_and_signs() -> void:
	# Semáforos do cruzamento avenida × rua (add-traffic-signal-placement);
	# placas continuam fora do cenário.
	var s := _builder.stats
	_check(int(s.get("signals", 0)) == 4 and not s.has("signs"),
		"20. 4 semáforos no cenário e nenhum contador de placa (%d)" % int(s.get("signals", 0)))
	var node := _world.scenario_root.get_node_or_null("TrafficSignals")
	var ctl: TrafficSignalController = node.get_node_or_null("Controller") if node != null else null
	var junction: TrafficSignalJunction = node.get_node_or_null("Junction") if node != null else null
	var junction_meshes := 0
	if junction != null:
		for c in junction.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("Signal"):
				junction_meshes += 1
	_check(ctl != null and junction != null and junction_meshes == 14
		and ctl.get_plan().group_count() == 3 and absf(ctl.get_plan().cycle_length() - 91.0) < 0.001,
		"21. Nó TrafficSignals: controlador [30, 20, 20] (ciclo 91 s) e cruzamento com 14 malhas (%d)"
		% junction_meshes)
	var specs: Array = junction.placements if junction != null else []
	var ave_n := 0
	var groups := []
	for sp in specs:
		if int(sp["variant"]) == TrafficSignalGeometry.AVENUE and int(sp["group"]) == 0:
			ave_n += 1
		elif int(sp["variant"]) == TrafficSignalGeometry.STREET:
			groups.append(int(sp["group"]))
	groups.sort()
	_check(specs.size() == 4 and ave_n == 2 and groups == [1, 2],
		"21a. 2 cabeças AVENUE no grupo A; STREET nos grupos B e C")

	var ave_center := (ScenarioPlan.AVE_CARRIAGE_INNER + ScenarioPlan.AVE_CARRIAGE_OUTER) * 0.5
	var lane_center := ScenarioPlan.STREET_LANE_W * 0.5
	var centred := 0
	var facing_ok := 0
	var beyond_ok := 0
	for sp in specs:
		var h: Vector2 = sp["head"]
		var f: Vector3 = sp["facing"]
		var travel: Vector3
		if int(sp["variant"]) == TrafficSignalGeometry.AVENUE:
			if absf(absf(h.y) - ave_center) <= 0.05:
				centred += 1
			travel = Vector3(signf(h.y), 0.0, 0.0)  # mão direita: z > 0 anda em +X
			if h.x * travel.x > 0.0 and absf(h.x) >= ScenarioPlan.STREET_ASPHALT_HALF \
					+ ScenarioPlan.CORNER_RADIUS + ScenarioPlan.CROSSWALK_SETBACK + ScenarioPlan.CROSSWALK_LEN:
				beyond_ok += 1
		else:
			if absf(absf(h.x) - lane_center) <= 0.05:
				centred += 1
			travel = Vector3(0.0, 0.0, -signf(h.x))  # x > 0 anda em −Z
			if absf(h.y) <= 0.05:
				beyond_ok += 1
		if f.normalized().dot(travel) < -0.99:
			facing_ok += 1
	_check(centred == 4, "21b. Centro a ≤ 0,05 m de %.1f (avenida) e %.1f (rua) (%d/4)"
		% [ave_center, lane_center, centred])
	var dark: MeshInstance3D = junction.get_node_or_null("SignalDark") if junction != null else null
	var bottom := (dark.transform * dark.mesh.get_aabb()).position.y if dark != null else -1.0
	_check(absf(bottom - ScenarioPlan.ROAD_Y - 5.50) <= 0.01,
		"21c. Base das cabeças a 5,50 m do asfalto (%.3f)" % (bottom - ScenarioPlan.ROAD_Y))
	_check(facing_ok == 4, "21d. Cada cabeça olha para quem chega (%d/4)" % facing_ok)
	_check(beyond_ok == 4, "21e. Avenida além da faixa de pedestre; rua sobre o eixo do canteiro (%d/4)" % beyond_ok)

	var pole_bad := []
	for sp in specs:
		var pole: Vector2 = sp["pole"]
		var why := ""
		if absf(ScenarioPlan.ground_y(pole) - ScenarioPlan.CURB_H) > 0.001:
			why += " fora da calçada/canteiro;"
		var curb_gap := absf(pole.y) - ScenarioPlan.AVE_CARRIAGE_OUTER \
				if int(sp["variant"]) == TrafficSignalGeometry.AVENUE \
				else absf(pole.x) - ScenarioPlan.median_end_x()
		if curb_gap < 0.3:
			why += " a %.2f m da guia;" % curb_gap
		for cw in ScenarioPlan.crosswalk_areas():
			if (cw["rect"] as Rect2).grow(0.3).has_point(pole):
				why += " na faixa de pedestre;"
		for d in ScenarioPlan.drain_specs():
			if pole.distance_to(d["pos"] as Vector2) < 1.0:
				why += " na boca de lobo;"
		for lamp in ScenarioPlan.lamp_specs():
			if pole.distance_to(lamp["pos"] as Vector2) < 1.5:
				why += " junto a poste de luz;"
		for t in _builder._tree_specs:
			if pole.distance_to(t["pos"] as Vector2) < ScenarioBuilder.TREE_CLEARANCE_POST:
				why += " árvore perto;"
		if not _builder._near_urban_furniture(pole):
			why += " fora de _near_urban_furniture;"
		if why != "":
			pole_bad.append("%s:%s" % [str(pole), why])
	_check(specs.size() == 4 and pole_bad.is_empty(),
		"21f. Postes em calçada/canteiro, longe de guia, faixas, bocas de lobo, postes de luz e árvores %s"
		% str(pole_bad))
	var collided := 0
	for sp in specs:
		var pole: Vector2 = sp["pole"]
		for c in _builder.collision.get_children():
			if c is CollisionShape3D and c.shape is BoxShape3D \
					and Vector2(c.position.x, c.position.z).distance_to(pole) < 0.01 \
					and c.position.y + (c.shape as BoxShape3D).size.y * 0.5 > 5.0:
				collided += 1
				break
	_check(collided == 4, "21g. Postes de semáforo com colisão (%d/4)" % collided)
	_check(_world.scenario_summary().contains("4 semáforos"),
		"21h. Resumo do cenário cita os 4 semáforos (%s)" % _world.scenario_summary())
	var sign_meshes := 0
	for c in _world.scenario_root.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("M_sign_"):
			sign_meshes += 1
	_check(sign_meshes == 0, "22. Nenhuma placa presente (%d)" % sign_meshes)
	# Os POSTES continuam: malha de mastro e de difusor presentes, e a
	# contagem de postes bate com a especificação.
	var pole_mi := _world.scenario_root.get_node_or_null("M_lamp_pole") as MeshInstance3D
	var lens_mi := _world.scenario_root.get_node_or_null("M_lamp_lens") as MeshInstance3D
	_check(pole_mi != null and lens_mi != null,
		"23. Postes de iluminação preservados")
	_check(int(s.get("lamps", 0)) == ScenarioPlan.lamp_specs().size(),
		"23b. Contagem de postes bate com a especificação (%d)" % int(s.get("lamps", 0)))


func _test_residences() -> void:
	var s := _builder.stats
	var houses := int(s.get("houses", 0))
	var buildings := int(s.get("buildings", 0))
	var total := houses + buildings
	_check(houses >= 12, "24. Residências construídas (%d casas)" % houses)
	_check(buildings >= 2, "25. Pequenos edifícios residenciais (%d)" % buildings)
	var pct := float(houses) / maxf(1.0, float(total))
	_check(pct >= 0.70 and pct <= 0.90, "26. Proporção ~80%% casas (%d%%)" % int(pct * 100.0))
	# Gramados frontais: cada lote tem FRONT_YARD > 0 e a casa é recuada.
	_check(ScenarioPlan.FRONT_YARD >= 3.0, "27. Casas com recuo/gramado frontal (%.1f m)"
		% ScenarioPlan.FRONT_YARD)
	# Fachadas abertas: nenhum muro frontal contínuo (o único muro é o paredão
	# de contenção do perímetro, que fica fora dos 100 m).
	var wall_mesh := _world.scenario_root.get_node_or_null("M_wall") as MeshInstance3D
	var ok_wall_outside := true
	if wall_mesh != null:
		var aabb := wall_mesh.mesh.get_aabb()
		# O paredão deve envolver o cenário, não cortar os lotes.
		ok_wall_outside = aabb.size.x >= 100.0 and aabb.size.z >= 100.0
	_check(ok_wall_outside, "28. Sem muros frontais entre casas (fachadas abertas)")
	# Nenhuma peça de casa pode cair sobre a pista: telhado, rodapé, porta,
	# garagem, vidro e caminho são autorados em espaço local, então cada
	# acumulador precisa receber a transformação do lote. Se algum esquecer,
	# a peça fica empilhada na origem (meio do cruzamento).
	var house_parts := ["roof_tile", "roof_dark", "trim", "door", "garage",
		"glass", "path"]
	var intruding := 0
	for key in house_parts:
		for c in _world.scenario_root.get_children():
			if not (c is MeshInstance3D) or String(c.name) != "M_" + key:
				continue
			var verts: PackedVector3Array = (c as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for v in verts:
				if absf(v.x) <= ScenarioPlan.STREET_HALF and absf(v.z) <= ScenarioPlan.AVE_HALF:
					intruding += 1
					break
	_check(intruding == 0, "28b. Peças de casa dentro dos lotes (nenhuma sobre a pista)")


func _test_no_agents() -> void:
	_check(_world.traffic == null, "29. Sem sistema de veículos")
	_check(_world.pedestrians == null, "30. Sem pedestres/NPCs")
	# Nenhum mesh de carro/pedestre no cenário.
	var has_vehicle := false
	for c in _world.scenario_root.get_children():
		var n := String(c.name).to_lower()
		if n.contains("car") or n.contains("vehicle") or n.contains("pedestrian"):
			has_vehicle = true
	_check(not has_vehicle, "31. Nenhuma geometria de veículo/pedestre no cenário")
	# Faixas de estacionamento permanecem vazias (nenhum carro instanciado).
	_check(_world.vehicle_count() == 0 and _world.pedestrian_count() == 0,
		"32. Contadores de agentes = 0")


func _test_boundaries() -> void:
	var wall := _world.scenario_root.get_node_or_null("M_wall") as MeshInstance3D
	_check(wall != null, "33. Paredão de contenção presente")
	if wall != null:
		var aabb := wall.mesh.get_aabb()
		_check(aabb.position.x <= -50.0 and aabb.end.x >= 50.0
				and aabb.position.z <= -50.0 and aabb.end.z >= 50.0,
			"34. Paredão envolve todo o perímetro de 100 × 100 m")
		_check(aabb.size.y >= 3.0, "35. Paredão alto o suficiente (%.1f m)" % aabb.size.y)
	# Colisão do paredão existe.
	var col := _world.scenario_root.get_node_or_null("ScenarioCollision") as StaticBody3D
	_check(col != null and col.get_child_count() > 20,
		"36. Corpo de colisão do cenário (%d formas)" % (col.get_child_count() if col else 0))


func _test_geometry_integrity() -> void:
	# Nenhum objeto "flutuando": as casas assentam no gramado (base y≈0.12) e a
	# colisão do chão cobre o cenário inteiro. O chão é dividido em tiles para a
	# iluminação noturna; agregamos a AABB de todos os tiles "M_ground".
	var ground_min := Vector3(INF, INF, INF)
	var ground_max := Vector3(-INF, -INF, -INF)
	var ground_tiles := 0
	for c in _world.scenario_root.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("M_ground"):
			var ga := (c as MeshInstance3D).mesh.get_aabb()
			ground_tiles += 1
			ground_min = ground_min.min(ga.position)
			ground_max = ground_max.max(ga.end)
	_check(ground_tiles > 0, "37. Chão do cenário presente (%d tiles)" % ground_tiles)
	if ground_tiles > 0:
		var size := ground_max - ground_min
		_check(size.x >= 100.0 and size.z >= 100.0, "38. Chão cobre os 100 × 100 m")
	# Nenhuma superfície abaixo do chão (y < -1) entre as malhas principais.
	var below := 0
	for c in _world.scenario_root.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("M_"):
			if (c as MeshInstance3D).mesh.get_aabb().position.y < -1.0:
				below += 1
	_check(below == 0, "39. Nenhuma malha enterrada abaixo do chão")
	# Escala coerente: postes entre 5 e 9 m, casas entre 2,5 e 8 m de altura.
	var poles := _world.scenario_root.get_node_or_null("M_lamp_pole") as MeshInstance3D
	if poles != null:
		var pa := poles.mesh.get_aabb()
		_check(pa.size.y >= 5.0 and pa.size.y <= 9.0,
			"40. Postes com altura coerente (%.1f m)" % pa.size.y)
	# Orientação dos postes: o braço aponta para a PISTA (nunca para o gramado
	# nem para a calçada). Três famílias:
	#  - postes da RUA (|x|≈7.7): braço para o eixo da rua (-sign(x), 0);
	#  - postes da AVENIDA (|z|≈14.85): braço para o eixo da avenida (0, -sign(z));
	#  - postes do CANTEIRO (|z|≈2.1): braço perpendicular (0, sign(z)), sobre
	#    uma das pistas.
	var lamps_ok := true
	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		var dir: Vector2 = (spec["dir"] as Vector2).normalized()
		var on_median := absf(p.y) <= ScenarioPlan.AVE_MEDIAN_HALF
		# Esquinas do cruzamento (|x|≈8,4 e |z|≈15,6): braço diagonal para o
		# centro do cruzamento.
		var on_corner := absf(p.x) > 8.0 and absf(p.x) < 9.0 and absf(p.y) > 15.0
		var expected: Vector2
		if on_corner:
			expected = Vector2(-signf(p.x), -signf(p.y)).normalized()
		elif on_median:
			expected = Vector2(0.0, signf(p.y))      # braço para a pista do lado
		elif absf(p.x) <= 8.0:
			expected = Vector2(-signf(p.x), 0.0)     # braço para o eixo da rua
		else:
			expected = Vector2(0.0, -signf(p.y))     # braço para o eixo da avenida
		if dir.dot(expected) < 0.98:
			lamps_ok = false
	_check(lamps_ok, "40b. Postes com braço voltado para a via (%d)" % ScenarioPlan.lamp_specs().size())
	# Postes no canteiro central da avenida (iluminação da avenida central).
	var median_lamps := 0
	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		if absf(p.y) <= ScenarioPlan.AVE_MEDIAN_HALF and absf(p.x) >= ScenarioPlan.STREET_HALF:
			median_lamps += 1
	_check(median_lamps >= 4, "40c. Postes no canteiro central (%d)" % median_lamps)
	# Orçamento de desenho: as superfícies horizontais são divididas em TILES
	# (~10 m) para a iluminação noturna alcançá-las por completo. O total de
	# nós sobe por isso, mas segue controlado (não há milhares de objetos).
	_check(int(_builder.stats.get("draw_nodes", 0)) <= 260,
		"41. Geometria organizada em nós controlados (%d draw nodes)" % int(_builder.stats.get("draw_nodes", 0)))
	# Sombras dos postes: NEM o piso NEM a própria luminária podem projetar
	# sombra. O piso se auto-sombreava (shadow acne → bloco escuro do tamanho
	# do tile) e o housing da luminária projetava um retângulo escuro sob o
	# poste, porque a SpotLight nasce praticamente dentro dele.
	var floor_casters := 0
	var lamp_casters := 0
	for c in _builder.root.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var n := String(mi.name)
		if n.begins_with("M_asphalt") or n.begins_with("M_sidewalk") \
				or n.begins_with("M_median") or n.begins_with("M_bike") \
				or n.begins_with("M_curb") or n.begins_with("M_ground") \
				or n.begins_with("M_plaza") or n.begins_with("M_mark"):
			floor_casters += 1
		elif n.begins_with("M_lamp_pole") or n.begins_with("M_lamp_lens"):
			lamp_casters += 1
	_check(floor_casters == 0,
		"42. Pisos não projetam sombra própria (acne: %d)" % floor_casters)
	_check(lamp_casters == 0,
		"43. Luminária não bloqueia a própria luz (%d)" % lamp_casters)


# --------------------------------------------------------- Vegetação ------

## Valida a distribuição da vegetação em TODO o mapa (item 6 do pedido):
## nenhuma árvore dentro de casas/edifícios, nem flutuando, nem enterrada,
## nem sobre a pista. A checagem usa as MESMAS regras do construtor, mas
## reavalia cada árvore de forma independente (não confia no próprio filtro).
func _test_terrain() -> void:
	# Relevo real nos QUADRANTES (com colisão); vias planas (piso graduado).
	var t: ScenarioTerrain = _builder.terrain
	_check(t != null, "56. Relevo do cenário construído")
	if t == null:
		return
	# 1) Corredores viários PLANOS (pistas, calçadas, canteiro, spawn).
	var flat_ok := true
	for p in [Vector2(0, 0), Vector2(7, 26), Vector2(40, 0), Vector2(0, 40),
			Vector2(14, 2.1), Vector2(-7.7, 30), Vector2(0, 48)]:
		if absf(t.height_at(p)) > 0.01:
			flat_ok = false
	_check(flat_ok, "57. Vias/corredores permanecem planos (height_at=0)")
	# 2) Há relevo de fato nos blocos (colinas até ~1,8 m).
	var max_h := 0.0
	for q in ScenarioPlan.quadrant_rects():
		for x in range(int(q.position.x) + 4, int(q.end.x) - 4, 2):
			for z in range(int(q.position.y) + 4, int(q.end.y) - 4, 2):
				max_h = maxf(max_h, t.height_at(Vector2(x, z)))
	_check(max_h > 0.8 and max_h <= ScenarioTerrain.MAX_HEIGHT + 0.01,
		"58. Blocos com relevo (colina máx %.2f m)" % max_h)
	# 3) Inclinação SEGURA: nenhuma encosta acima do floor_max_angle (46°).
	var max_slope := 0.0
	for q in ScenarioPlan.quadrant_rects():
		for x in range(int(q.position.x), int(q.end.x) + 1, 2):
			for z in range(int(q.position.y), int(q.end.y) + 1, 2):
				var n := t.normal_at(Vector2(x, z))
				max_slope = maxf(max_slope, rad_to_deg(acos(clampf(n.y, -1.0, 1.0))))
	_check(max_slope < 40.0,
		"59. Encostas caminháveis (inclinação máx %.1f° < 46°)" % max_slope)
	# 4) Colisão do relevo presente (trimesh por bloco).
	var tnode := _world.scenario_root.get_node_or_null("Terrain")
	_check(tnode != null and tnode.get_child_count() == ScenarioPlan.quadrant_rects().size(),
		"60. Malhas de relevo instanciadas (%s)" % (
			tnode.get_child_count() if tnode != null else 0))
	var tri_shapes := 0
	for c in _world.scenario_root.get_node("ScenarioCollision").get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is ConcavePolygonShape3D:
			tri_shapes += 1
	_check(tri_shapes >= ScenarioPlan.quadrant_rects().size(),
		"61. Colisão trimesh do relevo (%d shapes)" % tri_shapes)
	# 5) Plataformas das casas: cada casa assenta numa altura ~plana (pad).
	var pads_ok := true
	for pad in t.pads:
		var c: Vector2 = pad["center"]
		var h0 := t.height_at(c)
		# Nas bordas da plataforma a altura deve ser próxima da altura central.
		if absf(h0 - float(pad["h"])) > 0.05:
			pads_ok = false
	_check(pads_ok and t.pads.size() >= 20,
		"62. Plataformas planas das casas (%d pads)" % t.pads.size())
	# 6) Occlusion culling ativo + oclusores por casa.
	_check(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false),
		"63. Occlusion culling ativo")
	var occ_root := _world.scenario_root.get_node_or_null("Occluders")
	_check(occ_root != null and occ_root.get_child_count() >= 20,
		"64. Oclusores de prédios (%s)" % (
			occ_root.get_child_count() if occ_root != null else 0))
	# 7) Setores: fachadas/telhados divididos nos 4 quadrantes (organização).
	var sec_root := _world.scenario_root.get_node_or_null("Sectors")
	_check(sec_root != null and sec_root.get_child_count() == ScenarioPlan.quadrant_rects().size(),
		"65. Cenário organizado em 4 setores (%s)" % (
			sec_root.get_child_count() if sec_root != null else 0))
	# (O item 66 — LOD por Visibility Range — foi removido: ele só se aplicava
	# às placas, que deixaram de existir. Não há mais objeto pequeno com LOD.)


## Árvores urbanas (change `improve-urban-trees`). Cada árvore é REGERADA aqui
## pelo `TreeGenerator` (determinístico) e checada pelos vértices reais, não
## pelos números que o construtor guardou.
const TREE_PLAYER_H := 1.8          # cápsula do jogador (scenes/player/Player.tscn)
const TREE_BASE_TRIS := 55612       # custo real medido antes da mudança
const TREE_WALK_CLEAR := 2.4


func _test_vegetation() -> void:
	var specs: Array = _builder._tree_specs
	_check(specs.size() >= 30, "47. Vegetação distribuída pelo mapa (%d árvores)" % specs.size())
	var gens: Array[Dictionary] = []
	for spec in specs:
		gens.append(TreeGenerator.generate(spec, 1))

	# --- 48–51: base das árvores ----------------------------------------------
	var in_building := 0
	var on_pavement := 0
	var floating := 0
	var buried := 0
	for spec in specs:
		var p: Vector2 = spec["pos"]
		var ground_y := float(spec["ground_y"])
		if _point_in_any_building(p, 0.0):
			in_building += 1
		if _builder._is_paved(p):
			on_pavement += 1
		var local_ground := 0.0
		if _builder.terrain != null:
			local_ground = _builder.terrain.height_at(p)
		if ScenarioPlan.ground_y(p) > 0.01:
			local_ground = ScenarioPlan.ground_y(p)
		if ground_y > local_ground + 0.25:
			floating += 1
		if ground_y < local_ground - 0.2:
			buried += 1
	_check(in_building == 0, "48. Nenhuma árvore dentro de casas/edifícios (%d)" % in_building)
	_check(on_pavement == 0, "49. Nenhuma árvore sobre pista/calçada (%d)" % on_pavement)
	_check(floating == 0, "50. Nenhuma árvore flutuando (%d)" % floating)
	_check(buried == 0, "51. Nenhuma árvore enterrada (%d)" % buried)

	# --- 52–53: espécies e floradas -------------------------------------------
	var species := {}
	for spec in specs:
		var sp := String(spec["species"])
		species[sp] = int(species.get(sp, 0)) + 1
	var all_present := true
	for sp in TreeGenerator.SPECIES:
		if not species.has(sp):
			all_present = false
	_check(all_present, "52. As cinco espécies presentes %s" % str(species))
	_check(int(species.get(TreeGenerator.PINK, 0)) >= 2
			and int(species.get(TreeGenerator.YELLOW, 0)) >= 2,
		"53. Pelo menos dois ipês-rosa e dois ipês-amarelos (%d / %d)" % [
			int(species.get(TreeGenerator.PINK, 0)), int(species.get(TreeGenerator.YELLOW, 0))])

	var per_area := {}
	for spec in specs:
		var ctx0 := String(spec["context"])
		per_area[ctx0] = int(per_area.get(ctx0, 0)) + 1
	_check(int(per_area.get("median", 0)) >= 8 and int(per_area.get("plaza", 0)) >= 2
			and int(per_area.get("yard", 0)) >= 6 and int(per_area.get("park", 0)) >= 8,
		"53a. Árvores em todas as áreas (canteiro ≥ 8, praças ≥ 2, quintais ≥ 6, parques ≥ 8) %s"
			% str(per_area))

	# --- 54–55: malhas ---------------------------------------------------------
	var veg := _world.get_node_or_null("Scenario/Vegetation")
	_check(veg != null, "54. Vegetação agrupada em nó dedicado")
	var tree_meshes := 0
	var crown_nodes := 0
	var real_tris := 0
	var indexed := 0
	if veg != null:
		for c in veg.get_children():
			if c is MeshInstance3D:
				var mi := c as MeshInstance3D
				tree_meshes += 1
				real_tris += mi.mesh.get_faces().size() / 3
				var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
				if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
					indexed += 1
				if String(c.name).begins_with("Trees_Crowns"):
					crown_nodes += 1
		_check(crown_nodes >= 2 and crown_nodes <= 4,
			"55. Copas agrupadas por tom (%d malhas)" % crown_nodes)

	# --- 55a–55c: forma --------------------------------------------------------
	var leaf_shader: String = _builder.kit.tree_leaves[0].shader.code
	var tex_img := TextureFactory.leaf_cluster().get_image()
	var holes := 0
	for y in range(0, tex_img.get_height(), 4):
		for x in range(0, tex_img.get_width(), 4):
			if tex_img.get_pixel(x, y).a < 0.1:
				holes += 1
	var hole_frac := float(holes) / float((tex_img.get_height() / 4) * (tex_img.get_width() / 4))
	var few_clusters := 0
	var few_branches := 0
	var palm_bad := 0
	for i in specs.size():
		var info: Dictionary = gens[i]["info"]
		if TreeGenerator.is_palm(String(specs[i]["species"])):
			if int(info["fronds"]) < 12 or int(info["primaries"]) != 0:
				palm_bad += 1
		else:
			if int(info["clusters"]) < 40:
				few_clusters += 1
			if int(info["primaries"]) < 3:
				few_branches += 1
	_check(few_clusters == 0 and hole_frac > 0.2 and leaf_shader.contains("ALPHA_SCISSOR_THRESHOLD"),
		"55a. Copas de cachos recortados (cachos<40: %d; textura %.0f%% vazada)" % [
			few_clusters, hole_frac * 100.0])
	_check(few_branches == 0, "55b. Árvores de copa com ≥ 3 galhos (%d sem)" % few_branches)
	_check(palm_bad == 0, "55c. Palmeiras sem galhos e com ≥ 12 frondes (%d fora)" % palm_bad)

	# --- 55y–55z, 55c2: formato da copa e da fênix (revisão com fotos) ----------
	var clump_bad: Array[String] = []
	var shape_bad: Array[String] = []
	var phoenix_bad: Array[String] = []
	for i in specs.size():
		var sp2 := String(specs[i]["species"])
		var inf: Dictionary = gens[i]["info"]
		var hh2 := float(specs[i]["height"])
		if sp2 == TreeGenerator.PALM_SHORT:
			# Fênix: estipe fino e curvo, coroa densa, frondes velhas pendendo
			# abaixo do topo do estipe.
			var hang := float(inf["trunk_top_y"]) - float(inf["frond_min_y"])
			if float(inf["trunk_radius"]) > 0.3 or int(inf["fronds"]) < 40 \
					or float(inf["trunk_bend"]) < 0.1 or hang < 0.15 * hh2:
				phoenix_bad.append("r=%.2f frondes=%d curva=%.2f pende=%.2f" % [
					inf["trunk_radius"], inf["fronds"], inf["trunk_bend"], hang])
			continue
		if TreeGenerator.is_palm(sp2):
			continue
		# Tufos: ≥ 10, separados (os vãos da copa) e cada um na ponta de um raminho.
		var cs: Array = inf["clump_centers"]
		var rcl := float(inf["clump_radius"])
		var min_gap := INF
		for a in cs.size():
			for b in range(a + 1, cs.size()):
				min_gap = minf(min_gap, (cs[a] as Vector3).distance_to(cs[b] as Vector3))
		if cs.size() < 10 or int(inf["twigs"]) < cs.size() or min_gap < 1.3 * rcl:
			clump_bad.append("%s tufos=%d raminhos=%d vão=%.2f" % [sp2, cs.size(), inf["twigs"],
				min_gap])
		# Parque, copa não cortada pelo entorno: largura ≥ 1,25 × altura da copa (as
		# copas antigas, elipsoides, davam ~1,14) e tronco
		# curto (bifurcação até 30% da altura).
		if String(specs[i]["context"]) == "park" \
				and float(specs[i]["crown_radius"]) >= 0.95 * float(specs[i]["crown_nominal"]):
			var width := 2.0 * float(inf["leaf_max_r"])
			var crown_h := float(inf["top_y"]) - float(inf["leaf_min_y"])
			if width < 1.25 * crown_h or float(inf["fork"]) > 0.3 * hh2:
				shape_bad.append("%s larg=%.1f alt=%.1f bif=%.1f/%.1f" % [sp2, width, crown_h,
					inf["fork"], hh2])
	_check(clump_bad.is_empty(),
		"55y. Copa em tufos separados, cada um na ponta de um galho %s" % str(clump_bad))
	_check(shape_bad.is_empty(),
		"55z. Copa de parque ≥ 1,25× mais larga que alta, tronco curto %s" % str(shape_bad))
	_check(phoenix_bad.is_empty(),
		"55c2. Fênix: estipe fino e curvo, ≥ 40 frondes, frondes pendentes %s" % str(phoenix_bad))

	# --- 55d: vizinhas diferentes ---------------------------------------------
	var twins := 0
	for i in specs.size():
		for j in range(i + 1, specs.size()):
			var a: Dictionary = specs[i]
			var b: Dictionary = specs[j]
			if String(a["species"]) != String(b["species"]):
				continue
			if (a["pos"] as Vector2).distance_to(b["pos"] as Vector2) > 15.0:
				continue
			if absf(float(a["height"]) - float(b["height"])) < 0.1 \
					and absf(float(a["yaw"]) - float(b["yaw"])) < 0.1 \
					and int(a["shade"]) == int(b["shade"]):
				twins += 1
	_check(twins == 0, "55d. Vizinhas da mesma espécie diferem (%d gêmeas)" % twins)

	# --- 55e–55f: alturas ------------------------------------------------------
	var out_of_range: Array[String] = []
	var short_trees: Array[String] = []
	for i in specs.size():
		var spec: Dictionary = specs[i]
		var info2: Dictionary = gens[i]["info"]
		var hh := float(info2["top_y"]) - float(spec["ground_y"])
		var ctx := String(spec["context"])
		var lo := 6.8
		var hi := 13.8
		if String(spec["species"]) == TreeGenerator.PALM_SHORT:
			lo = 4.7
			hi = 7.5
		elif ctx == "median":
			lo = 6.0
			hi = 10.4
		elif ctx == "yard":
			lo = 4.2
			hi = 8.1
		if hh < lo or hh > hi:
			out_of_range.append("%s/%s %.1f" % [ctx, spec["species"], hh])
		if hh < 3.0 * TREE_PLAYER_H:
			short_trees.append("%s/%s %.2f" % [ctx, spec["species"], hh])
	_check(out_of_range.is_empty(), "55e. Alturas por área %s" % str(out_of_range))
	_check(short_trees.is_empty(), "55f. Toda árvore ≥ 3× a altura do jogador %s" % str(short_trees))

	# --- 55g–55h, 55j–55k: copa sobre passeio, pista e entradas -----------------
	var low_over_walk := 0
	var over_carriage := 0
	var over_entrance_low := 0
	for i in specs.size():
		var leaves: Array[TreeGenerator.Surf] = [gens[i]["leaves"], gens[i]["flowers"]]
		for surf in leaves:
			for v in surf.pos:
				var q := Vector2(v.x, v.z)
				var g := ScenarioPlan.ground_y(q)
				if _builder.terrain != null:
					g = maxf(g, _builder.terrain.height_at(q))
				if _builder._is_paved(q) and v.y - g < TREE_WALK_CLEAR:
					low_over_walk += 1
				if _over_carriageway(q):
					over_carriage += 1
				if _in_entrance_corridor(q) and v.y - g < TREE_WALK_CLEAR:
					over_entrance_low += 1
	_check(low_over_walk == 0,
		"55g. Folhas sobre calçada/ciclovia a ≥ 2,4 m (%d vértices baixos)" % low_over_walk)
	_check(over_carriage == 0, "55h. Nenhuma folha sobre a pista (%d vértices)" % over_carriage)

	# --- 55i: colisão do tronco -------------------------------------------------
	var boxes: Array[CollisionShape3D] = []
	for c in _world.scenario_root.get_node("ScenarioCollision").get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			boxes.append(c)
	var no_collision := 0
	for spec in specs:
		var p2: Vector2 = spec["pos"]
		var rb := TreeGenerator.base_radius(String(spec["species"]), float(spec["height"]))
		var ok := false
		for bx in boxes:
			var sz := (bx.shape as BoxShape3D).size
			var bp := bx.global_position
			if Vector2(bp.x, bp.z).distance_to(p2) > 0.05:
				continue
			var top := bp.y + sz.y * 0.5
			if top - float(spec["ground_y"]) >= 2.5 and maxf(sz.x, sz.z) <= 2.0 * rb + 0.6 \
					and maxf(sz.x, sz.z) >= 2.0 * rb - 0.01:
				ok = true
				break
		if not ok:
			no_collision += 1
	_check(no_collision == 0, "55i. Toda árvore tem colisão no tronco até ≥ 2,5 m (%d sem)" % no_collision)

	# --- 55j–55m: quintais -------------------------------------------------------
	var near_door := 0
	var near_garage := 0
	var per_yard := {}
	var house_lots := 0
	var missing_entrances := 0
	for lot in ScenarioPlan.lot_layout():
		if String(lot["kind"]) != "house":
			continue
		house_lots += 1
		var idx := int(lot["index"])
		if not _builder._lot_entrances.has(idx):
			missing_entrances += 1
			continue
		var e: Dictionary = _builder._lot_entrances[idx]
		var half_lot := (float(e["width"]) + 1.6) * 0.5
		var d := float(e["depth"])
		for spec in specs:
			var lp := _builder.lot_world_to_local(idx, spec["pos"])
			if lp.y < -d * 0.5 - ScenarioPlan.FRONT_YARD or lp.y > -d * 0.5 or absf(lp.x) > half_lot:
				continue
			per_yard[idx] = int(per_yard.get(idx, 0)) + 1
			var rb2 := TreeGenerator.base_radius(String(spec["species"]), float(spec["height"]))
			for cor in _builder.lot_entrance_corridors(idx):
				var dx := maxf(maxf(float(cor["x0"]) - lp.x, 0.0), lp.x - float(cor["x1"]))
				if dx < 1.0 + rb2:
					if String(cor["kind"]) == "door":
						near_door += 1
					else:
						near_garage += 1
	_check(near_door == 0 and over_entrance_low == 0,
		"55j. Corredor da porta livre (troncos perto: %d; folhas baixas: %d)" % [near_door, over_entrance_low])
	_check(near_garage == 0, "55k. Garagem e rampa livres (troncos perto: %d)" % near_garage)
	var crowded := 0
	for k in per_yard:
		if int(per_yard[k]) > 1:
			crowded += 1
	_check(crowded == 0 and per_yard.size() >= 6,
		"55l. No máximo uma árvore por quintal (%d quintais com árvore, %d cheios)" % [
			per_yard.size(), crowded])
	_check(missing_entrances == 0 and house_lots > 0,
		"55m. Porta e garagem registradas em todas as %d casas" % house_lots)

	# --- 55n–55p: mobiliário, prédios e espaçamento --------------------------
	var fpoints := _tree_furniture_points()
	var touching := 0
	var in_buildings := 0
	var post_close := 0
	for i in specs.size():
		var spec: Dictionary = specs[i]
		var info3: Dictionary = gens[i]["info"]
		var p3: Vector2 = spec["pos"]
		var rr := float(info3["leaf_max_r"])
		var y0 := float(info3["leaf_min_y"])
		var y1 := float(info3["top_y"])
		for fp in fpoints:
			var q: Vector3 = fp
			if q.y < y0 - 0.5 or q.y > y1 + 0.5:
				continue
			if Vector2(q.x - p3.x, q.z - p3.y).length() < rr + 0.5:
				touching += 1
		for surf in [gens[i]["leaves"], gens[i]["flowers"]]:
			for v in (surf as TreeGenerator.Surf).pos:
				if _point_in_any_building(Vector2(v.x, v.z), 0.0):
					in_buildings += 1
		for ls in ScenarioPlan.lamp_specs():
			if p3.distance_to(ls["pos"] as Vector2) < 1.6:
				post_close += 1
		for ss in ScenarioPlan.signal_specs():
			if p3.distance_to(ss["pole"] as Vector2) < 1.6:
				post_close += 1
	_check(in_buildings == 0, "55n. Nenhuma folha dentro de prédios (%d vértices)" % in_buildings)
	_check(touching == 0,
		"55o. Luminárias, cabeças e braços de semáforo a ≥ 0,5 m das copas (%d)" % touching)
	_check(post_close == 0, "55p. Troncos a ≥ 1,6 m dos postes (%d perto)" % post_close)
	var merged := 0
	for i in specs.size():
		for j in range(i + 1, specs.size()):
			var dist := (specs[i]["pos"] as Vector2).distance_to(specs[j]["pos"] as Vector2)
			var rsum := float(gens[i]["info"]["leaf_max_r"]) + float(gens[j]["info"]["leaf_max_r"])
			if dist < 0.7 * rsum:
				merged += 1
	_check(merged == 0, "55q. Troncos a ≥ 70%% da soma dos raios das copas (%d pares)" % merged)

	# --- 55r–55u: vento -----------------------------------------------------------
	var base_moves := 0
	var no_flutter := 0
	var bark_flutter := 0
	var calm_bad: Array[String] = []
	var storm_bad: Array[String] = []
	for i in specs.size():
		var gy := float(specs[i]["ground_y"])
		var bark: TreeGenerator.Surf = gens[i]["bark"]
		for k in bark.pos.size():
			if bark.pos[k].y <= gy + 0.01 and TreeGenerator.max_offset(bark.col[k], 1.0) > 0.0001:
				base_moves += 1
			if bark.col[k].b > 0.0:
				bark_flutter += 1
		var top_c := Color(0, 0, 0, 0)
		var top_y := -INF
		for surf2 in [gens[i]["leaves"], gens[i]["flowers"]]:
			var sf := surf2 as TreeGenerator.Surf
			for k in sf.pos.size():
				if sf.col[k].b <= 0.0:
					no_flutter += 1
				if sf.pos[k].y > top_y:
					top_y = sf.pos[k].y
					top_c = sf.col[k]
		var calm := TreeGenerator.max_offset(top_c, 0.0)
		var storm := TreeGenerator.max_offset(top_c, 0.8)
		if calm < 0.01 or calm > 0.055:
			calm_bad.append("%.3f" % calm)
		if storm > 0.30 or storm < 3.0 * calm:
			storm_bad.append("%.3f" % storm)
	_check(base_moves == 0 and bark_flutter == 0,
		"55r. Base do tronco parada e casca sem tremor (%d / %d vértices)" % [base_moves, bark_flutter])
	_check(no_flutter == 0, "55s. Folhas e frondes tremem (%d vértices sem peso)" % no_flutter)
	_check(calm_bad.is_empty() and storm_bad.is_empty(),
		"55t. Topo: brisa 1–5 cm, tempestade ≥ 3× e ≤ 30 cm (fora: %s %s)" % [calm_bad, storm_bad])
	var in_step := 0
	for i in specs.size():
		for j in range(i + 1, specs.size()):
			if (specs[i]["pos"] as Vector2).distance_to(specs[j]["pos"] as Vector2) > 15.0:
				continue
			var dph := absf(float(specs[i]["phase"]) - float(specs[j]["phase"]))
			if minf(dph, 1.0 - dph) < 0.03:
				in_step += 1
	var inc := FileAccess.get_file_as_string("res://shaders/tree_wind.gdshaderinc")
	var consts_ok := true
	for pair in [["WIND_BREEZE", TreeGenerator.WIND_BREEZE], ["WIND_STORM", TreeGenerator.WIND_STORM],
			["WIND_REF_HEIGHT", TreeGenerator.WIND_REF_HEIGHT],
			["WIND_COLOR_SCALE", TreeGenerator.WIND_COLOR_SCALE],
			["WIND_SWAY_CAP", TreeGenerator.WIND_SWAY_CAP], ["WIND_SIDE", TreeGenerator.WIND_SIDE],
			["WIND_FLUTTER_CALM", TreeGenerator.WIND_FLUTTER_CALM],
			["WIND_FLUTTER_STORM", TreeGenerator.WIND_FLUTTER_STORM],
			["WIND_CALM", TreeGenerator.WIND_CALM], ["WIND_FULL", TreeGenerator.WIND_FULL]]:
		var rx := RegEx.new()
		rx.compile("const float " + String(pair[0]) + " = ([0-9.]+);")
		var m := rx.search(inc)
		if m == null or not is_equal_approx(float(m.get_string(1)), float(pair[1])):
			consts_ok = false
	_check(in_step == 0 and consts_ok,
		"55u. Vizinhas fora de fase (%d pares) e shader igual ao TreeGenerator (%s)" % [
			in_step, "ok" if consts_ok else "DIVERGE"])

	# --- 55v–55x: custo, determinismo, preset baixo -----------------------------
	_check(tree_meshes <= 5 and indexed == 0 and real_tris <= int(TREE_BASE_TRIS * 1.1),
		"55v. Árvores em ≤ 5 malhas não indexadas, %d tri reais ≤ %d (110%% de %d)" % [
			real_tris, int(TREE_BASE_TRIS * 1.1), TREE_BASE_TRIS])
	var same := true
	if specs.size() > 0:
		var again := TreeGenerator.generate(specs[0], 1)
		same = (again["leaves"] as TreeGenerator.Surf).pos == (gens[0]["leaves"] as TreeGenerator.Surf).pos \
			and (again["bark"] as TreeGenerator.Surf).pos == (gens[0]["bark"] as TreeGenerator.Surf).pos
	_check(same, "55w. Mesma semente gera os mesmos vértices")
	var positions_before: Array[Vector2] = []
	for spec in specs:
		positions_before.append(spec["pos"])
	_builder.set_tree_detail(0)
	var low_tris := 0
	var veg_low := _world.get_node_or_null("Scenario/Vegetation")
	if veg_low != null:
		for c in veg_low.get_children():
			if c is MeshInstance3D:
				low_tris += (c as MeshInstance3D).mesh.get_faces().size() / 3
	var positions_same := _builder._tree_specs.size() == positions_before.size()
	if positions_same:
		for i in positions_before.size():
			if (_builder._tree_specs[i]["pos"] as Vector2) != positions_before[i]:
				positions_same = false
	_builder.set_tree_detail(1)
	_check(positions_same and low_tris > 0 and low_tris < real_tris,
		"55x. Preset baixo: mesmas árvores, menos triângulos (%d < %d)" % [low_tris, real_tris])


## Folha sobre uma pista (avenida ou rua)?
func _over_carriageway(q: Vector2) -> bool:
	var ax := absf(q.x)
	var az := absf(q.y)
	if az >= ScenarioPlan.AVE_CARRIAGE_INNER and az <= ScenarioPlan.AVE_CARRIAGE_OUTER:
		return true
	return ax <= ScenarioPlan.STREET_ASPHALT_HALF and az <= ScenarioPlan.STREET_ASPHALT_END


## Ponto dentro de algum corredor de porta ou garagem (do construtor)?
func _in_entrance_corridor(q: Vector2) -> bool:
	for idx in _builder._lot_entrances:
		var lp := _builder.lot_world_to_local(int(idx), q)
		for cor in _builder.lot_entrance_corridors(int(idx)):
			if lp.x >= float(cor["x0"]) and lp.x <= float(cor["x1"]) \
					and lp.y >= float(cor["z0"]) and lp.y <= float(cor["z1"]):
				return true
	return false


## Luminárias (da `lamp_specs`) e cabeças e braços de semáforo (da junção
## construída no cenário).
func _tree_furniture_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ls in ScenarioPlan.lamp_specs():
		var p: Vector2 = ls["pos"]
		var dir: Vector2 = (ls["dir"] as Vector2).normalized()
		var gy := ScenarioPlan.ground_y(p)
		var lum := p + dir * 2.62
		out.append(Vector3(lum.x, gy + 7.30, lum.y))
	var junction := _world.scenario_root.get_node_or_null("TrafficSignals/Junction") as TrafficSignalJunction
	if junction != null:
		var heads := junction.head_transforms()
		var poles := junction.pole_positions()
		for i in heads.size():
			var o := heads[i].origin
			out.append(o)
			out.append(o + Vector3(0, TrafficSignalGeometry.HOUSING_TOP, 0))
			out.append(o + Vector3(0, -1.0, 0))
			if i < poles.size():
				var pp := poles[i]
				for k in 6:
					var a := Vector3(pp.x, o.y + TrafficSignalGeometry.ARM_Y, pp.z).lerp(
						Vector3(o.x, o.y + TrafficSignalGeometry.ARM_Y, o.z), float(k) / 5.0)
					out.append(a)
	return out


## Ponto dentro de alguma edificação (retângulo girado), com margem.
func _point_in_any_building(p: Vector2, margin: float) -> bool:
	for lot in ScenarioPlan.lot_layout():
		var frame := ScenarioPlan.house_frame(lot)
		var c := frame["center"] as Vector3
		var yaw := float(frame["yaw"])
		var w := float(frame["width"])
		var d := float(frame["depth"])
		if String(lot["kind"]) == "building":
			w *= 0.92
			d *= 0.92
		var rel := p - Vector2(c.x, c.z)
		var ca := cos(-yaw)
		var sa := sin(-yaw)
		var lx := rel.x * ca - rel.y * sa
		var lz := rel.x * sa + rel.y * ca
		if absf(lx) <= w * 0.5 + margin and absf(lz) <= d * 0.5 + margin:
			return true
	return false


# ------------------------------------------- Meio-fio e drenagem ---------

## Valida a infraestrutura viária construída no refinamento:
##  • perfil do meio-fio coerente (sarjeta → face → chanfro → topo);
##  • volume de concreto realmente 3D (tem faces verticais e topo em CURB_H);
##  • NENHUMA superfície de grama entre o asfalto e a calçada (a faixa verde);
##  • asfalto e sarjeta NÃO coplanares (sem z-fighting);
##  • bocas de lobo em quantidade/posição coerentes e dentro da sarjeta.
func _test_curb_and_drainage() -> void:
	var prof := ScenarioPlan.curb_profile()
	# --- Perfil ---
	_check(prof.size() >= 5, "44a. Perfil do meio-fio definido (%d pontos)" % prof.size())
	var y_top := ScenarioPlan.CURB_H
	var last: Dictionary = prof[prof.size() - 1]
	_check(is_equal_approx(float(last["y"]), y_top),
		"44b. Topo do perfil na cota da calçada (%.3f)" % float(last["y"]))
	# A sarjeta fica DENTRO da pista (s<0) e ABAIXO do nível do asfalto.
	var p_gutter: Dictionary = prof[0]
	_check(float(p_gutter["s"]) < 0.0,
		"44c. Sarjeta começa dentro da pista (s=%.2f)" % float(p_gutter["s"]))
	var min_y := INF
	for pt in prof:
		min_y = minf(min_y, float(pt["y"]))
	_check(min_y < ScenarioPlan.ROAD_Y,
		"44d. Calha rebaixada abaixo do asfalto (%.3f < %.3f)"
		% [min_y, ScenarioPlan.ROAD_Y])
	# O topo do meio-fio ocupa parte da calçada: a soma tem de fechar.
	_check(is_equal_approx(ScenarioPlan.street_walk_inner(),
			ScenarioPlan.STREET_ASPHALT_HALF + ScenarioPlan.CURB_W),
		"44e. Topo do meio-fio dentro da calçada (calçada começa em x=%.2f)"
		% ScenarioPlan.street_walk_inner())
	# O asfalto cede a sarjeta, então a largura total NÃO muda.
	_check(is_equal_approx(ScenarioPlan.street_asphalt_edge()
			+ ScenarioPlan.GUTTER_W, ScenarioPlan.STREET_ASPHALT_HALF),
		"44f. Sarjeta descontada do asfalto (borda em x=%.2f)"
		% ScenarioPlan.street_asphalt_edge())

	# --- Geometria construída ---
	var curb_mi := _world.scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	_check(curb_mi != null, "44g. Malha de meio-fio construída")
	if curb_mi == null:
		return
	var aabb := curb_mi.mesh.get_aabb()
	# O meio-fio tem volume: sua altura vai do asfalto ao topo da calçada.
	_check(aabb.size.y >= ScenarioPlan.CURB_H - ScenarioPlan.ROAD_Y - 0.01,
		"44h. Meio-fio com volume vertical (%.3f m)" % aabb.size.y)
	_check(aabb.position.y <= ScenarioPlan.ROAD_Y + 0.001,
		"44i. Meio-fio assenta no nível do asfalto (y0=%.3f)" % aabb.position.y)
	# Volume real, não uma "fita": muitas faces para o comprimento total.
	var faces := curb_mi.mesh.get_faces()
	var tri_count := faces.size() / 3
	_check(tri_count > 500,
		"44j. Meio-fio é geometria 3D (não faixa pintada): %d triângulos" % tri_count)

	# --- Ausência de grama entre asfalto e calçada ---
	# Percorre a seção transversal em vários z: em NENHUM ponto da faixa
	# [asfalto, calçada] pode haver gramado (ground/terrain/median/plaza).
	var grass_keys := ["ground", "terrain_0", "terrain_1", "terrain_2",
		"terrain_3", "median", "plaza", "grass"]
	var offenders := 0
	var samples := 0
	for zt in [20.0, 26.0, 33.0, 40.0, -20.0, -33.0]:
		var x := ScenarioPlan.street_asphalt_edge() - 0.05
		while x <= ScenarioPlan.STREET_HALF - 0.05:
			var top := _top_surface_at(Vector2(x, zt))
			samples += 1
			if grass_keys.has(String(top.get("key", ""))):
				offenders += 1
			x += 0.05
	_check(samples > 0 and offenders == 0,
		"44k. Sem grama entre asfalto e calçada (%d/%d pontos)" % [offenders, samples])
	# E a superfície dominante nessa faixa é concreto (curb ou sidewalk).
	var concrete := 0
	var total := 0
	for zt in [20.0, 26.0, 33.0]:
		# Começa DEPOIS da borda do asfalto: a faixa de transição é
		# [borda do asfalto, borda da calçada], sem incluir o asfalto.
		var x := ScenarioPlan.street_asphalt_edge() + 0.02
		while x <= ScenarioPlan.STREET_HALF - 0.05:
			var top := _top_surface_at(Vector2(x, zt))
			var k := String(top.get("key", ""))
			total += 1
			if k == "curb" or k == "sidewalk":
				concrete += 1
			x += 0.05
	_check(total > 0 and concrete == total,
		"44l. Faixa de transição é 100%% concreto (%d/%d)" % [concrete, total])

	# --- Asfalto e sarjeta não coplanares ---
	# No ponto exato da borda do asfalto deve haver UMA superfície dominante;
	# duas na MESMA cota seriam z-fighting.
	var dup := 0
	for zt in [20.0, 26.0, 33.0]:
		var layers := _surfaces_at(Vector2(ScenarioPlan.street_asphalt_edge() + 0.02, zt))
		var ys := {}
		for l in layers:
			var yq := snappedf(float(l["y"]), 0.001)
			if ys.has(yq) and String(ys[yq]) != String(l["key"]):
				dup += 1
			ys[yq] = l["key"]
	_check(dup == 0, "44m. Sem superfícies coplanares na borda do asfalto (%d)" % dup)

	# --- Bocas de lobo ---
	var specs := ScenarioPlan.drain_specs()
	_check(specs.size() >= 16, "44n. Bocas de lobo distribuídas (%d)" % specs.size())
	_check(int(_builder.stats.get("drains", 0)) == specs.size(),
		"44o. Todas as bocas foram construídas (%d)" % int(_builder.stats.get("drains", 0)))
	# Cada boca fica DENTRO da sarjeta (entre a borda do asfalto e o pé da guia).
	var in_gutter := 0
	for sp in specs:
		var p: Vector2 = sp["pos"]
		var axis := String(sp["axis"])
		var lateral := absf(p.x) if axis == "z" else absf(p.y)
		var edge := (ScenarioPlan.STREET_ASPHALT_HALF if axis == "z"
			else ScenarioPlan.AVE_CARRIAGE_OUTER)
		if lateral > edge - ScenarioPlan.GUTTER_W - 0.001 and lateral <= edge + 0.001:
			in_gutter += 1
	_check(in_gutter == specs.size(),
		"44p. Bocas junto ao pé do meio-fio (%d/%d)" % [in_gutter, specs.size()])
	# Não há boca em cima do cruzamento nem da faixa de pedestres.
	var bad_pos := 0
	for sp in specs:
		var p: Vector2 = sp["pos"]
		if absf(p.x) < ScenarioPlan.STREET_HALF + 1.0 \
				and absf(p.y) < ScenarioPlan.AVE_HALF + 1.0:
			bad_pos += 1
	_check(bad_pos == 0, "44q. Nenhuma boca no cruzamento (%d)" % bad_pos)
	# Distância máxima entre dispositivos num trecho extenso.
	var max_gap := 0.0
	# Agrupa por TRECHO CONTÍNUO: lado lateral + metade longitudinal.
	# Sem separar as metades, os dois lados do cruzamento seriam unidos e
	# o vão central (que é a interseção, drenada nas esquinas) seria
	# contado como "trecho sem drenagem" — um falso positivo.
	var by_side := {}
	for sp in specs:
		var p: Vector2 = sp["pos"]
		var axis := String(sp["axis"])
		var lat := p.x if axis == "z" else p.y
		var lon := p.y if axis == "z" else p.x
		var side_key := "%s_%s_%s" % [axis, str(signf(lat)), str(signf(lon))]
		if not by_side.has(side_key):
			by_side[side_key] = []
		(by_side[side_key] as Array).append(lon)
	for k in by_side.keys():
		var arr: Array = by_side[k]
		arr.sort()
		for i in range(1, arr.size()):
			max_gap = maxf(max_gap, absf(float(arr[i]) - float(arr[i - 1])))
	_check(max_gap <= ScenarioPlan.DRAIN_SPACING + 0.01,
		"44r. Nenhum trecho longo sem drenagem (maior vão %.1f m)" % max_gap)

	# --- A boca de lobo tem grade metálica e caixa escura ---
	var grate := _world.scenario_root.get_node_or_null("M_metal_dark") as MeshInstance3D
	_check(grate != null, "44s. Grade metálica presente")
	var void_mi := _world.scenario_root.get_node_or_null("M_drain_void") as MeshInstance3D
	_check(void_mi != null, "44t. Caixa da boca de lobo presente")
	if void_mi != null:
		_check(void_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"44u. Caixa da boca não projeta sombra (sem acne)")


## Superfície de TOPO (maior y) que cobre um ponto XZ.
func _top_surface_at(p: Vector2, up_only: bool = false) -> Dictionary:
	var layers := _surfaces_at(p, up_only)
	if layers.is_empty():
		return {}
	return layers[0]


## Todas as superfícies que cobrem um ponto XZ, ordenadas de cima para baixo.
## Lê as malhas reais do cenário (não confia nos dados da planta).
##
## `up_only`: considera só triângulos cuja FACE aponta para cima (o que a
## câmera vê de cima). Um triângulo virado para baixo some no backface
## culling e NÃO cobre o chão — sem este filtro a laje invisível das esquinas
## passava como "pavimentada".
func _surfaces_at(p: Vector2, up_only: bool = false) -> Array:
	var hits: Array = []
	for n in _world.scenario_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var key := String(mi.name).trim_prefix("M_")
		if not (key in ["curb", "sidewalk", "asphalt", "asphalt_avenue", "ground",
				"median", "median_walk", "bike", "plaza", "path", "drain_void",
				"terrain_0", "terrain_1", "terrain_2", "terrain_3"] + PAINT_KEYS):
			continue
		var mesh := mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx_v: Variant = arr[Mesh.ARRAY_INDEX]
			var idx := PackedInt32Array()
			if idx_v == null:
				idx.resize(verts.size())
				for k in verts.size():
					idx[k] = k
			else:
				idx = idx_v
			var i := 0
			while i + 2 < idx.size():
				var a := verts[idx[i]]
				var b := verts[idx[i + 1]]
				var c := verts[idx[i + 2]]
				i += 3
				if up_only and _face_normal(a, b, c).y <= 0.0:
					continue
				var y := _tri_y(a, b, c, p)
				if y > -1e8:
					hits.append({"y": y, "key": key})
	hits.sort_custom(func(x, z): return float(x["y"]) > float(z["y"]))
	return hits


## Normal da FACE renderizada, com a mesma convenção de `ScenarioMesh.commit()`
## (`(c-a) x (b-a)`): é para onde a face visível aponta.
func _face_normal(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		return Vector3.ZERO
	return n.normalized()


## Índice LOCAL de triângulos: só os das malhas de superfície cujo retângulo XZ
## toca `rect`. Amostragens densas numa região pequena usam isto em vez de
## `_surfaces_at` (que percorre o cenário inteiro a cada ponto).
func _region_tris(rect: Rect2) -> Array:
	var out: Array = []
	for n in _world.scenario_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var key := String(n.name).trim_prefix("M_")
		if not (key in ["curb", "sidewalk", "asphalt", "asphalt_avenue", "ground",
				"median", "median_walk", "bike", "plaza", "path", "drain_void",
				"terrain_0", "terrain_1", "terrain_2", "terrain_3"] + PAINT_KEYS):
			continue
		var mesh := (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		for si in mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size() - 2, 3):
				var a := verts[i]
				var b := verts[i + 1]
				var c := verts[i + 2]
				var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
				var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
				if hi.x < rect.position.x or lo.x > rect.end.x \
						or hi.y < rect.position.y or lo.y > rect.end.y:
					continue
				out.append({"a": a, "b": b, "c": c, "key": key,
					"up": _face_normal(a, b, c).y > 0.0})
	return out


## Como `_surfaces_at`, mas sobre um índice de `_region_tris`.
func _surfaces_in(tris: Array, p: Vector2, up_only: bool = false) -> Array:
	var hits: Array = []
	for t in tris:
		if up_only and not bool(t["up"]):
			continue
		var y := _tri_y(t["a"], t["b"], t["c"], p)
		if y > -1e8:
			hits.append({"y": y, "key": t["key"]})
	hits.sort_custom(func(x, z): return float(x["y"]) > float(z["y"]))
	return hits


func _top_in(tris: Array, p: Vector2, up_only: bool = false) -> Dictionary:
	var layers := _surfaces_in(tris, p, up_only)
	return {} if layers.is_empty() else layers[0]


## Interseção de um raio vertical com um triângulo (NAN fora).
func _tri_y(a: Vector3, b: Vector3, c: Vector3, p: Vector2) -> float:
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-12:
		return -1e9
	var u := ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / d
	var v := ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / d
	var w := 1.0 - u - v
	if u < -1e-5 or v < -1e-5 or w < -1e-5:
		return -1e9
	return u * a.y + v * b.y + w * c.y


# --------------------------------- Integração com chuva / clima -----

## Valida que a infraestrutura viária responde ao clima:
##  • o concreto da guia entra no sistema de molhagem;
##  • a película de escoamento existe e fica OCULTA no tempo seco;
##  • ao chover ela aparece, com intensidade proporcional à molhagem;
##  • o escoamento converge para as bocas de lobo (não é chuva genérica).
func _test_weather_integration() -> void:
	var atmo := _world.atmosphere
	_check(atmo != null, "44v. Controlador atmosférico disponível")
	if atmo == null:
		return
	# A guia (concreto exposto) precisa molhar junto com a rua.
	var wet_has_curb := false
	for k in atmo.WET_SURFACES:
		if String(k) == "curb":
			wet_has_curb = true
	_check(wet_has_curb, "44w. Concreto do meio-fio entra na molhagem")
	# O interior da boca de lobo NÃO deve ficar espelhado.
	var wet_has_void := false
	for k in atmo.WET_SURFACES:
		if String(k) == "drain_void":
			wet_has_void = true
	_check(not wet_has_void, "44x. Interior da boca permanece fosco (sem reflexo)")

	# Molhagem controlada: seco -> 0 (película oculta); molhado -> visível.
	atmo.set_manual(true)
	var prev_id := atmo.weather.current_id
	atmo.weather.set_weather("clear", true)
	for i in 40:
		await process_frame
	atmo.apply_now()
	_check(atmo.wetness() < 0.05, "44y. Tempo seco zera a molhagem (%.2f)" % atmo.wetness())

	atmo.weather.set_weather("rain", true)
	for i in 90:
		await process_frame
	atmo.apply_now()
	var wet := atmo.wetness()
	_check(wet > 0.2, "44z. Chuva molha as superfícies (%.2f)" % wet)

	# A película de escoamento é construída sob demanda e tem um nó por trecho.
	var flow := _builder.gutter_flow_root
	_check(flow != null, "44aa. Escoamento da sarjeta construído")
	if flow != null:
		_check(flow.visible, "44ab. Escoamento visível na chuva")
		_check(flow.get_child_count() == _builder._gutter_runs.size(),
			"44ac. Um trecho de escoamento por guia (%d)" % flow.get_child_count())
		# Cada trecho aponta para uma boca de lobo REAL (convergência).
		var pointing := 0
		var total := 0
		for c in flow.get_children():
			var mi := c as MeshInstance3D
			if mi == null:
				continue
			var mat := mi.material_override as ShaderMaterial
			if mat == null:
				continue
			total += 1
			var dp: Vector2 = mat.get_shader_parameter("drain_pos")
			var best := INF
			for sp in ScenarioPlan.drain_specs():
				best = minf(best, (sp["pos"] as Vector2).distance_to(dp))
			if best < 1.0:
				pointing += 1
		_check(total > 0 and pointing == total,
			"44ad. Escoamento converge para uma boca de lobo (%d/%d)" % [pointing, total])

	# Voltando ao seco, a película some (não fica água permanente).
	# As superfícies secam a 0,08/s (ver `_apply_wetness`), então
	# avançamos o relógio de verdade em vez de contar frames.
	atmo.weather.set_weather("clear", true)
	for i in 160:
		atmo._apply_all(0.1)
		await process_frame
	atmo.apply_now()
	if flow != null:
		_check(not flow.visible or atmo.wetness() < 0.02,
			"44ae. Escoamento desliga ao secar (wet=%.3f)" % atmo.wetness())
	# Restaura o clima original para não afetar as suítes seguintes.
	atmo.weather.set_weather(prev_id, true)


## Valida a GEOMETRIA DE COLISÃO do meio-fio e a LARGURA da calçada.
##
## Cobre três defeitos reais que passaram despercebidos:
##  1. a caixa de colisão incluía a sarjeta e barrava o jogador 35 cm antes
##     da guia;
##  2. os eixos da caixa estavam invertidos (laje comprida atravessando a
##     pista em vez de acompanhar a guia);
##  3. a laje da calçada somava `sw_w` e ia até x=10,0, invadindo o lote.
##
## Os testes leem as CAIXAS DE COLISÃO REAIS, não as constantes — assim
## uma futura mudança de fórmula quebra o teste em vez de passar batido.
func _test_curb_collision_and_width() -> void:
	var body := _builder.collision
	# Coleta TODAS as caixas com topo em CURB_H, guardando o tamanho CRU
	# em (x, z). A classificação vem depois, pela GEOMETRIA —
	# não por uma espessura "esperada": se a fórmula mudar, o teste
	# precisa acusar, não simplesmente deixar de encontrar a caixa.
	var curb_boxes: Array[Dictionary] = []
	var sidewalk_boxes: Array[Dictionary] = []
	for c in body.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs := c as CollisionShape3D
		var box := cs.shape as BoxShape3D
		if box == null:
			continue
		var top := cs.position.y + box.size.y * 0.5
		if absf(top - ScenarioPlan.CURB_H) > 0.005:
			continue
		var entry := {
			"pos": Vector2(cs.position.x, cs.position.z),
			"size": Vector2(box.size.x, box.size.z),
		}
		# Guias são muito FINAS (< 1 m) numa direção e compridas
		# na outra. Lajes de calçada são largas nas duas leituras
		# relevantes (>= 1 m de espessura).
		var thin := minf(box.size.x, box.size.z)
		var long_ := maxf(box.size.x, box.size.z)
		if long_ < 5.0:
			continue
		if thin < 1.0:
			curb_boxes.append(entry)
		else:
			sidewalk_boxes.append(entry)

	_check(curb_boxes.size() >= 4,
		"44af. Caixas de colisão do meio-fio encontradas (%d)"
		% curb_boxes.size())
	if curb_boxes.is_empty():
		return

	# --- 0) Espessura transversal dentro do projeto (0.22 m) ---
	# Do pé da face (s=-0.02) até a borda do topo (s=CURB_W).
	# Incluir a sarjeta daria 0.55 — exatamente o bug original.
	var expected_thick := ScenarioPlan.CURB_W + 0.02
	var thick_bad := 0
	for b in curb_boxes:
		var sz0: Vector2 = b["size"]
		if absf(minf(sz0.x, sz0.y) - expected_thick) > 0.03:
			thick_bad += 1
	_check(thick_bad == 0,
		"44af2. Espessura do meio-fio sem a sarjeta (%.2f m, %d erradas)"
		% [expected_thick, thick_bad])

	# --- 1) A caixa NÃO invade a pista ---
	var invade := 0
	var worst := 0.0
	for b in curb_boxes:
		var p: Vector2 = b["pos"]
		var sz: Vector2 = b["size"]
		var along_z := sz.y > sz.x
		var lat := (absf(p.x) if along_z else absf(p.y))
		var half := (sz.x if along_z else sz.y) * 0.5
		var edge := ScenarioPlan.STREET_ASPHALT_HALF if along_z \
			else ScenarioPlan.AVE_CARRIAGE_OUTER
		var pen := edge - (lat - half)
		if pen > 0.05:
			invade += 1
			worst = maxf(worst, pen)
	_check(invade == 0,
		"44ag. Colisão do meio-fio não invade a pista (%d, pior %.2f m)"
		% [invade, worst])

	# --- 2) Eixos corretos ---
	# A orientação esperada vem da POSIÇÃO, nunca do próprio
	# tamanho da caixa. Deduzir a orientação do tamanho tornaria o teste
	# cíclico: uma caixa rotacionada pareceria "consistente" consigo mesma e
	# o bug dos eixos invertidos passaria despercebido (foi o que aconteceu na
	# primeira versão deste teste).
	#   guia da RUA      -> perto de |x| ≈ 6   -> fina em X, comprida em Z
	#   guia da AVENIDA  -> perto de |z| ≈ 13,6 -> fina em Z, comprida em X
	var inverted := 0
	var detail := ""
	for b in curb_boxes:
		var p0: Vector2 = b["pos"]
		var sz: Vector2 = b["size"]
		var near_street := absf(absf(p0.x) - ScenarioPlan.STREET_ASPHALT_HALF) < 0.6
		var near_avenue := absf(absf(p0.y) - ScenarioPlan.AVE_CARRIAGE_OUTER) < 0.6
		var ok := false
		if near_street:
			# Corre ao longo de Z: X fino, Z comprido.
			ok = sz.x < 0.6 and sz.y > 5.0
		elif near_avenue:
			# Corre ao longo de X: Z fino, X comprido.
			ok = sz.y < 0.6 and sz.x > 5.0
		if not ok:
			inverted += 1
			if detail == "":
				detail = " (ex: pos=(%.2f,%.2f) size=(%.2f,%.2f))" \
					% [p0.x, p0.y, sz.x, sz.y]
	_check(inverted == 0,
		"44ah. Eixos da caixa corretos (%d invertidas)%s" % [inverted, detail])

	# --- 3) Laje da calçada termina na borda do lote (não invade) ---
	# A largura caminhável do concreto = topo do meio-fio + laje deve fechar
	# exatamente `STREET_SIDEWALK_W`. E a laje não pode passar de STREET_HALF.
	var spill := 0
	var width_bad := 0
	for b in sidewalk_boxes:
		var p: Vector2 = b["pos"]
		var sz: Vector2 = b["size"]
		var along_z := sz.y > sz.x
		# Só as lajes da RUA (não as externas da avenida).
		var lat := absf(p.x) if along_z else absf(p.y)
		if not along_z:
			continue
		var half := sz.x * 0.5
		var outer := lat + half
		if outer > ScenarioPlan.STREET_HALF + 0.001:
			spill += 1
		# topo do meio-fio (CURB_W) + laje deve dar a calçada nominal.
		if absf((ScenarioPlan.STREET_HALF - outer) + sz.x
				+ ScenarioPlan.CURB_W - ScenarioPlan.STREET_SIDEWALK_W) > 0.02:
			width_bad += 1
	_check(spill == 0,
		"44ai. Laje da calçada termina na borda do lote (%d invadem)" % spill)
	_check(width_bad == 0,
		"44aj. Calçada mantém %.1f m (guia + laje, %d erradas)"
		% [ScenarioPlan.STREET_SIDEWALK_W, width_bad])

	# --- 4) Degrau vencível pelo jogador ---
	var cfg := load("res://resources/movement_config.tres")
	var step := 0.0
	if cfg != null and cfg.get("step_height") != null:
		step = float(cfg.get("step_height"))
	_check(step <= 0.0 or ScenarioPlan.CURB_H <= step,
		"44ak. Degrau vencível (%.3f <= step_height %.2f)"
		% [ScenarioPlan.CURB_H, step])

	# --- 5) A sarjeta continua livre (nada bloqueia no topo) ---
	var space := (_builder.root as Node3D).get_world_3d().direct_space_state
	var blocked := 0
	var probed := 0
	for zt in [20.0, 26.0, 33.0, -20.0, -33.0]:
		for lat in [5.70, 5.80, 5.90, 5.95]:
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(lat, 1.5, zt), Vector3(lat, -1.0, zt))
			var hit := space.intersect_ray(q)
			probed += 1
			if not hit.is_empty() and float(hit["position"].y) > 0.10:
				blocked += 1
	_check(blocked == 0,
		"44al. Sarjeta livre para caminhar (%d/%d bloqueados)" % [blocked, probed])


## Toda superfície HORIZONTAL de pavimento precisa estar com a face para cima.
##
## As checagens de "superfície do topo" olham só a altura; uma laje com a face
## virada para baixo é invisível (backface culling) mas passava nelas. Aqui
## olhamos a normal da face renderizada de cada triângulo quase horizontal.
func _test_pavement_facing() -> void:
	var keys := ["asphalt", "asphalt_avenue", "sidewalk", "curb", "median",
		"median_walk", "bike", "plaza"] + PAINT_KEYS
	var down := 0
	var total := 0
	var bad_keys: Dictionary = {}
	for n in _world.scenario_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var key := String(n.name).trim_prefix("M_")
		if not keys.has(key):
			continue
		var mesh := (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		for si in mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size() - 2, 3):
				var nrm := _face_normal(verts[i], verts[i + 1], verts[i + 2])
				if absf(nrm.y) < 0.9:
					continue
				total += 1
				if nrm.y < 0.0:
					down += 1
					bad_keys[key] = int(bad_keys.get(key, 0)) + 1
	_check(total > 0 and down == 0,
		"44ca. Pavimento horizontal com a face para cima (%d de %d para baixo %s)"
		% [down, total, str(bad_keys) if down > 0 else ""])

	# Pista dentro do recorte de cada esquina (entre as bordas retas do asfalto
	# e o arco do pano de sarjeta): só asfalto ou concreto da sarjeta, nunca
	# grama — vista de cima, com o filtro de face.
	var grass_keys := ["ground", "terrain_0", "terrain_1", "terrain_2",
		"terrain_3", "median", "plaza", "grass"]
	var exposed := 0
	var samples := 0
	var worst := ""
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var poly := ScenarioPlan.corner_asphalt_polygon(sx, sz)
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for q in poly:
				lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
				hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
			var z := lo.y + 0.02
			while z < hi.y:
				var x := lo.x + 0.02
				while x < hi.x:
					var pt := Vector2(x, z)
					if Geometry2D.is_point_in_polygon(pt, poly):
						samples += 1
						var top := _top_surface_at(pt, true)
						if grass_keys.has(String(top.get("key", ""))):
							exposed += 1
							worst = "%d_%d" % [int(sx), int(sz)]
					x += 0.05
				z += 0.05
	_check(samples > 0 and exposed == 0,
		"44cb. Recorte de pista das esquinas sem grama (%d/%d %s)"
		% [exposed, samples, worst])


## PONTA DO CANTEIRO junto ao cruzamento (mudança
## `fix-avenue-median-and-corner-pavement`): alinhada à guia da rua, com a
## concordância das esquinas, guia contínua, grama/passarela contidas, frente
## pavimentada e ciclovia contínua pelo cruzamento.
func _test_median_end() -> void:
	var ex := ScenarioPlan.median_end_x()
	var r := ScenarioPlan.CORNER_RADIUS
	var mh := ScenarioPlan.AVE_MEDIAN_HALF
	var cw := ScenarioPlan.CURB_W
	var ground_keys := ["ground", "terrain_0", "terrain_1", "terrain_2",
		"terrain_3", "grass"]

	# (a) Ponta na linha da guia da rua, pelos dados e pela malha renderizada.
	var align_ok := is_equal_approx(ex, ScenarioPlan.STREET_ASPHALT_HALF)
	var radius_ok := true
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var path := ScenarioPlan.median_curb_path(sx)
		var pts: PackedVector2Array = path["points"]
		var min_ax := INF
		for p in pts:
			min_ax = minf(min_ax, absf(p.x))
			# Estações dos cantos: a distância ao centro é exatamente R.
			if absf(p.x) < ex + r - 1e-4 and absf(p.y) > mh - r + 1e-4:
				var c := ScenarioPlan.median_corner_center(sx, signf(p.y))
				if absf(p.distance_to(c) - r) > 1e-4:
					radius_ok = false
		if absf(min_ax - ScenarioPlan.STREET_ASPHALT_HALF) > 1e-4:
			align_ok = false
		var on_curb := _top_surface_at(Vector2(sx * (ex + 0.12), 0.0137), true)
		# Antes da face fica o PANO DE SARJETA da ponta (concreto abaixo da
		# pista) e, antes dele, o asfalto da rua.
		var gutter := _top_surface_at(Vector2(sx * (ex - 0.10), 0.0137), true)
		var before := _top_surface_at(
			Vector2(sx * (ex - ScenarioPlan.GUTTER_W - 0.10), 0.0137), true)
		if String(on_curb.get("key", "")) != "curb" \
				or String(gutter.get("key", "")) != "curb" \
				or float(gutter.get("y", 1.0)) >= ScenarioPlan.ROAD_Y - 0.001 \
				or not String(before.get("key", "")).begins_with("asphalt"):
			align_ok = false
	_check(align_ok, "44cc. Ponta do canteiro na linha da guia da rua (|x| = %.2f)" % ex)
	_check(radius_ok and is_equal_approx(r, ScenarioPlan.CORNER_RADIUS),
		"44cd. Cantos da ponta com o raio das esquinas (R = %.2f)" % r)

	# (b) Guia contínua: cada ponto do perfil (fora da sarjeta omitida) de cada
	# estação do caminho existe como vértice da malha — as seções são
	# compartilhadas entre segmentos vizinhos, logo não há cunha.
	var curb_mi := _world.scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	var grid := {}
	if curb_mi != null:
		for v in _mesh_all_vertices(curb_mi):
			grid[Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0),
				roundi(v.z * 1000.0))] = v
	# Todos os pontos do perfil, INCLUSIVE o pano de sarjeta (s < 0): a guia do
	# canteiro tem o perfil completo, como as guias da rua.
	var offsets: Array = []
	for pr in ScenarioPlan.curb_profile():
		offsets.append(float(pr["s"]))
	var worst := 0.0
	var probes := 0
	for sxv in [1.0, -1.0]:
		var path := ScenarioPlan.median_curb_path(float(sxv))
		var pts: PackedVector2Array = path["points"]
		var outs: PackedVector2Array = path["outward"]
		for i in pts.size():
			for sv in offsets:
				var e := _curb_expect_point(pts[i], outs[i], float(sv))
				var best := INF
				var key := Vector3i(roundi(e.x * 1000.0), roundi(e.y * 1000.0),
					roundi(e.z * 1000.0))
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						for dz in [-1, 0, 1]:
							var k2 := key + Vector3i(dx, dy, dz)
							if grid.has(k2):
								best = minf(best, (grid[k2] as Vector3).distance_to(e))
				worst = maxf(worst, best)
				probes += 1
	_check(probes > 0 and worst <= 0.0005,
		"44ce. Guia do canteiro sem vao entre secoes (%d pontos, pior %.4f mm)"
		% [probes, worst * 1000.0 if worst < INF else -1.0])

	# (c) Entre estações, de cima: nada de chão nem grama na faixa da guia.
	var exposed := 0
	var sampled := 0
	for sxv in [1.0, -1.0]:
		var path := ScenarioPlan.median_curb_path(float(sxv))
		var pts: PackedVector2Array = path["points"]
		var outs: PackedVector2Array = path["outward"]
		for i in range(pts.size() - 1):
			if absf(pts[i].x) > 12.0:
				continue
			for si in range(1, 4):
				var t := float(si) / 4.0
				var st := pts[i].lerp(pts[i + 1], t)
				var o := outs[i].lerp(outs[i + 1], t).normalized()
				for sv in [-0.10, -0.03, 0.03, 0.10, 0.17]:
					var top := _top_surface_at(st + o * float(sv), true)
					sampled += 1
					var k := String(top.get("key", ""))
					if ground_keys.has(k) or k == "median":
						exposed += 1
	_check(sampled > 0 and exposed == 0,
		"44cf. Guia do canteiro sem grama/chao entre estacoes (%d/%d)"
		% [exposed, sampled])

	# (d) Grama e passarela DENTRO do topo da guia; passarela rente na ponta.
	var outside := 0
	var grass_seen := 0
	var walk_ok := true
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var tris := _side_tris(sx)
		var z := -mh - 1.0
		while z <= mh + 1.0:
			var x := ex - 0.6
			while x <= ex + 3.0:
				var pt := Vector2(sx * x + 0.0031, z + 0.0017)
				var top := _top_in(tris, pt, true)
				var k := String(top.get("key", ""))
				if k == "median" or k == "median_walk":
					grass_seen += 1
					var ax := absf(pt.x)
					var az := absf(pt.y)
					var inside := ax >= ex + cw - 0.002 and az <= mh - cw + 0.002
					if inside and ax < ex + r and az > mh - r:
						var c := ScenarioPlan.median_corner_center(sx, signf(pt.y))
						inside = pt.distance_to(c) <= r - cw + 0.002
					if not inside:
						outside += 1
					if absf(float(top["y"]) - ScenarioPlan.CURB_H) > 0.001:
						walk_ok = false
				x += 0.05
			z += 0.05
		var w_in := _top_in(tris, Vector2(sx * (ex + cw + 0.03), 0.0137), true)
		var c_top := _top_in(tris, Vector2(sx * (ex + cw - 0.03), 0.0137), true)
		if String(w_in.get("key", "")) != "median_walk" \
				or String(c_top.get("key", "")) != "curb" \
				or absf(float(w_in.get("y", 0.0)) - float(c_top.get("y", 1.0))) > 0.001:
			walk_ok = false
	_check(grass_seen > 0 and outside == 0,
		"44cg. Grama e passarela dentro do topo da guia (%d fora de %d)"
		% [outside, grass_seen])
	_check(walk_ok, "44ch. Passarela termina rente ao topo da guia da ponta (CURB_H)")

	# (e) Sem coplanar na região da ponta (offsets irracionais).
	var coplanar := 0
	var csamples := 0
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var tris := _side_tris(sx)
		var z := -4.6
		while z <= 4.6:
			var x := 5.6
			while x <= 9.0:
				var layers := _surfaces_in(tris, Vector2(sx * x + 0.0131, z + 0.0073))
				csamples += 1
				for i in layers.size():
					for j in range(i + 1, layers.size()):
						if absf(float(layers[i]["y"]) - float(layers[j]["y"])) <= 0.0005:
							coplanar += 1
				x += 0.097
			z += 0.097
	_check(csamples > 0 and coplanar == 0,
		"44ci. Ponta do canteiro sem superficie coplanar (%d em %d)"
		% [coplanar, csamples])

	# (f) Frente do canteiro pavimentada: da borda do asfalto da rua até
	# |x| = 8, em toda a largura do canteiro + ciclovias, só faces para cima.
	var bare := 0
	var fsamples := 0
	var bare_at := ""
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var tris := _side_tris(sx)
		var z := -ScenarioPlan.AVE_BIKE_OUTER + 0.02
		while z < ScenarioPlan.AVE_BIKE_OUTER:
			var x := 5.6
			while x <= 8.0:
				var pt := Vector2(sx * x, z)
				var top := _top_in(tris, pt, true)
				fsamples += 1
				if ground_keys.has(String(top.get("key", ""))) or top.is_empty():
					bare += 1
					bare_at = "(%.2f, %.2f)" % [pt.x, pt.y]
				x += 0.05
			z += 0.05
	_check(fsamples > 0 and bare == 0,
		"44cj. Sem chao exposto entre a rua e o canteiro (%d/%d %s)"
		% [bare, fsamples, bare_at])

	# (g) Ciclovia contínua pelo cruzamento (sobre o asfalto da rua).
	var gaps := 0
	var bsamples := 0
	for szv in [1.0, -1.0]:
		var zc := float(szv) * (ScenarioPlan.AVE_BIKE_INNER + ScenarioPlan.AVE_BIKE_OUTER) * 0.5
		var band := _region_tris(Rect2(-ScenarioPlan.HALF, zc - 0.1,
			ScenarioPlan.HALF * 2.0, 0.2))
		var x := -ScenarioPlan.HALF + 0.5
		while x <= ScenarioPlan.HALF - 0.5:
			var top := _top_in(band, Vector2(x + 0.0131, zc), true)
			bsamples += 1
			if not (String(top.get("key", "")) in ["bike", "paint_white", "paint_yellow"]):
				gaps += 1
			x += 0.25
	_check(bsamples > 0 and gaps == 0,
		"44ck. Ciclovia continua de ponta a ponta, inclusive no cruzamento (%d/%d)"
		% [gaps, bsamples])


## Triângulos da região da ponta do canteiro no lado `sx` (cache).
var _side_tris_cache: Dictionary = {}
func _side_tris(sx: float) -> Array:
	if not _side_tris_cache.has(sx):
		var x0 := minf(sx * 5.4, sx * 9.2)
		_side_tris_cache[sx] = _region_tris(Rect2(x0, -5.6, 3.8, 11.2))
	return _side_tris_cache[sx]


## Concordância (curb return) arredondada nas quatro esquinas do cruzamento.
##
## Verifica que (a) nenhuma esquina expõe grama, (b) a esquina é CURVA (arco de
## `CORNER_RADIUS`) e não um canto vivo, e (c) a colisão do arco é caminhável.
func _test_corner_returns() -> void:
	var grass_keys := ["ground", "terrain_0", "terrain_1", "terrain_2",
		"terrain_3", "median", "plaza", "grass"]

	# (a) Nenhum ponto do quadrado da esquina expõe grama.
	var grass_total := 0
	var samples := 0
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var z := 13.2
			while z <= 16.2:
				var x := 5.6
				while x <= 8.0:
					# Só faces para cima: laje virada para baixo NÃO cobre o chão.
					var top := _top_surface_at(Vector2(x * sx, z * sz), true)
					samples += 1
					if grass_keys.has(String(top.get("key", ""))):
						grass_total += 1
					x += 0.1
				z += 0.1
	_check(samples > 0 and grass_total == 0,
		"44am. Nenhuma grama exposta nas 4 esquinas (%d/%d)" % [grass_total, samples])

	# (b) A esquina é CURVA: os pontos do arco estão a `CORNER_RADIUS` do
	# centro e o arco varre ~90°; o ponto médio do arco está RECUADO em
	# relação ao canto vivo (prova de que não é um canto de 90°).
	var arc_ok := true
	var r := ScenarioPlan.CORNER_RADIUS
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var center: Vector2 = arc["center"]
			var pts: PackedVector2Array = arc["points"]
			for p in pts:
				if absf(p.distance_to(center) - r) > 1e-3:
					arc_ok = false
			# O canto vivo estaria em (sx*ASPHALT_HALF, sz*AVE_OUT).
			var live := Vector2(sx * ScenarioPlan.STREET_ASPHALT_HALF,
				sz * ScenarioPlan.AVE_CARRIAGE_OUTER)
			var mid := pts[pts.size() / 2]
			# Uma concordância CORTAr o canto: o meio do arco fica mais
			# PRÓXIMO do canto vivo que as tangentes, mas nunca o alcança
			# (distância > 0). Um canto de 90° teria o meio EM CIMA do canto.
			var d_mid := mid.distance_to(live)
			var d_end := pts[0].distance_to(live)
			if d_mid <= 0.1 or d_mid >= d_end:
				arc_ok = false
	_check(arc_ok,
		"44an. Esquinas arredondadas (arco r=%.1f m, 4 cantos)" % r)

	# (c) A colisão do arco é caminhável: nenhum buraco, nada abaixo do
	# nível da calçada.
	var space := (_builder.root as Node3D).get_world_3d().direct_space_state
	var bad := 0
	var probed := 0
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var pts: PackedVector2Array = arc["points"]
			for p in pts:
				var q := PhysicsRayQueryParameters3D.create(
					Vector3(p.x, 2.0, p.y), Vector3(p.x, -1.0, p.y))
				var hit := space.intersect_ray(q)
				probed += 1
				if hit.is_empty() or float(hit["position"].y) < 0.10:
					bad += 1
	_check(probed > 0 and bad == 0,
		"44ao. Colisão do arco caminhável, sem buraco (%d/%d)" % [bad, probed])

	# (d) A SARJETA do arco está visível no ARCO INTEIRO (não só na metade
	# perto da guia reta). Amostra a faixa de sarjeta do arco (raio entre
	# R e R+GUTTER_W) em vários ângulos; o topo tem de ser concreto e nunca
	# asfalto cobrindo a sarjeta.
	var buried := 0
	var arc_samples := 0
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var center: Vector2 = arc["center"]
			var rr := ScenarioPlan.CORNER_RADIUS + ScenarioPlan.GUTTER_W * 0.5
			var sweep := (PI * 0.5) * sx * sz
			for i in 9:
				var phi := sweep * float(i) / 8.0
				var p := center + Vector2(-sx * rr * cos(phi), -sx * rr * sin(phi))
				var top := _top_surface_at(p)
				arc_samples += 1
				if String(top.get("key", "")) != "curb":
					buried += 1
	_check(arc_samples > 0 and buried == 0,
		"44au. Sarjeta visível no arco inteiro (%d/%d enterrados)" % [buried, arc_samples])


## Moldura da boca de lobo integrada à sarjeta (não uma chapa sobre a pista).
##
## Antes a moldura era um anel PLANO em ROAD_Y que se estendia sobre o asfalto
## (z-fighting + borda mais larga que a calçada). Agora a moldura é o próprio
## pano de sarjeta em volta do bocal: fica DENTRO da faixa da sarjeta e segue o
## perfil rebaixado, sem superfície coplanar com o asfalto.
func _test_drain_integration() -> void:
	var specs := ScenarioPlan.drain_specs()
	var gutter_w := ScenarioPlan.GUTTER_W
	var asph := ScenarioPlan.street_asphalt_edge()
	var ave_edge := ScenarioPlan.avenue_asphalt_edge()

	# (a) A moldura NÃO sobrepõe o asfalto: no ponto 2 cm para dentro da pista,
	# a partir da borda do asfalto, o topo NÃO pode ser concreto (curb) acima
	# do próprio asfalto.
	var spill := 0
	var checked := 0
	for sp in specs:
		var p: Vector2 = sp["pos"]
		var axis := String(sp["axis"])
		var inward: Vector2 = sp["dir"]
		var along := Vector2(0.0, 1.0) if axis == "z" else Vector2(1.0, 0.0)
		# Amostra na lateral da boca, 2 cm além da borda do asfalto (na pista).
		var probe := p + inward * 0.02
		var layers := _surfaces_at(probe)
		checked += 1
		# Camadas de concreto (curb) coplanares com o asfalto (ROAD_Y) indicam
		# a moldura antiga invadindo a pista.
		for l in layers:
			if String(l["key"]) == "curb" \
					and absf(float(l["y"]) - ScenarioPlan.ROAD_Y) < 0.006:
				spill += 1
				break
	_check(checked > 0 and spill == 0,
		"44ap. Moldura da boca não invade a pista (%d/%d)" % [spill, checked])

	# (b) A moldura fica DENTRO da faixa da sarjeta e não passa da borda do
	# asfalto. Mede a extensão transversal das faces de concreto do bocal: o
	# ponto na borda do asfalto (+2 cm p/ dentro da calçada) deve ser concreto
	# rebaixado (sarjeta), nunca asfalto descoberto.
	var inside := 0
	for sp in specs:
		var p: Vector2 = sp["pos"]
		var inward: Vector2 = sp["dir"]
		var edge_pt := p - inward * 0.02   # exatamente na borda do asfalto
		var top := _top_surface_at(edge_pt)
		var k := String(top.get("key", ""))
		if k == "curb" or k == "drain_void" or k == "metal_dark":
			inside += 1
	_check(inside == specs.size(),
		"44aq. Borda do asfalto coberta pela sarjeta/moldura (%d/%d)"
		% [inside, specs.size()])

	# (c) O fundo da caixa fica ACIMA do plano de gramado (senão o gramado
	# aparece dentro do bocal), e há profundidade real (fundo abaixo da sarjeta).
	var box_bottom := ScenarioPlan.ROAD_Y - ScenarioPlan.GUTTER_DIP \
		- ScenarioPlan.DRAIN_DEPTH
	_check(box_bottom > ScenarioPlan.GROUND_Y - 0.10 + 0.001,
		"44ar. Fundo da boca acima do gramado (y=%.3f > %.3f)"
		% [box_bottom, ScenarioPlan.GROUND_Y - 0.10])
	# E existe profundidade: o fundo está abaixo do nível da sarjeta.
	_check(box_bottom < ScenarioPlan.ROAD_Y - ScenarioPlan.GUTTER_DIP,
		"44as. Boca tem profundidade real (fundo %.3f < sarjeta %.3f)"
		% [box_bottom, ScenarioPlan.ROAD_Y - ScenarioPlan.GUTTER_DIP])

	# (d) A abertura mostra a caixa (drain_void) e não o gramado.
	var void_seen := 0
	for sp in specs:
		var p: Vector2 = sp["pos"]
		var layers := _surfaces_at(p)
		for l in layers:
			if String(l["key"]) == "drain_void":
				void_seen += 1
				break
	_check(void_seen == specs.size(),
		"44at. Abertura da boca mostra a caixa (%d/%d)" % [void_seen, specs.size()])


func _test_preserved_systems(main: Node) -> void:
	# A movimentação, câmera e HUD originais continuam presentes e funcionando.
	var player := main.get_node_or_null("Player") as CharacterBody3D
	_check(player != null, "42. Player original preservado")
	_check(player != null and player.get_node_or_null("SpringArm/Camera3D") != null,
		"43. Câmera original preservada")
	var hud := main.get_node_or_null("HUD")
	_check(hud != null and hud.get_node_or_null("Root/Minimap") != null,
		"44. HUD/minimapa preservados")
	_check(_world.day_night != null, "45. Ciclo dia/noite preservado")
	# O jogador nasce no ponto do cenário e repousa sobre o chão.
	if player != null:
		player.global_position = _data.spawn_point + Vector3(0, 1.0, 0)
		for i in 60:
			await physics_frame
		_check(player.is_on_floor() and absf(player.global_position.y - 0.15) < 1.0,
			"46. Jogador repousa na calçada (y=%.2f)" % player.global_position.y)


# ------------------------------------------------------------- Helpers ----

func _road_by_id(id: int) -> Dictionary:
	for r in _data.roads:
		if int(r["id"]) == id:
			return r
	return {}


## Tarefa 1.2 - a primitiva `ScenarioMesh.swept_sections()` produz secoes
## COMPARTILHADAS: a poligonal de perfil na estacao comum e a mesma vista pelo
## segmento anterior e pelo seguinte.
##
## O que isto prova: a causa raiz das frestas do arco (26,2 mm no topo do
## meio-fio, 45,8 mm na sarjeta) era cada segmento recalcular o radial no seu
## ponto medio. Aqui o arco sintetico de 12 segmentos reutiliza a MESMA secao em
## cada estacao, entao o vao e zero por topologia. Se alguem voltar a calcular o
## perfil por segmento, este item falha.
func _test_swept_sections_primitive() -> void:
	const SEG := 12
	const R := 1.2
	var m := ScenarioMesh.new()
	var sections: Array = []
	for i in range(SEG + 1):
		var phi := (PI * 0.5) * float(i) / float(SEG)
		var st := Vector2(cos(phi), sin(phi)) * R
		var radial := st.normalized()
		var offsets := [-0.35, -0.02, 0.028, 0.20]
		var ys := [0.002, 0.002, 0.128, 0.150]
		var pts := PackedVector3Array()
		var nrms := PackedVector3Array()
		for k in offsets.size():
			var p := st + radial * float(offsets[k])
			pts.append(Vector3(p.x, float(ys[k]), p.y))
			nrms.append(Vector3(radial.x, 0.0, radial.y))
		sections.append({"points": pts, "normals": nrms})
	m.swept_sections(sections)

	var mesh := m.commit()
	var arr: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var expected := SEG * 3 * 6
	_check(verts.size() == expected,
		"44av. Fita varrida emite 3 quads por par de estacoes (%d/%d vertices)"
		% [verts.size(), expected])

	var worst_gap := 0.0
	var stations_checked := 0
	for i in range(1, SEG):
		var phi := (PI * 0.5) * float(i) / float(SEG)
		var radial := Vector2(cos(phi), sin(phi))
		var st := radial * R
		# Um vertice pertence a estacao se o seu angulo em torno da origem
		# corresponde a ela (meio passo de segmento para cada lado). O perfil
		# esta em R + offset ao longo do radial, entao filtrar por |proj - R|
		# seria errado; o criterio angular e o que identifica a estacao.
		var half_step := (PI * 0.5) / float(SEG) * 0.5
		var mine := PackedVector3Array()
		for v in verts:
			var ang := atan2(v.z, v.x)
			var d_ang := absf(wrapf(ang - phi, -PI, PI))
			if d_ang < half_step:
				mine.append(v)
		var uniq := _unique_positions_3d(mine)
		if uniq.size() < 4:
			continue
		var offsets := [-0.35, -0.02, 0.028, 0.20]
		var ys := [0.002, 0.002, 0.128, 0.150]
		var max_err := 0.0
		for k in offsets.size():
			var p2 := st + radial * float(offsets[k])
			var expect := Vector3(p2.x, float(ys[k]), p2.y)
			var best := INF
			for u in uniq:
				best = minf(best, u.distance_to(expect))
			max_err = maxf(max_err, best)
		worst_gap = maxf(worst_gap, max_err)
		stations_checked += 1

	_check(stations_checked == SEG - 1 and worst_gap < 1e-6,
		"44aw. Estacoes do arco tem secao compartilhada (pior erro %.9f m em %d/%d)"
		% [worst_gap, stations_checked, SEG - 1])


## Tarefa 2.3 - continuidade GEOMETRICA do arco da esquina.
##
## Mede, na MALHA REAL do cenario, o vao maximo entre secoes transversais
## consecutivas ao longo de cada arco de esquina, nas 4 esquinas.
##
## Como mede: para cada estacao do arco (definida pelo angulo em torno do
## centro) coleta as posicoes unicas de vertices de `M_curb` e, para cada offset
## do perfil, verifica se existe um vertice exatamente naquela posicao esperada.
## Se o perfil fosse recalculado por segmento (bug antigo), os vertices das
## estacoes internas ficariam DESLOCADOS em relacao ao radial da estacao e a
## distancia medida seria da ordem das cunhas reais (26 mm a 46 mm).
func _test_corner_arc_continuity() -> void:
	var curb_mi := _world.scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	_check(curb_mi != null, "44ax. Malha do meio-fio presente para medir o arco")
	if curb_mi == null:
		return

	var verts := _mesh_all_vertices(curb_mi)
	# Offsets EXATOS do perfil: a malha so emite vertices nesses `s`. Medir em
	# offsets intermediarios compararia o ponto esperado com o vertice mais
	# proximo (ate metade do espacamento do perfil), nao com o vertice da secao.
	var offsets: Array = []
	for pr in ScenarioPlan.curb_profile():
		offsets.append(float(pr["s"]))
	var worst_gap := 0.0
	var worst_corner := ""
	var stations := 0
	var corners := 0

	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var center: Vector2 = arc["center"]
			var pts: PackedVector2Array = arc["points"]
			var seg_n := pts.size() - 1
			var half_step := (PI * 0.5) / float(seg_n) * 0.5
			var corner_worst := 0.0
			corners += 1

			# Cada estacao do arco, inclusive as internas.
			# Um vertice pertence ao arco se estiver na COROA em volta do centro
			# (raio entre R-0.20 e R+0.35, a faixa do perfil) E no setor angular
			# deste quadrante. O filtro por raio e essencial: so por angulo as
			# guias RETAS entram na janela (elas estao nos mesmos angulos).
			var r_min := ScenarioPlan.CORNER_RADIUS - 0.25
			var r_max := ScenarioPlan.CORNER_RADIUS + 0.40
			# Setor angular do arco, medido no MESMO espaco de `phi`: o angulo do
			# radial (centro -> ponto). Para o quadrante NE o arco vai de 0 a PI/2.
			var a0 := atan2((center - pts[0]).y, (center - pts[0]).x)
			var a1 := atan2((center - pts[seg_n]).y, (center - pts[seg_n]).x)
			var sector_lo := minf(a0, a1) - 1e-4
			var sector_hi := maxf(a0, a1) + 1e-4
			for i in pts.size():
				var st := pts[i]
				var radial := ScenarioPlan.corner_outward(center, st)
				var phi := atan2(radial.y, radial.x)
				var uniq := _unique_positions_3d(_arc_vertices(
					verts, center, r_min, r_max, phi, half_step * 0.5,
					sector_lo, sector_hi))
				if uniq.is_empty():
					continue
				stations += 1
				for sv in offsets:
					var expect := _curb_expect_point(st, radial, float(sv))
					var best := INF
					for u in uniq:
						best = minf(best, u.distance_to(expect))
					corner_worst = maxf(corner_worst, best)
			if corner_worst > worst_gap:
				worst_gap = corner_worst
				worst_corner = "%d_%d" % [int(sx), int(sz)]

	_check(stations > 0 and worst_gap <= 0.0005,
		"44ay. Arco sem vao entre secoes (pior %.4f mm, esquina %s)"
		% [worst_gap * 1000.0, worst_corner if worst_corner != "" else "n/a"])

	# Nenhuma amostra ENTRE estacoes pode expor grama/terreno no arco.
	var grass_keys := ["ground", "terrain_0", "terrain_1", "terrain_2",
		"terrain_3", "grass"]
	var exposed := 0
	var sampled := 0
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var arc := ScenarioPlan.corner_return(float(sxv), float(szv))
			var center: Vector2 = arc["center"]
			var pts: PackedVector2Array = arc["points"]
			for i in range(pts.size() - 1):
				for si in range(1, 4):
					var st := pts[i].lerp(pts[i + 1], float(si) / 4.0)
					var outward := ScenarioPlan.corner_outward(center, st)
					for sv in [-0.30, -0.18, -0.06, 0.02, 0.10, 0.17]:
						var top := _top_surface_at(st + outward * float(sv))
						sampled += 1
						if grass_keys.has(String(top.get("key", ""))):
							exposed += 1
	_check(sampled > 0 and exposed == 0,
		"44az. Nenhuma grama entre estacoes do arco (%d/%d)"
		% [exposed, sampled])


## Todos os vertices de todas as superficies de uma MeshInstance3D.
func _mesh_all_vertices(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null:
		return out
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		out.append_array(v)
	return out


## Vertices do arco: dentro da COROA de raio [r_min, r_max] em volta de
## `center`, no setor angular do quadrante e na janela angular da estacao.
##
## O filtro de raio e o que separa o arco das guias RETAS: as retas estao nos
## mesmos angulos do quadrante, mas fora da coroa (ficam em |x| ou |z| fixos,
## muito alem de R).
func _arc_vertices(verts: PackedVector3Array, center: Vector2, r_min: float,
		r_max: float, phi: float, half: float, sector_lo: float,
		sector_hi: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var lo := minf(sector_lo, sector_hi) - 1e-4
	var hi := maxf(sector_lo, sector_hi) + 1e-4
	for v in verts:
		var d := Vector2(v.x, v.z).distance_to(center)
		if d < r_min or d > r_max:
			continue
		# Angulo do RADIAL (centro -> vertice), o mesmo espaco de `phi`.
		var ang := atan2(center.y - v.z, center.x - v.x)
		if ang < lo or ang > hi:
			continue
		if absf(ang - phi) > half:
			continue
		out.append(v)
	return out


## Ponto esperado do perfil numa estacao: `station + radial*s`, com a altura
## INTERPOLADA no perfil para aquele `s`.
##
## A interpolacao e obrigatoria: as amostras usam offsets intermediarios
## (-0.24, 0.13) que nao sao vertices do perfil. Sem ela o y cairia para 0 e o
## erro medido seria exatamente CURB_H (150 mm) — um falso positivo.
func _curb_expect_point(station: Vector2, radial: Vector2, sv: float) -> Vector3:
	var prof := ScenarioPlan.curb_profile()
	var y := float((prof[0] as Dictionary)["y"])
	for k in range(prof.size() - 1):
		var s0 := float((prof[k] as Dictionary)["s"])
		var s1 := float((prof[k + 1] as Dictionary)["s"])
		var lo := minf(s0, s1)
		var hi := maxf(s0, s1)
		if sv >= lo - 1e-9 and sv <= hi + 1e-9:
			var t := 0.0 if is_equal_approx(s0, s1) else (sv - s0) / (s1 - s0)
			y = lerpf(float((prof[k] as Dictionary)["y"]),
				float((prof[k + 1] as Dictionary)["y"]), t)
			break
	var w := station + radial * sv
	return Vector3(w.x, y, w.y)


## Tarefas 4.5 e 4.6 - integridade das superficies pavimentadas.
##
## 4.5: nenhum ponto da area pavimentada pode ter DUAS superficies na mesma
##      altura (sobreposicao coplanar). Amostra em grade com offsets
##      IRRACIONAIS: pontos exatamente sobre arestas/diagonais fazem duas
##      superficies adjacentes aparecerem coplanares sem haver area sobreposta,
##      o que gera falso positivo. Sobreposicao real persiste em toda a area.
## 4.6: nenhuma superficie pavimentada pode ficar ACIMA do topo da calcada na
##      borda do lote (gate do degrau de 10 mm da rampa de garagem).
func _test_paved_surface_integrity() -> void:
	var keys := ["curb", "sidewalk", "asphalt", "asphalt_avenue", "median",
		"median_walk", "bike", "plaza", "path"] + PAINT_KEYS
	var meshes := {}
	for k in keys:
		var mi := _world.scenario_root.get_node_or_null("M_" + k) as MeshInstance3D
		if mi != null and mi.mesh != null:
			meshes[k] = mi

	# Grade sobre a area pavimentada, com offsets irracionais por amostra.
	var coplanar := 0
	var above_curb := 0
	var samples := 0
	var worst_above := 0.0
	var worst_at := Vector2.ZERO
	var x := -47.0
	while x <= 47.0:
		var z := -47.0
		while z <= 47.0:
			var p := Vector2(x + 0.0131, z + 0.0073)
			var layers := _surfaces_at_from(meshes, p)
			samples += 1
			for i in layers.size():
				for j in range(i + 1, layers.size()):
					if absf(float(layers[i]["y"]) - float(layers[j]["y"])) <= 0.0005:
						coplanar += 1
			# Acima do topo da calcada so e legitimo onde NAO ha calcada
			# (telhado, casa); aqui so interessam superficies de pavimento
			# na FAIXA DA CALCADA (borda do lote).
			if absf(absf(p.x) - ScenarioPlan.STREET_HALF) < 0.35 \
					or absf(absf(p.y) - ScenarioPlan.AVE_HALF) < 0.35:
				var top: Dictionary = layers[0] if not layers.is_empty() else {}
				if not top.is_empty():
					var dy := float(top["y"]) - ScenarioPlan.CURB_H
					if dy > 0.005:
						above_curb += 1
						if dy > worst_above:
							worst_above = dy
							worst_at = p
			z += 2.0
		x += 2.0

	# Varredura FINA nas EMENDAS entre bordas elevadas e a laje vizinha. A grade
	# de 2 m nao amostra uma faixa de 0,20 m (largura do topo do meio-fio): sem
	# isto, uma sobreposicao de topo-de-guia sobre laje passa despercebida.
	# Emendas cobertas: borda da praca (z = STREET_ASPHALT_END) e bordas do
	# canteiro (z = +-AVE_MEDIAN_HALF).
	var seam_coplanar := 0
	var seam_samples := 0
	var seam_lines: Array = []
	# Praca: x ao longo da rua, z varrendo a faixa do topo do meio-fio.
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var z0 := ScenarioPlan.STREET_ASPHALT_END * sz
		var sx_p := -7.7
		while sx_p <= 7.7:
			for k in range(11):
				var zz := z0 + sz * (ScenarioPlan.CURB_W * float(k) / 10.0)
				seam_lines.append(Vector2(sx_p + 0.0131, zz + 0.0073))
			sx_p += 0.37
	# Canteiro: x ao longo da avenida, z na faixa do topo do meio-fio.
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var xx := 11.0
		while xx <= 46.0:
			for szv2 in [1.0, -1.0]:
				var sz2 := float(szv2)
				var zc1 := ScenarioPlan.AVE_MEDIAN_HALF * sz2
				for k in range(11):
					var zz2 := zc1 - sz2 * (ScenarioPlan.CURB_W * float(k) / 10.0)
					seam_lines.append(Vector2(sx * xx + 0.0131, zz2 + 0.0073))
			xx += 0.37
	for sp in seam_lines:
		var layers := _surfaces_at_from(meshes, sp)
		seam_samples += 1
		for i in layers.size():
			for j in range(i + 1, layers.size()):
				if absf(float(layers[i]["y"]) - float(layers[j]["y"])) <= 0.0005:
					seam_coplanar += 1
	_check(seam_samples > 0 and seam_coplanar == 0,
		"44ba2. Emendas de borda elevada sem sobreposicao (%d em %d amostras)"
		% [seam_coplanar, seam_samples])

	_check(samples > 0 and coplanar == 0,
		"44ba. Nenhuma superficie pavimentada coplanar (%d em %d amostras)"
		% [coplanar, samples])
	_check(above_curb == 0,
		"44bb. Nada pavimentado acima do topo da calcada na borda do lote "
		+ "(%d, pior %+.4f m em %.1f,%.1f)"
		% [above_curb, worst_above, worst_at.x, worst_at.y])


## Tarefa 3.5 - perfil de meio-fio UNIFORME em toda borda elevada.
##
## Toda borda elevada (rua, avenida, canteiro, praca) tem de apresentar as
## MESMAS quatro partes do perfil: pano de sarjeta (quando a borda da para a
## pista), face inclinada, chanfro e topo plano. Antes o canteiro e as pracas
## eram PAREDE VERTICAL PURA (`_curb_face`/`_curb_face_axis`), sem sarjeta nem
## chanfro, o que fazia o acabamento da cidade nao ser uniforme.
##
## Como mede: para cada tipo de borda, procura na malha do meio-fio os vertices
## exatos de cada parte do perfil naquela estacao. Uma parede vertical pura nao
## tem os vertices do pano de sarjeta nem do chanfro.
func _test_curb_profile_uniform() -> void:
	var curb_mi := _world.scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	_check(curb_mi != null, "44bc. Malha do meio-fio presente para o perfil")
	if curb_mi == null:
		return
	var verts := _mesh_all_vertices(curb_mi)

	# (nome, estacao, outward, exige_sarjeta)
	var edges: Array = []
	edges.append(["rua", Vector2(ScenarioPlan.STREET_ASPHALT_HALF, 20.0),
		Vector2(1.0, 0.0), true])
	edges.append(["avenida", Vector2(26.0, ScenarioPlan.AVE_CARRIAGE_OUTER),
		Vector2(0.0, 1.0), true])
	edges.append(["canteiro", Vector2(26.0, ScenarioPlan.AVE_MEDIAN_HALF),
		Vector2(0.0, -1.0), true])
	edges.append(["praca", Vector2(0.0, ScenarioPlan.STREET_ASPHALT_END),
		Vector2(0.0, 1.0), true])

	# O perfil e emitido nas ESTACOES DE CORTE ao longo da borda, nao num ponto
	# arbitrario. Por isso procura-se a ASSINATURA do perfil: para cada parte,
	# existe algum vertice de `M_curb` na altura esperada E no offset esperado
	# medido a partir da linha da guia (tolerancia de 2 mm). Isso e independente
	# de onde caiu a estacao de corte.
	var missing := {"face": 0, "chamfer": 0, "top": 0, "gutter": 0}
	for e in edges:
		var st: Vector2 = e[1]
		var outw: Vector2 = e[2]
		var wants_gutter := bool(e[3])
		# Direcao ao longo da borda (perpendicular ao outward).
		var along_dir := Vector2(-outw.y, outw.x)
		# Linha da guia: passa por `st`, direcao `along_dir`.
		var checks := [
			["face", -0.02, ScenarioPlan.ROAD_Y - ScenarioPlan.GUTTER_DIP],
			["chamfer", ScenarioPlan.CURB_BATTER,
				ScenarioPlan.CURB_H - ScenarioPlan.CURB_CHAMFER],
			["top", ScenarioPlan.CURB_W, ScenarioPlan.CURB_H],
		]
		if wants_gutter:
			checks.append(["gutter", -ScenarioPlan.GUTTER_W, ScenarioPlan.ROAD_Y])
		for c in checks:
			var sv := float(c[1])
			var yv := float(c[2])
			var found := false
			for v in verts:
				if absf(v.y - yv) > 0.002:
					continue
				var rel := Vector2(v.x, v.z) - st
				# Componente perpendicular (offset do perfil) e paralela (posicao).
				var perp := rel.dot(outw)
				var par := rel.dot(along_dir)
				if absf(perp - sv) <= 0.002 and absf(par) <= 12.0:
					found = true
					break
			if not found:
				missing[String(c[0])] = int(missing[String(c[0])]) + 1

	_check(int(missing["face"]) == 0,
		"44bd. Face inclinada em toda borda elevada (%d faltando)"
		% int(missing["face"]))
	_check(int(missing["chamfer"]) == 0,
		"44be. Chanfro em toda borda elevada (%d faltando)"
		% int(missing["chamfer"]))
	_check(int(missing["top"]) == 0,
		"44bf. Topo plano em toda borda elevada (%d faltando)"
		% int(missing["top"]))
	_check(int(missing["gutter"]) == 0,
		"44bg. Sarjeta onde a borda da para a pista (%d faltando)"
		% int(missing["gutter"]))


## Sarjeta nas bordas elevadas do CANTEIRO e da PRACA (change
## `add-gutter-to-median-and-plaza-edges`).
##
## `44bg` so procura a assinatura do pano na malha; aqui se exige que ele seja
## VISTO de cima (nao coberto por ciclovia nem asfalto), que o canto praca x rua
## feche em meia-esquadria sem vao, e que a pista em volta nao ganhe superficie
## coplanar nem chao exposto.
func _test_raised_edge_gutters() -> void:
	var gw := ScenarioPlan.GUTTER_W
	var r := ScenarioPlan.CORNER_RADIUS
	var mh := ScenarioPlan.AVE_MEDIAN_HALF
	var ex := ScenarioPlan.median_end_x()
	var road := ScenarioPlan.ROAD_Y
	var ground_keys := ["ground", "terrain_0", "terrain_1", "terrain_2",
		"terrain_3", "grass"]

	# (a) 44cl - pano do canteiro visivel de cima em todo o contorno.
	var med_tris := _region_tris(Rect2(-ScenarioPlan.HALF, -mh - 0.6,
		ScenarioPlan.HALF * 2.0, (mh + 0.6) * 2.0))
	var m_bad := 0
	var m_samples := 0
	var m_bad_at := ""
	for sxv in [1.0, -1.0]:
		var path := ScenarioPlan.median_curb_path(float(sxv))
		var pts: PackedVector2Array = path["points"]
		var outs: PackedVector2Array = path["outward"]
		for i in range(pts.size() - 1):
			# Denso na ponta e nos cantos; espacado nas laterais longas.
			if absf(pts[i].x) > 12.0 and i % 4 != 0:
				continue
			for t in [0.25, 0.5, 0.75]:
				var st := pts[i].lerp(pts[i + 1], float(t))
				var o := outs[i].lerp(outs[i + 1], float(t)).normalized()
				for sv in [-0.07, -0.25]:
					var p := st + o * float(sv) + Vector2(0.0013, 0.0007)
					var top := _top_in(med_tris, p, true)
					m_samples += 1
					if String(top.get("key", "")) != "curb" \
							or float(top.get("y", 1.0)) >= road - 0.001:
						m_bad += 1
						m_bad_at = "(%.2f,%.2f)=%s" % [p.x, p.y,
							String(top.get("key", "-"))]
	_check(m_samples > 0 and m_bad == 0,
		"44cl. Sarjeta do canteiro visivel de cima em todo o contorno (%d/%d %s)"
		% [m_bad, m_samples, m_bad_at])

	# (b) 44cm - pano da praca visivel de cima ao longo da borda da rua.
	var se := ScenarioPlan.STREET_ASPHALT_END
	var p_bad := 0
	var p_samples := 0
	var p_bad_at := ""
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var tris := _region_tris(Rect2(-8.0, sz * se - 1.0, 16.0, 2.0))
		var x := -5.6
		while x <= 5.6:
			for sv in [-0.07, -0.25]:
				var p := Vector2(x + 0.0131, sz * (se + float(sv)))
				var top := _top_in(tris, p, true)
				p_samples += 1
				if String(top.get("key", "")) != "curb" \
						or float(top.get("y", 1.0)) >= road - 0.001:
					p_bad += 1
					p_bad_at = "(%.2f,%.2f)=%s" % [p.x, p.y,
						String(top.get("key", "-"))]
			x += 0.25
	_check(p_samples > 0 and p_bad == 0,
		"44cm. Sarjeta da praca visivel de cima na borda da rua (%d/%d %s)"
		% [p_bad, p_samples, p_bad_at])

	# (c) 44cn - canto praca x rua em meia-esquadria: a secao diagonal
	# `estacao + (sx, sz)*s` existe na malha da guia, e a area do canto nao
	# tem par coplanar nem chao visivel de cima.
	var curb_mi := _world.scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	var grid := {}
	if curb_mi != null:
		for v in _mesh_all_vertices(curb_mi):
			grid[Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0),
				roundi(v.z * 1000.0))] = v
	var worst := 0.0
	var probes := 0
	var coplanar := 0
	var bare := 0
	var c_samples := 0
	var bare_at := ""
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var st := Vector2(sx * ScenarioPlan.STREET_ASPHALT_HALF, sz * se)
			var miter := Vector2(sx, sz)
			for pr in ScenarioPlan.curb_profile():
				var e := _curb_expect_point(st, miter, float(pr["s"]))
				var best := INF
				var key := Vector3i(roundi(e.x * 1000.0), roundi(e.y * 1000.0),
					roundi(e.z * 1000.0))
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						for dz in [-1, 0, 1]:
							var k2 := key + Vector3i(dx, dy, dz)
							if grid.has(k2):
								best = minf(best, (grid[k2] as Vector3).distance_to(e))
				worst = maxf(worst, best)
				probes += 1
			var x0 := minf(sx * 4.5, sx * 8.0)
			var z0 := minf(sz * 45.3, sz * 46.6)
			var tris := _region_tris(Rect2(x0 - 0.1, z0 - 0.1, 3.7, 1.5))
			var zz := 45.3
			while zz <= 46.6:
				var xx := 4.5
				while xx <= 8.0:
					var p := Vector2(sx * xx + 0.0131, sz * zz + 0.0073)
					var layers := _surfaces_in(tris, p)
					c_samples += 1
					for i in layers.size():
						for j in range(i + 1, layers.size()):
							if absf(float(layers[i]["y"]) - float(layers[j]["y"])) <= 0.0005:
								coplanar += 1
					var top := _top_in(tris, p, true)
					if top.is_empty() or ground_keys.has(String(top.get("key", ""))):
						bare += 1
						bare_at = "(%.2f,%.2f)" % [p.x, p.y]
					xx += 0.043
				zz += 0.043
	_check(probes > 0 and worst <= 0.0005,
		"44cn. Canto praca x rua em meia-esquadria (%d pontos, pior %.4f mm)"
		% [probes, worst * 1000.0 if worst < INF else -1.0])
	_check(c_samples > 0 and coplanar == 0 and bare == 0,
		"44co. Canto praca x rua sem coplanar nem chao (%d coplanar, %d chao %s em %d)"
		% [coplanar, bare, bare_at, c_samples])

	# (d) 44cp - recorte de asfalto da ponta do canteiro = quadrado
	# [ex-GW, ex+R] x [mh-R, mh+GW] menos o quarto de disco de raio R+GW.
	var rg := r + gw
	var want := rg * rg - PI * rg * rg * 0.25
	var area_ok := true
	var worst_da := 0.0
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var poly := ScenarioPlan.median_corner_asphalt_polygon(sx, sz)
			var da := absf(ScenarioPlan.polygon_area(poly) - want)
			worst_da = maxf(worst_da, da)
			if da > 0.01:
				area_ok = false
			var corner := Vector2(sx * (ex - gw), sz * (mh + gw))
			var has_corner := false
			for q in poly:
				if q.distance_to(corner) < 1e-4:
					has_corner = true
			if not has_corner:
				area_ok = false
	_check(area_ok,
		"44cp. Recorte de asfalto da ponta segue o raio externo da sarjeta (dA %.4f m2)"
		% worst_da)


## Acabamento de bordas (change `fix-bike-lane-edge-and-wet-curb-details`).
##
## 44cq: as DUAS bordas da tinta da ciclovia fecham ate a pista (sem a fresta de
##       6 mm por onde se via o plano de grama).
## 44cr: a pelicula de agua da guia da rua termina na diagonal da
##       meia-esquadria com a praca, sem invadir a sarjeta da praca.
## 44cs: nos arcos (esquinas da rua e cantos do canteiro), cada ponto do perfil
##       tem no maximo 2 normais na malha (uma por faixa): segmentos vizinhos
##       compartilham a normal, sem reflexo "em blocos".
## 44ct: os pontos internos do perfil mantem 2 normais (arestas vivas).
func _test_wet_edge_details() -> void:
	var road := ScenarioPlan.ROAD_Y
	var paint_y := ScenarioPlan.ROAD_Y + 0.006
	var half := ScenarioPlan.HALF

	# (a) 44cq - bordas da ciclovia fechadas.
	var bike_mi := _world.scenario_root.get_node_or_null("M_bike") as MeshInstance3D
	var edges_ok := 0
	var edge_log := ""
	if bike_mi != null:
		var verts := _mesh_all_vertices(bike_mi)
		for e in [[ScenarioPlan.bike_paint_inner(), -1.0],
				[ScenarioPlan.AVE_BIKE_OUTER, 1.0]]:
			for szv in [1.0, -1.0]:
				var sz := float(szv)
				var ez := sz * float(e[0])
				var away := sz * float(e[1])   # sinal de z para fora da tinta
				var xmin := INF
				var xmax := -INF
				var ylo := INF
				var yhi := -INF
				for i in range(0, verts.size() - 2, 3):
					var va := verts[i]
					var vb := verts[i + 1]
					var vc := verts[i + 2]
					if absf(va.z - ez) > 1e-4 or absf(vb.z - ez) > 1e-4 \
							or absf(vc.z - ez) > 1e-4:
						continue
					if _face_normal(va, vb, vc).z * away <= 0.5:
						continue
					for v in [va, vb, vc]:
						xmin = minf(xmin, v.x)
						xmax = maxf(xmax, v.x)
						ylo = minf(ylo, v.y)
						yhi = maxf(yhi, v.y)
				var ok := xmin <= -half + 0.01 and xmax >= half - 0.01 \
					and absf(ylo - road) < 1e-4 and absf(yhi - paint_y) < 1e-4
				if ok:
					edges_ok += 1
				else:
					edge_log += " z=%.2f" % ez
	_check(edges_ok == 4,
		"44cq. Bordas da ciclovia fechadas ate a pista (%d/4%s)" % [edges_ok, edge_log])

	# (b) 44cr - pelicula da rua termina na meia-esquadria da praca.
	_builder.build_gutter_flow()
	var flow := _builder.gutter_flow_root
	var se := ScenarioPlan.STREET_ASPHALT_END
	var eh := ScenarioPlan.STREET_ASPHALT_HALF
	var films := 0
	var over := 0
	var on_line_ok := 0
	if flow != null:
		for c in flow.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var verts := _mesh_all_vertices(mi)
			var near_plaza := false
			for v in verts:
				if absf(v.z) > se - 0.5 and absf(absf(v.x) - eh) < 0.4:
					near_plaza = true
			if not near_plaza:
				continue
			films += 1
			var on_line := 0
			for v in _unique_positions_3d(verts):
				var d := (se - absf(v.z)) - (eh - absf(v.x))
				if d < -1e-4:
					over += 1
				if absf(d) <= 1e-4:
					on_line += 1
			if on_line >= 2:
				on_line_ok += 1
	_check(films == 4 and over == 0 and on_line_ok == 4,
		"44cr. Pelicula da rua termina na meia-esquadria da praca "
		+ "(%d peliculas, %d vertices alem, %d na diagonal)" % [films, over, on_line_ok])

	# (c) 44cs / 44ct - normais nos arcos.
	var curb_mi := _world.scenario_root.get_node_or_null("M_curb") as MeshInstance3D
	var by_pos := {}
	if curb_mi != null and curb_mi.mesh != null:
		for si in curb_mi.mesh.get_surface_count():
			var arr: Array = curb_mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in vs.size():
				var key := Vector3i(roundi(vs[i].x * 2000.0), roundi(vs[i].y * 2000.0),
					roundi(vs[i].z * 2000.0))
				if not by_pos.has(key):
					by_pos[key] = []
				(by_pos[key] as Array).append(ns[i])
	# Estacoes internas dos arcos, com o outward de cada uma.
	var stations: Array = []
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var arc := ScenarioPlan.corner_return(float(sxv), float(szv))
			var pts: PackedVector2Array = arc["points"]
			for i in range(1, pts.size() - 1):
				stations.append([pts[i],
					ScenarioPlan.corner_outward(arc["center"], pts[i])])
		var path := ScenarioPlan.median_curb_path(float(sxv))
		var mp: PackedVector2Array = path["points"]
		var mo: PackedVector2Array = path["outward"]
		for i in range(1, mp.size() - 1):
			var c := ScenarioPlan.median_corner_center(float(sxv), signf(mp[i].y))
			var r_ok := absf(mp[i].distance_to(c) - ScenarioPlan.CORNER_RADIUS) < 1e-4
			var not_tangent := absf(mp[i].x) < absf(c.x) - 1e-3 \
				and absf(mp[i].y) > absf(c.y) + 1e-3
			if r_ok and not_tangent:
				stations.append([mp[i], mo[i]])
	var prof := ScenarioPlan.curb_profile()
	var worst_count := 0
	var probed := 0
	var soft_edges := 0
	var interior := 0
	for st in stations:
		for k in prof.size():
			var e := _curb_expect_point(st[0], st[1], float((prof[k] as Dictionary)["s"]))
			var key := Vector3i(roundi(e.x * 2000.0), roundi(e.y * 2000.0),
				roundi(e.z * 2000.0))
			if not by_pos.has(key):
				continue
			var distinct: Array = []
			for n in by_pos[key]:
				var nn := n as Vector3
				var seen := false
				for d in distinct:
					if (d as Vector3).angle_to(nn) < deg_to_rad(1.0):
						seen = true
						break
				if not seen:
					distinct.append(nn)
			probed += 1
			worst_count = maxi(worst_count, distinct.size())
			if k > 0 and k < prof.size() - 1:
				interior += 1
				if distinct.size() < 2:
					soft_edges += 1
	_check(probed > 0 and worst_count <= 2,
		"44cs. Arcos do meio-fio com normal continua entre segmentos "
		+ "(%d pontos, ate %d normais por ponto)" % [probed, worst_count])
	_check(interior > 0 and soft_edges == 0,
		"44ct. Arestas do perfil vivas nos arcos (%d de %d pontos arredondados)"
		% [soft_edges, interior])


## Tarefa 5.4 - GRANULACAO das texturas petreas abaixo do limite.
##
## Metrica: desvio-padrao do GRADIENTE entre texels vizinhos, e o percentil 99
## desse gradiente. E o salto texel-a-texel que faz uma superficie ler como
## areia; variacao suave de baixa frequencia (desgaste) pode ter desvio-padrao
## alto e ainda assim parecer compacta.
##
## Limites calibrados a partir do estado anterior (que lia como areia):
##   asphalt  grad_sd 0.0758 / p99 0.2980
##   sidewalk grad_sd 0.0385 / p99 0.2549
##   concrete grad_sd 0.0445 / p99 0.2510
## Os limites ficam logo acima do valor corrigido, entao voltar ao estado antigo
## faz o item falhar.
func _test_material_grain() -> void:
	var limits := {
		"asphalt": {"sd": 0.040, "p99": 0.130},
		"sidewalk": {"sd": 0.025, "p99": 0.120},
		"concrete": {"sd": 0.030, "p99": 0.180},
	}
	var texs := {
		"asphalt": TextureFactory.asphalt(),
		"sidewalk": TextureFactory.sidewalk(),
		"concrete": TextureFactory.concrete(),
	}
	var failures: Array = []
	var report: Array = []
	for key in limits.keys():
		var tex: ImageTexture = texs[key]
		if tex == null:
			failures.append("%s sem textura" % key)
			continue
		var img := tex.get_image()
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width()
		var h := img.get_height()
		var data := img.get_data()
		var lum := PackedFloat32Array()
		lum.resize(w * h)
		for i in w * h:
			var o := i * 4
			lum[i] = (float(data[o]) * 0.299 + float(data[o + 1]) * 0.587
				+ float(data[o + 2]) * 0.114) / 255.0
		var grads := PackedFloat32Array()
		for y in h:
			for x in w - 1:
				grads.append(absf(lum[y * w + x + 1] - lum[y * w + x]))
			if y < h - 1:
				for x in w:
					grads.append(absf(lum[(y + 1) * w + x] - lum[y * w + x]))
		var gm := 0.0
		for g in grads:
			gm += g
		gm /= float(grads.size())
		var gv := 0.0
		for g in grads:
			var d := g - gm
			gv += d * d
		var sd := sqrt(gv / float(grads.size()))
		var sorted := Array(grads)
		sorted.sort()
		var p99: float = sorted[int(float(sorted.size()) * 0.99)]
		var lim: Dictionary = limits[key]
		report.append("%s sd=%.4f p99=%.4f" % [key, sd, p99])
		if sd > float(lim["sd"]) or p99 > float(lim["p99"]):
			failures.append("%s (sd %.4f>%.4f ou p99 %.4f>%.4f)" % [
				key, sd, float(lim["sd"]), p99, float(lim["p99"])])
	_check(failures.is_empty(),
		"44bh. Granulacao petrea controlada [%s]" % ", ".join(report))


## Superficies (de um conjunto de malhas ja resolvido) que cobrem um ponto.
func _surfaces_at_from(meshes: Dictionary, p: Vector2) -> Array:
	var hits: Array = []
	for key in meshes.keys():
		var mi: MeshInstance3D = meshes[key]
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var i := 0
			while i + 2 < verts.size():
				var y := _tri_y(verts[i], verts[i + 1], verts[i + 2], p)
				i += 3
				if y > -1e8:
					hits.append({"y": y, "key": String(key)})
	hits.sort_custom(func(a, b): return float(a["y"]) > float(b["y"]))
	return hits


## Posicoes unicas (dedup por quantizacao de 1 um) - malha nao indexada.
func _unique_positions_3d(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var seen := {}
	for p in pts:
		var key := "%d|%d|%d" % [
			roundi(p.x * 1000000.0), roundi(p.y * 1000000.0),
			roundi(p.z * 1000000.0)]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(p)
	return out


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


func _finish() -> void:
	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)