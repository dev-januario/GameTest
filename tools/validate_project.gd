extends SceneTree
## Validação automatizada da fundação do projeto.
##
## Uso:
##   godot --headless --path . --script tools/validate_project.gd
##
## Verifica que a cena principal, o renderer, o jogador, o mundo urbano, a
## água e a HUD estão íntegros e que o personagem anda e colide de verdade.

const MAIN_SCENE := "res://scenes/main/Main.tscn"

var _failures: int = 0


func _initialize() -> void:
	print("== Validação do projeto ==")

	_check(ResourceLoader.exists(MAIN_SCENE), "Main.tscn existe")
	_check(ProjectSettings.get_setting("application/run/main_scene", "") == MAIN_SCENE,
		"Main.tscn é a cena principal")
	_check(ProjectSettings.get_setting("rendering/renderer/rendering_method", "") == "gl_compatibility",
		"renderer = gl_compatibility")
	_check(ResourceLoader.exists("res://scenes/player/Player.tscn"), "Player.tscn existe")

	var main: Node = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var player := main.get_node_or_null("Player") as CharacterBody3D
	_check(player != null, "Main contém Player")
	_check(player is CharacterBody3D, "Player é CharacterBody3D")

	var body_shape := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_check(body_shape != null and body_shape.shape != null, "Player tem colisão")

	var cam := player.get_node_or_null("SpringArm/Camera3D") as Camera3D
	_check(cam != null and cam.current, "Câmera do jogador está ativa")

	var world := main.get_node_or_null("World")
	_check(world != null, "Main contém World")
	_check(world.get_node_or_null("WorldEnvironment") != null, "World tem ambiente")
	_check(world.get_node_or_null("Sun") != null, "World tem luz direcional")

	# --- Mundo urbano -----------------------------------------------------
	var city := world.get_node_or_null("CityWorld") as CityWorld
	_check(city != null, "World contém CityWorld")
	if city == null:
		_finish()
		return
	# A geração agora é incremental (para a tela de carregamento mostrar
	# progresso real), então esperamos o sinal em vez de assumir instantânea.
	if city.data == null:
		var guard := 0
		while city.data == null and guard < 600:
			await process_frame
			guard += 1
	_check(city.data != null, "Cidade foi gerada")
	var node_count := city.road_graph.nodes.size() if city.road_graph != null else 0
	_check(city.road_graph != null and node_count > 0,
		"Cidade tem grafo viário (%d nós)" % node_count)
	var poi_count := city.poi_registry.count() if city.poi_registry != null else 0
	_check(city.poi_registry != null and poi_count > 0,
		"Cidade tem pontos de interesse (%d)" % poi_count)

	var cfg := city.config
	_check(is_equal_approx(city.data.extent_x, cfg.extent_x)
			and is_equal_approx(city.data.extent_z, cfg.extent_z),
		"Mapa %.0f x %.0f m" % [city.data.extent_x, city.data.extent_z])
	_check(not city.data.coast.is_empty(), "Cidade tem litoral")
	if not city.data.coast.is_empty():
		var beach_area := float(city.data.coast.get("beach_area_m2", 0.0))
		var sea_area := float(city.data.coast.get("sea_area_m2", 0.0))
		_check(is_equal_approx(sea_area / maxf(1.0, beach_area), 9.0),
			"Praia:mar = 1:9 (%.0f / %.0f m²)" % [beach_area, sea_area])
		_check(city.data.coast.has("wall_rect"), "Existe limite no fim do mar")
	_check(not city.data.river.is_empty() and bool(city.data.river.get("enabled", false)),
		"Cidade tem rio")

	var ground := city.get_node_or_null("Ground") as StaticBody3D
	_check(ground != null, "Mundo tem chão de terra firme")
	var ground_shape := ground.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_check(ground_shape != null and ground_shape.shape != null, "Chão tem colisão")

	# --- Streaming --------------------------------------------------------
	var rm := city.region_manager
	_check(rm != null, "Cidade tem RegionManager")
	var spawn := city.spawn_point()
	player.global_position = spawn + Vector3(0, 1.0, 0)
	for i in 120:
		await physics_frame
	_check(rm.active_count() > 0, "Streaming carregou chunks (%d)" % rm.active_count())
	_check(rm.active_count() < rm.total_chunks(),
		"Streaming NÃO carrega a cidade inteira (%d de %d)"
		% [rm.active_count(), rm.total_chunks()])
	var stats := rm.stats()
	_check(int(stats.get("buildings", 0)) > 0,
		"Chunks ativos têm prédios (%d)" % int(stats.get("buildings", 0)))

	# --- HUD e minimapa ---------------------------------------------------
	var hud := main.get_node_or_null("HUD")
	_check(hud != null, "Main contém HUD")
	var title := hud.get_node_or_null("Root/TopLeft/VBox/Title") as Label
	_check(title != null and title.text != "", "HUD exibe o nome do projeto")
	var minimap := hud.get_node_or_null("Root/Minimap") as Control
	_check(minimap != null, "HUD contém minimapa")
	if minimap != null:
		_check(minimap.anchor_top >= 0.99, "Minimapa ancorado na parte inferior")
		_check(minimap.offset_left < 100.0, "Minimapa à esquerda")
		_check(minimap.get_node_or_null("MinimapViewport") != null,
			"Minimapa tem SubViewport próprio")

	# --- Física real ------------------------------------------------------
	player.global_position = spawn + Vector3(0, 1.0, 0)
	for i in 90:
		await physics_frame
	var resting_y := player.global_position.y
	# O relevo tem colinas: o jogador repousa na altitude do terreno local, não
	# em y=0. O que importa é que ele parou de cair (apoiado no chão).
	var spawn_ground := city.data.height_at(Vector2(spawn.x, spawn.z))
	_check(resting_y > -2.0 and absf(resting_y - spawn_ground) < 3.0,
		"Jogador repousa no chão (y=%.3f, terreno=%.1f)" % [resting_y, spawn_ground])
	_check(player.is_on_floor(), "Jogador detecta o chão (is_on_floor)")

	var before := player.global_position
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
	Input.action_release("move_forward")
	for i in 10:
		await physics_frame
	var moved := player.global_position.distance_to(before)
	_check(moved > 0.5, "Jogador se desloca com W (%.2f m)" % moved)

	var building_center := _find_building_center(rm)
	if building_center != Vector2.ZERO:
		player.global_position = Vector3(building_center.x, 1.0, building_center.y + 14.0)
		for i in 20:
			await physics_frame
		Input.action_press("move_forward")
		for i in 90:
			await physics_frame
		Input.action_release("move_forward")
		for i in 5:
			await physics_frame
		var gap := player.global_position.z - building_center.y
		_check(gap > 2.0, "Prédio bloqueia o jogador (distância final %.2f m)" % gap)
	else:
		_check(false, "Encontrou prédio carregado para teste de colisão")

	_finish()


## Centro de um prédio dentro de um chunk ativo (para o teste de colisão).
func _find_building_center(rm: RegionManager) -> Vector2:
	if rm == null or rm.data == null:
		return Vector2.ZERO
	var loaded := {}
	for idx in rm.active_indices():
		loaded[idx] = true
	for b in rm.data.buildings:
		var c: Vector2 = (b["rect"] as Rect2).get_center()
		if loaded.has(rm.data.chunk_index_at(c)):
			return c
	return Vector2.ZERO


func _finish() -> void:
	print("")
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)