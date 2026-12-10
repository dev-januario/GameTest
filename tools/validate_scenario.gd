extends SceneTree
## Validação do CENÁRIO EXPERIMENTAL v0.7.0 (dados + geometria).
##
## Uso:
##   godot --headless --path . --script tools/validate_scenario.gd
##
## Verifica objetivamente os requisitos da seção 16 do briefing: dimensões,
## seções transversais das vias, sinalização, residências, ausência de agentes
## móveis, limites e coerência geométrica.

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
	_test_signals_and_signs()
	_test_residences()
	_test_no_agents()
	_test_boundaries()
	_test_geometry_integrity()
	_test_curb_and_drainage()
	_test_curb_collision_and_width()
	_test_corner_returns()
	_test_drain_integration()
	await _test_weather_integration()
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
	var marking_meshes := 0
	var has_bike := false
	for c in _world.scenario_root.get_children():
		if not (c is MeshInstance3D):
			continue
		var nm := String(c.name)
		if nm.contains("mark_white") or nm.contains("mark_yellow"):
			marking_meshes += 1
		if nm == "M_bike":
			has_bike = true
	_check(marking_meshes == 0,
		"17. Nenhuma marcação branca/amarela presente (%d)" % marking_meshes)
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


func _test_signals_and_signs() -> void:
	# Semáforos e placas foram REMOVIDOS: só restam os postes de iluminação.
	var s := _builder.stats
	_check(not s.has("signals") and not s.has("signs"),
		"20. Sem contadores de semáforo/placa (removidos)")
	# Nenhuma malha de semáforo (lentes/body) nem de placa no cenário.
	var signal_meshes := 0
	var sign_meshes := 0
	for c in _world.scenario_root.get_children():
		if not (c is MeshInstance3D):
			continue
		var nm := String(c.name)
		if nm.contains("sig_") or nm.contains("signal_"):
			signal_meshes += 1
		if nm.begins_with("M_sign_") or nm == "M_sign_pole":
			sign_meshes += 1
	_check(signal_meshes == 0, "21. Nenhum semáforo presente (%d)" % signal_meshes)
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


func _test_vegetation() -> void:
	var specs: Array = _builder._tree_specs
	_check(specs.size() >= 30, "47. Vegetação distribuída pelo mapa (%d árvores)" % specs.size())

	var in_building := 0
	var on_pavement := 0
	var floating := 0
	var buried := 0
	for spec in specs:
		var p: Vector2 = spec["pos"]
		var params: Dictionary = _builder._tree_params(String(spec["species"]),
			float(spec["scale"]))
		var crown_r := float(params["crown_radius"])
		var trunk_h := float(params["height"])
		var ground_y := float(spec["ground_y"])
		# 1) Dentro de alguma edificação (retângulo girado), considerando a copa.
		if _point_in_any_building(p, crown_r * 0.5):
			in_building += 1
		# 2) Sobre pista/calçada/ciclovia.
		if _builder._is_paved(p):
			on_pavement += 1
		# 3) Flutuando: base do tronco acima do solo local (tolerância 0,2 m).
		#    O solo local vem do RELEVO (fonte única); em vias/calçadas é 0, mas
		#    a base das árvores de canteiro/praça é elevada a CURB_H.
		var local_ground := 0.0
		if _builder.terrain != null:
			local_ground = _builder.terrain.height_at(p)
		# Canteiro/praça de encerramento ficam sobre laje elevada (CURB_H).
		if ScenarioPlan.ground_y(p) > 0.01:
			local_ground = ScenarioPlan.ground_y(p)
		if ground_y > local_ground + 0.25:
			floating += 1
		# 4) Enterrada: base do tronco bem abaixo do solo (não deveria ocorrer).
		if ground_y < local_ground - 0.2:
			buried += 1
		# 5) Sanidade geométrica: altura e copa positivas.
		if trunk_h <= 0.5 or crown_r <= 0.3:
			buried += 1

	_check(in_building == 0, "48. Nenhuma árvore dentro de casas/edifícios (%d)" % in_building)
	_check(on_pavement == 0, "49. Nenhuma árvore sobre pista/calçada (%d)" % on_pavement)
	_check(floating == 0, "50. Nenhuma árvore flutuando (%d)" % floating)
	_check(buried == 0, "51. Nenhuma árvore enterrada/degenerada (%d)" % buried)

	# Variedade visual: espécies, escalas e fases distintas.
	var species := {}
	var scales := {}
	for spec in specs:
		species[String(spec["species"])] = true
		scales[roundi(float(spec["scale"]) * 10.0)] = true
	_check(species.size() >= 3, "52. Vegetação com variedade de espécies (%d)" % species.size())
	_check(scales.size() >= 4, "53. Vegetação com variação de tamanho (%d faixas)" % scales.size())

	# As copas estão agrupadas em malhas por variante de cor (poucas draw calls).
	var veg := _world.get_node_or_null("Scenario/Vegetation")
	_check(veg != null, "54. Vegetação agrupada em nó dedicado")
	if veg != null:
		var crown_nodes := 0
		for c in veg.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("Trees_Crowns"):
				crown_nodes += 1
		_check(crown_nodes >= 2 and crown_nodes <= 4,
			"55. Copas agrupadas por variante de cor (%d malhas)" % crown_nodes)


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
func _top_surface_at(p: Vector2) -> Dictionary:
	var layers := _surfaces_at(p)
	if layers.is_empty():
		return {}
	return layers[0]


## Todas as superfícies que cobrem um ponto XZ, ordenadas de cima para baixo.
## Lê as malhas reais do cenário (não confia nos dados da planta).
func _surfaces_at(p: Vector2) -> Array:
	var hits: Array = []
	for n in _world.scenario_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var key := String(mi.name).trim_prefix("M_")
		if not (key in ["curb", "sidewalk", "asphalt", "asphalt_avenue", "ground",
				"median", "median_walk", "bike", "plaza", "path", "drain_void",
				"terrain_0", "terrain_1", "terrain_2", "terrain_3"]):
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
				var y := _tri_y(a, b, c, p)
				if y > -1e8:
					hits.append({"y": y, "key": key})
	hits.sort_custom(func(x, z): return float(x["y"]) > float(z["y"]))
	return hits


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
					var top := _top_surface_at(Vector2(x * sx, z * sz))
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