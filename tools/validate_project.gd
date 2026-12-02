extends SceneTree
## Validação automatizada da fundação do projeto.
##
## Uso:
##   godot --headless --path . --script tools/validate_project.gd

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

	var ground := world.get_node_or_null("Ground") as StaticBody3D
	_check(ground != null, "World tem chão")
	var ground_shape := ground.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_check(ground_shape != null and ground_shape.shape != null, "Chão tem colisão")

	var hud := main.get_node_or_null("HUD")
	_check(hud != null, "Main contém HUD")
	var title := hud.get_node_or_null("Root/TopLeft/VBox/Title") as Label
	_check(title != null and title.text != "", "HUD exibe o nome do projeto")

	# O jogador deve cair e parar sobre o chão (teste de física real).
	var start_y: float = player.global_position.y
	for i in 90:
		await physics_frame
	var resting_y: float = player.global_position.y
	_check(resting_y > -1.0 and absf(resting_y) < 1.0, "Jogador repousa no chão (y=%.3f, início %.3f)" % [resting_y, start_y])
	_check(player.is_on_floor(), "Jogador detecta o chão (is_on_floor)")

	# Teste de deslocamento real via input.
	var before := player.global_position
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
	Input.action_release("move_forward")
	for i in 10:
		await physics_frame
	var moved := player.global_position.distance_to(before)
	_check(moved > 0.5, "Jogador se desloca com W (%.2f m)" % moved)

	# Teste de colisão: empurrar o jogador contra um prédio.
	var building := world.get_node_or_null("Buildings/BlockA1") as StaticBody3D
	_check(building != null, "World contém prédios com colisão")
	if building != null:
		player.global_position = building.global_position + Vector3(0, 0.05, 6.5)
		await physics_frame
		Input.action_press("move_forward")
		for i in 60:
			await physics_frame
		Input.action_release("move_forward")
		for i in 5:
			await physics_frame
		var gap: float = player.global_position.z - building.global_position.z
		_check(gap > 2.0, "Prédio bloqueia o jogador (distância final %.2f m)" % gap)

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