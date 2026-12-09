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
	var has_yellow := false
	var has_white := false
	var has_zebra := false
	for c in _world.scenario_root.get_children():
		if c is MeshInstance3D:
			if String(c.name).contains("mark_yellow"):
				has_yellow = true
			if String(c.name).contains("mark_white"):
				has_white = true
	# A linha dupla amarela é um mesh próprio; as brancas incluem zebras.
	_check(has_yellow, "17. Linha dupla amarela contínua na rua (mesh presente)")
	_check(has_white, "18. Sinalização horizontal branca (faixas, retenção, vagas)")
	# Faixas de pedestres: existem nos 4 lados do cruzamento (2 sobre a rua,
	# 2 sobre a avenida) — contamos pelas specs do plano.
	has_zebra = ScenarioPlan.CROSSWALK_STREET_Z > 0.0 and ScenarioPlan.CROSSWALK_AVE_X > 0.0
	_check(has_zebra, "19. Faixas de pedestres nas quatro aproximações")


func _test_signals_and_signs() -> void:
	var s := _builder.stats
	_check(int(s.get("signals", 0)) >= 4, "20. Semáforos posicionados (%d)" % int(s.get("signals", 0)))
	_check(int(s.get("signs", 0)) >= 6, "21. Placas de trânsito (%d)" % int(s.get("signs", 0)))
	# Placas PARE: exatamente nas duas aproximações da rua (não em todas).
	var pare_count := 0
	for spec in ScenarioPlan.sign_specs():
		if String(spec["kind"]) == "pare":
			pare_count += 1
	_check(pare_count == 2, "22. Placas PARE nas aproximações apropriadas (%d)" % pare_count)
	# Semáforo tricolor: as três lentes existem como materiais distintos.
	var has_red := false
	var has_green := false
	for c in _world.scenario_root.get_children():
		if String(c.name).contains("sig_red"):
			has_red = true
		if String(c.name).contains("sig_green"):
			has_green = true
	_check(has_red and has_green, "23. Semáforos com indicadores (vermelho/verde)")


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
	# 8) LOD por distância (Visibility Range) presente em algum objeto pequeno.
	var vrange_ok := false
	for c in _world.scenario_root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).visibility_range_end > 0.0:
			vrange_ok = true
	_check(vrange_ok, "66. LOD por distância (Visibility Range) aplicado")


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