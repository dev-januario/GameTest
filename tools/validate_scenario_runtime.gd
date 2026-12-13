extends SceneTree
## Validação de RUNTIME do cenário experimental v0.7.0.
##
## Uso:
##   godot --headless --path . --script tools/validate_scenario_runtime.gd
##
## Testa o que só existe em execução: física do jogador sobre as superfícies,
## colisão das casas, contenção do paredão, subida de meio-fio, ausência de
## quedas e integração com HUD/minimapa/GPS.

const MAIN_SCENE := "res://scenes/main/Main.tscn"

var _failures: int = 0
var _checks: int = 0
var _world: ScenarioWorld
var _player: CharacterBody3D
var _main: Node


func _initialize() -> void:
	print("== Validação de runtime do cenário experimental (v0.7.0) ==")
	_main = load(MAIN_SCENE).instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 900:
		await process_frame
		guard += 1
		var w := _main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if w == null:
			w = _main.get_node_or_null("World/ScenarioWorld") as ScenarioWorld
		if w != null and w.data != null and w.day_night != null:
			_world = w
			break
	_player = _main.get_node_or_null("Player") as CharacterBody3D
	_check(_world != null, "Cenário gerado")
	_check(_player != null, "Jogador instanciado")
	if _world == null or _player == null:
		_finish()
		return

	await _test_spawn_rest()
	await _test_sidewalk_walk()
	await _test_curb_step_up()
	await _test_house_collision()
	await _test_boundary_containment()
	await _test_crosswalk_crossing()
	await _test_median_walkable()
	await _test_tree_trunk_collision()
	await _test_median_end_collision()
	await _test_no_fall_through()
	await _test_hud_integration()
	await _test_night_lighting()
	_finish()


# ---------------------------------------------------------- Spawn/repouso --

func _test_spawn_rest() -> void:
	_player.global_position = _world.data.spawn_point + Vector3(0, 1.5, 0)
	for i in 90:
		await physics_frame
	var y := _player.global_position.y
	_check(_player.is_on_floor(), "1. Jogador detecta o chão ao nascer")
	_check(y > 0.0 and y < 1.0, "2. Jogador repousa sobre a calçada (y=%.2f)" % y)


func _test_sidewalk_walk() -> void:
	# Anda pela calçada leste da rua (x≈7) no sentido -Z.
	_player.global_position = Vector3(7.0, 0.9, 40.0)
	for i in 30:
		await physics_frame
	var before := _player.global_position
	Input.action_press("move_forward")
	for i in 60:
		await physics_frame
	Input.action_release("move_forward")
	for i in 10:
		await physics_frame
	var moved := _player.global_position.distance_to(before)
	_check(moved > 1.0, "3. Jogador caminha pela calçada (%.1f m)" % moved)
	_check(absf(_player.global_position.y - 0.15) < 0.6,
		"4. Permanece sobre a calçada (y=%.2f)" % _player.global_position.y)


func _test_curb_step_up() -> void:
	# Da pista (y≈0) em direção à calçada (y≈0.15): o degrau deve ser vencido.
	_player.global_position = Vector3(4.0, 0.9, 30.0)
	for i in 30:
		await physics_frame
	var start_y := _player.global_position.y
	# Move em +X (para a calçada leste).
	Input.action_press("move_right")
	for i in 50:
		await physics_frame
	Input.action_release("move_right")
	for i in 10:
		await physics_frame
	var end_x := _player.global_position.x
	var end_y := _player.global_position.y
	_check(end_x > 6.0, "5. Jogador alcança a calçada (x=%.1f)" % end_x)
	_check(end_y > start_y + 0.05, "6. Sobe o meio-fio (y %.2f→%.2f)" % [start_y, end_y])


func _test_house_collision() -> void:
	# Uma casa do quadrante NE fica à frente de x≈8. Coloca o jogador na rua e
	# empurra contra a fachada; ele deve parar antes de atravessar.
	_player.global_position = Vector3(4.0, 0.9, 24.0)
	for i in 20:
		await physics_frame
	Input.action_press("move_right")
	for i in 90:
		await physics_frame
	Input.action_release("move_right")
	for i in 10:
		await physics_frame
	var x := _player.global_position.x
	# A casa começa por volta de x=12 (recuo 4 m + frente). Não deve passar dela.
	_check(x < 22.0, "7. Casa bloqueia o jogador (x=%.1f < 22)" % x)


func _test_boundary_containment() -> void:
	# Tenta sair pelo lado leste (avenida); o paredão em x=50 deve conter.
	_player.global_position = Vector3(44.0, 0.9, 0.0)
	for i in 20:
		await physics_frame
	Input.action_press("move_right")
	for i in 150:
		await physics_frame
	Input.action_release("move_right")
	for i in 10:
		await physics_frame
	var x := _player.global_position.x
	_check(x < 50.0 and x > 0.0, "8. Paredão contém o jogador no perímetro (x=%.1f)" % x)
	_check(_player.global_position.y > -2.0, "9. Jogador não cai para fora do cenário")


func _test_crosswalk_crossing() -> void:
	# Atravessa a avenida pela faixa de pedestres (x≈7) de um lado ao outro.
	_player.global_position = Vector3(7.0, 0.9, 18.0)
	for i in 30:
		await physics_frame
	var before_z := _player.global_position.z
	Input.action_press("move_forward")   # -Z
	for i in 480:
		await physics_frame
	Input.action_release("move_forward")
	for i in 10:
		await physics_frame
	var dz := before_z - _player.global_position.z
	# Deve cruzar pelo menos o canteiro central (z≈0), ~18 m de travessia.
	_check(dz > 14.0 and _player.global_position.z < 2.0,
		"10. Atravessa a avenida pela faixa de pedestres (%.1f m)" % dz)


func _test_median_walkable() -> void:
	# O canteiro central é elevado (0,15 m) e caminhável.
	_player.global_position = Vector3(20.0, 1.5, 0.0)
	for i in 60:
		await physics_frame
	_check(_player.is_on_floor(), "11. Canteiro central é caminhável")
	_check(absf(_player.global_position.y - 0.15) < 0.6,
		"12. Jogador sobe no canteiro (y=%.2f)" % _player.global_position.y)


## Tronco de árvore bloqueia o jogador (improve-urban-trees, spec "Tree trunks
## block the player"): o jogador anda pela calçada central do canteiro, de
## frente para o tronco de uma árvore na faixa de grama, e para no tronco.
func _test_tree_trunk_collision() -> void:
	var tree: Dictionary = {}
	for t in _world.builder._tree_specs:
		if String(t["context"]) == "median" and (t["pos"] as Vector2).y < 0.0:
			tree = t
			break
	_check(not tree.is_empty(), "12a. Há árvore no canteiro para o teste de colisão")
	if tree.is_empty():
		return
	var tp: Vector2 = tree["pos"]
	_player.global_position = Vector3(tp.x, 0.9, tp.y + 3.2)
	for i in 30:
		await physics_frame
	Input.action_press("move_forward")   # -Z, na direção do tronco
	for i in 120:
		await physics_frame
	Input.action_release("move_forward")
	for i in 10:
		await physics_frame
	var pz := _player.global_position.z
	var px := _player.global_position.x
	_check(pz > tp.y + 0.2 and absf(px - tp.x) < 0.6,
		"12b. Tronco bloqueia o jogador (z=%.2f > tronco %.2f, desvio x=%.2f)"
			% [pz, tp.y, absf(px - tp.x)])


## Colisão da PONTA do canteiro (mudança fix-avenue-median-and-corner-pavement):
## raios para baixo na ponta, nos cantos arredondados e na passarela retornam o
## topo da guia (CURB_H); nos recortes de asfalto dos cantos e na tira da frente
## retornam o nível da pista (sem parede invisível, sem buraco).
func _test_median_end_collision() -> void:
	for i in 4:
		await physics_frame
	var space := _player.get_world_3d().direct_space_state
	var ex := ScenarioPlan.median_end_x()
	var r := ScenarioPlan.CORNER_RADIUS
	var top_pts: Array[Vector2] = []
	var road_pts: Array[Vector2] = []
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		# Ponta reta e passarela.
		for zv in [-1.5, 0.0, 1.5]:
			top_pts.append(Vector2(sx * (ex + 0.15), float(zv)))
		top_pts.append(Vector2(sx * (ex + 1.0), 0.0))
		# Tira na frente da ponta (nível da pista).
		for zv in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			road_pts.append(Vector2(sx * (ex - 0.15), float(zv)))
		for szv in [1.0, -1.0]:
			var sz := float(szv)
			var c := ScenarioPlan.median_corner_center(sx, sz)
			# Direções do canto (de (0,sz) até (-sx,0)), dentro e fora do arco.
			for k in range(5):
				var a := sz * PI * 0.5 + (PI * 0.5) * sx * sz * (0.1 + 0.2 * float(k))
				var d := Vector2(cos(a), sin(a))
				top_pts.append(c + d * (r - 0.10))
				top_pts.append(c + d * (r * 0.5))
			# Recorte de asfalto: perto do canto do quadrado, fora do arco.
			var corner_dir := Vector2(-sx, sz).normalized()
			road_pts.append(c + corner_dir * (r + 0.30))
	var top_ok := 0
	var road_ok := 0
	var worst_top := ""
	var worst_road := ""
	for p in top_pts:
		var y := _probe_y(space, p)
		if absf(y - ScenarioPlan.CURB_H) < 0.02:
			top_ok += 1
		else:
			worst_top = "(%.2f,%.2f)->%.3f" % [p.x, p.y, y]
	for p in road_pts:
		var y := _probe_y(space, p)
		if y > -0.05 and y < 0.05:
			road_ok += 1
		else:
			worst_road = "(%.2f,%.2f)->%.3f" % [p.x, p.y, y]
	_check(top_ok == top_pts.size(),
		"21c. Ponta do canteiro caminhavel em CURB_H (%d/%d %s)"
		% [top_ok, top_pts.size(), worst_top])
	_check(road_ok == road_pts.size(),
		"21d. Frente e recortes do canteiro no nivel da pista (%d/%d %s)"
		% [road_ok, road_pts.size(), worst_road])


## Altura da primeira colisão abaixo de (p, 2 m), ignorando o jogador.
func _probe_y(space: PhysicsDirectSpaceState3D, p: Vector2) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 2.0, p.y),
		Vector3(p.x, -3.0, p.y))
	q.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return -99.0
	return (hit["position"] as Vector3).y


func _test_no_fall_through() -> void:
	# Percorre pontos-chave e confirma que nunca cai abaixo do chão.
	var points := [
		Vector3(0, 1.0, 0), Vector3(20, 1.0, 8), Vector3(-20, 1.0, -8),
		Vector3(7, 1.0, 40), Vector3(-7, 1.0, -40), Vector3(35, 1.0, 35),
	]
	var min_y := 999.0
	for p in points:
		_player.global_position = p
		for i in 40:
			await physics_frame
		min_y = minf(min_y, _player.global_position.y)
	_check(min_y > -1.0, "13. Nenhum ponto tem jogador caindo pelo chão (mín y=%.2f)" % min_y)


func _test_hud_integration() -> void:
	var hud := _main.get_node_or_null("HUD")
	_check(hud != null, "14. HUD presente")
	var minimap := hud.get_node_or_null("Root/Minimap") if hud != null else null
	_check(minimap != null, "15. Minimapa presente")
	var full_map := hud.get_node_or_null("FullMap") if hud != null else null
	_check(full_map != null, "16. Mapa completo presente")
	# GPS: o grafo viário do cenário tem nós e arestas.
	_check(_world.road_graph != null and _world.road_graph.nodes.size() >= 5,
		"17. Grafo viário com %d nós" % (_world.road_graph.nodes.size() if _world.road_graph else 0))
	_check(_world.road_graph != null and _world.road_graph.is_physically_connected(),
		"18. Grafo viário conectado")
	# POIs presentes (as duas praças).
	_check(_world.poi_registry != null and _world.poi_registry.count() >= 2,
		"19. POIs no mapa (%d)" % (_world.poi_registry.count() if _world.poi_registry else 0))
	# Relógio do ciclo dia/noite funcionando.
	_check(_world.day_night != null and _world.time_of_day_label() != "",
		"20. Relógio dia/noite ativo (%s)" % _world.time_of_day_label())
	# Iluminação dos postes: uma luz persistente por poste, acionada só pela hora.
	var lights := _world.get_node_or_null("ScenarioLights") as ScenarioLights
	# Exatamente UMA luminária por poste do plano. Não existe mais a luz de
	# preenchimento do cruzamento (era uma fonte sem poste = "luz inventada").
	var expected_lights := ScenarioPlan.lamp_specs().size()
	_check(lights != null and lights.head_count() == expected_lights,
		"21. Uma luminária por poste, sem luzes extras (%d/%d)" % [
			lights.head_count() if lights else 0, expected_lights])
	# Canteiro central: deve haver postes no canteiro (|z| pequeno, |x| fora do
	# cruzamento), garantindo iluminação da avenida central.
	var median_lamps := 0
	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		if absf(p.y) <= ScenarioPlan.AVE_MEDIAN_HALF and absf(p.x) >= ScenarioPlan.STREET_HALF:
			median_lamps += 1
	_check(median_lamps >= 4, "21b. Postes no canteiro central (%d)" % median_lamps)
	if lights != null:
		_world.day_night.auto_advance = false
		_world.day_night.set_hour(21.0)
		for i in 40:
			await process_frame
		var total := lights.head_count()
		# RELÉ FOTOELÉTRICO: acendimento GLOBAL — todas as poças (visual) e o
		# estado do relé ligados, independentemente da posição do jogador.
		_check(lights.is_streetlight_time and lights.visual_lit_count() == total,
			"22. TODOS os postes acesos à noite, juntos (%d/%d)" % [
				lights.visual_lit_count(), total])
		# NÚCLEO DA CORREÇÃO: o estado não pode depender da posição do jogador.
		var spawn_pos := _player.global_position
		var stable := true
		for far in [Vector3(-48, 1, -48), Vector3(48, 1, 48), Vector3(0, 1, 0),
				Vector3(-48, 1, 48), spawn_pos]:
			_player.global_position = far
			for i in 20:
				await process_frame
			if not lights.is_streetlight_time \
					or lights.visual_lit_count() != total:
				stable = false
		_check(stable, "22b. Postes permanecem acesos ao mover o jogador (%d/%d)" % [
			lights.visual_lit_count(), total])
		# A câmera girando também não pode apagar nada.
		var cam := _world.get_viewport().get_camera_3d()
		var stable_cam := true
		if cam != null:
			for ang in [0.0, 1.2, 2.4, 3.6]:
				cam.rotation.y = ang
				for i in 6:
					await process_frame
				if lights.visual_lit_count() != total:
					stable_cam = false
		_check(stable_cam, "22c. Postes permanecem acesos ao girar a câmera")
		_world.day_night.set_hour(12.0)
		# O apagamento também é um FADE global (3 s): espera assentar em 0.
		var guard_d := 0
		while lights.intensity() > 0.001 and guard_d < 900:
			await process_frame
			guard_d += 1
		_check(not lights.is_streetlight_time \
				and lights.visual_lit_count() == 0,
			"23. TODOS os postes apagados de dia (%d)" % lights.visual_lit_count())
		# Atalho de hora (tecla N): avança o relógio e a iluminação acompanha.
		var hud_node := _main.get_node_or_null("HUD")
		if hud_node != null and hud_node.has_method("_cycle_time_of_day"):
			_world.day_night.set_hour(12.0)
			for i in 10:
				await process_frame
			hud_node.call("_cycle_time_of_day")   # -> Noite (21h)
			for i in 30:
				await process_frame
			_check(lights.visual_lit_count() == total and absf(_world.day_night.current_hour() - 21.0) < 0.01,
				"23b. Tecla N leva à noite e acende TODOS os postes (%.1fh)" % _world.day_night.current_hour())
		_world.day_night.auto_advance = true


# ------------------------------------------- Iluminação noturna (visual) --

## Valida o que o jogador PERCEBE à noite: ambiente jogável, sinalização
## branca legível, céu escuro e iluminação real no cruzamento. Renderiza um
## frame noturno e mede a luminância de regiões-chave.
func _test_night_lighting() -> void:
	_world.day_night.auto_advance = false
	_world.day_night.set_hour(22.5)
	# Em modo headless não há framebuffer: validamos só o estado lógico
	# (energia ambiente, céu) e pulamos as medições de imagem.
	if DisplayServer.get_name() == "headless":
		var env_h := _world.get_node_or_null("../WorldEnvironment") as WorldEnvironment
		if env_h != null and env_h.environment != null:
			# Piso de legibilidade (a noite agora é escura de verdade).
			_check(env_h.environment.ambient_light_energy >= 0.15 \
					and env_h.environment.ambient_light_energy <= 0.45,
				"26. Ambiente noturno com piso de legibilidade (%.2f)" % \
					env_h.environment.ambient_light_energy)
		_world.day_night.auto_advance = true
		return
	# Vista de cima do cruzamento (mede faixas e centro).
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 34.0
	cam.near = 0.1
	cam.far = 100.0
	_world.add_child(cam)
	cam.global_position = Vector3(0, 40, 0)
	cam.rotation = Vector3(-PI * 0.5, 0, 0)
	cam.make_current()
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _world.get_viewport().get_texture().get_image()
	var sc := 720.0 / 34.0
	var to_px := func(wx: float, wz: float) -> Vector2i:
		return Vector2i(int(640 + wx * sc), int(360 + wz * sc))
	var lum := func(wx: float, wz: float) -> float:
		var p: Vector2i = to_px.call(wx, wz)
		if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
			return -1.0
		var c := img.get_pixel(p.x, p.y)
		return (c.r + c.g + c.b) / 3.0 * 255.0
	# Faixa de pedestres: deve ser clara (branca), bem acima do asfalto.
	var cw: float = lum.call(0.0, 15.0)
	var asphalt: float = lum.call(6.0, 8.0)
	_check(cw > 90.0, "24. Faixa de pedestres clara à noite (lum %.0f)" % cw)
	_check(cw > asphalt * 2.0, "24b. Faixa contrasta com o asfalto (%.0f vs %.0f)" % [cw, asphalt])
	# Centro do cruzamento: iluminado (não preto).
	var center: float = lum.call(0.0, 0.0)
	_check(center > 30.0, "25. Centro do cruzamento iluminado (lum %.0f)" % center)
	# Ambiente noturno jogável: a energia ambiente é um piso alto.
	var we := _world.get_node_or_null("../WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		_check(we.environment.ambient_light_energy >= 0.15 \
				and we.environment.ambient_light_energy <= 0.45,
			"26. Ambiente noturno com piso de legibilidade (%.2f)" % \
				we.environment.ambient_light_energy)
		var sky := we.environment.sky
		if sky != null and sky.sky_material is ProceduralSkyMaterial:
			var top := (sky.sky_material as ProceduralSkyMaterial).sky_top_color
			_check((top.r + top.g + top.b) / 3.0 < 0.25,
				"27. Céu permanece escuro à noite")
	cam.queue_free()
	_world.day_night.auto_advance = true


# ------------------------------------------------------------- Helpers ----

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