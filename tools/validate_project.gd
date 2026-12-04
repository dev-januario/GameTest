extends SceneTree
## Validação automatizada da fundação do projeto (v0.7.0).
##
## Uso:
##   godot --headless --path . --script tools/validate_project.gd
##
## Verifica que a cena principal, o renderer, o jogador, o mundo do cenário, a
## HUD e a física básica estão íntegros — sem depender de nenhum gerador antigo
## de 25 km².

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

	# --- Mundo do cenário --------------------------------------------------
	var city := world.get_node_or_null("CityWorld") as ScenarioWorld
	_check(city != null, "World contém ScenarioWorld")
	if city == null:
		_finish()
		return
	# A geração é incremental (progresso real na tela de carregamento).
	var guard := 0
	while (city.data == null or city.day_night == null) and guard < 900:
		await process_frame
		guard += 1
	_check(city.data != null, "Cenário foi gerado")
	if city.data == null:
		_finish()
		return

	_check(city.road_graph != null and city.road_graph.nodes.size() > 0,
		"Cenário tem grafo viário (%d nós)" % (city.road_graph.nodes.size() if city.road_graph else 0))
	_check(city.poi_registry != null and city.poi_registry.count() > 0,
		"Cenário tem pontos de interesse (%d)" % (city.poi_registry.count() if city.poi_registry else 0))

	var cfg := city.config
	_check(cfg != null and is_equal_approx(city.data.extent_x, 100.0)
			and is_equal_approx(city.data.extent_z, 100.0),
		"Mapa de 100 × 100 m")

	# A geometria do cenário existe e é um nó filho do mundo.
	var scenario := city.get_node_or_null("Scenario")
	_check(scenario != null and scenario.get_child_count() > 10,
		"Geometria do cenário construída (%d nós)" % (scenario.get_child_count() if scenario else 0))

	# Corpo de colisão real.
	var ground_col := city.get_node_or_null("Scenario/ScenarioCollision") as StaticBody3D
	_check(ground_col != null, "Cenário tem corpo de colisão")
	_check(ground_col != null and ground_col.get_child_count() > 0, "Colisão tem formas")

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
	var spawn := city.spawn_point()
	player.global_position = spawn + Vector3(0, 1.0, 0)
	for i in 90:
		await physics_frame
	var resting_y := player.global_position.y
	_check(resting_y > -2.0 and resting_y < 1.0,
		"Jogador repousa no chão (y=%.3f)" % resting_y)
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

	# Colisão com casa: empurra o jogador contra uma fachada e confirma bloqueio.
	var house_center := _find_house_center()
	if house_center != Vector2.ZERO:
		player.global_position = Vector3(house_center.x - 10.0, 1.0, house_center.y)
		for i in 20:
			await physics_frame
		Input.action_press("move_right")
		for i in 90:
			await physics_frame
		Input.action_release("move_right")
		for i in 5:
			await physics_frame
		_check(player.global_position.x < house_center.x,
			"Casa bloqueia o jogador (x=%.1f < %.1f)" % [player.global_position.x, house_center.x])
	else:
		_check(false, "Encontrou casa para teste de colisão")

	_finish()


## Centro de uma casa do quadrante NE (para o teste de colisão).
func _find_house_center() -> Vector2:
	var lots := ScenarioPlan.lot_layout()
	for lot in lots:
		if int(lot["quadrant"]) == 0 and String(lot["kind"]) == "house":
			var frame := ScenarioPlan.house_frame(lot)
			var c: Vector3 = frame["center"]
			return Vector2(c.x, c.z)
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