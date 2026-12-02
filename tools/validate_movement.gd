extends SceneTree
## Testes automatizados do módulo de movimentação humana.
##
## Uso:
##   godot --headless --path . --script tools/validate_movement.gd
##
## Os testes rodam em física real (não em mocks): a arena é instanciada e o
## personagem se move de verdade. Cada teste imprime [OK]/[FAIL].
##
## Cobre os 20 itens obrigatórios do módulo:
##  caminhadas (normal/lenta/rápida/furtiva/agachada/furtiva-agachada),
##  corrida, resistência (consumo/recuperação/exaustão), condicionamento,
##  pulo (parado/em movimento), aterrissagem, transposição baixa/média,
##  escalada alta, bloqueio de obstáculo impossível, teto baixo,
##  rampas e escadas.

const ARENA_SCENE := "res://scenes/testing/MovementTestArena.tscn"
const PLAYER_SCENE := "res://scenes/player/Player.tscn"

var _failures: int = 0
var _checks: int = 0
var _arena: Node3D
var _player: CharacterBody3D
var _config: MovementConfig


func _initialize() -> void:
	print("== Validação do módulo de movimentação ==")
	await _setup()

	if _player == null:
		print("FALHA CRÍTICA: não foi possível carregar a arena/jogador.")
		quit(1)
		return

	await _test_walk_normal()
	await _test_walk_slow()
	await _test_walk_fast()
	await _test_stealth_walk()
	await _test_crouch_walk()
	await _test_stealth_crouch_walk()
	await _test_run()
	await _test_stamina_consumption()
	await _test_stamina_recovery()
	await _test_exhaustion()
	await _test_conditioning_evolution()
	await _test_jump_standing()
	await _test_jump_moving()
	await _test_landing()
	await _test_traverse_low()
	await _test_traverse_medium()
	await _test_climb_high()
	await _test_blocked_obstacle()
	await _test_low_ceiling()
	await _test_ramp_and_stairs()

	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)


# ------------------------------------------------------------- Setup ------

func _setup() -> void:
	if not ResourceLoader.exists(ARENA_SCENE):
		_check(false, "Arena de testes existe (%s)" % ARENA_SCENE)
		return
	_arena = load(ARENA_SCENE).instantiate() as Node3D
	root.add_child(_arena)
	await physics_frame
	await physics_frame
	_player = _arena.get_node_or_null("Player") as CharacterBody3D
	_check(_player != null, "Arena contém Player")
	if _player == null:
		return
	_config = _player.config
	_check(_config != null, "Player tem MovementConfig")
	_check(_player is PlayerController, "Player usa PlayerController")
	await _settle(60)


# ------------------------------------------------------------ Helpers -----

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


func _settle(frames: int = 20) -> void:
	for i in frames:
		await physics_frame


func _place(pos: Vector3, face: Vector3 = Vector3(0, 0, -1), refill: bool = true) -> void:
	_player.reset_movement_state()
	if refill:
		var st: StaminaComponent = _player.get_node("StaminaComponent")
		st.set_current(st.max_stamina)
	_player.global_position = pos
	_player.velocity = Vector3.ZERO
	_player.face_direction(face)
	await _settle(30)


func _release_all() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch", "stealth", "walk_slow", "walk_fast", "jump", "traverse"]:
		if InputMap.has_action(action):
			Input.action_release(action)


func _hold(action: String, frames: int, extra: Array = []) -> void:
	Input.action_press(action)
	for a in extra:
		Input.action_press(a)
	for i in frames:
		await physics_frame
	Input.action_release(action)
	for a in extra:
		Input.action_release(a)


## Mede a velocidade média estabilizada mantendo `action` por alguns frames.
## Retorna a velocidade média. `_last_measure_info` guarda o estado capturado
## enquanto as teclas ainda estavam pressionadas.
var _last_measure_info: Dictionary = {}

func _measure_speed(action: String, extra: Array = [], warmup: int = 40, sample: int = 40) -> float:
	Input.action_press(action)
	for a in extra:
		Input.action_press(a)
	for i in warmup:
		await physics_frame
	var total := 0.0
	for i in sample:
		await physics_frame
		total += _player.current_speed()
	_last_measure_info = _player.get_debug_info()
	Input.action_release(action)
	for a in extra:
		Input.action_release(a)
	await _settle(5)
	return total / float(sample)


func _near(value: float, target: float, tolerance: float) -> bool:
	return absf(value - target) <= tolerance


# ------------------------------------------------------------- Testes -----

func _test_walk_normal() -> void:
	await _place(Vector3(0, 0.1, 10))
	var speed := await _measure_speed("move_forward")
	_check(_near(speed, _config.speed_walk_normal, 0.25),
		"1. Caminhada normal ≈ %.2f m/s (obtido %.2f)" % [_config.speed_walk_normal, speed])
	_check(_player.current_state_name() in ["Walk", "Run"], "1b. Estado coerente ao caminhar (%s)" % _player.current_state_name())


func _test_walk_slow() -> void:
	await _place(Vector3(0, 0.1, 10))
	var speed := await _measure_speed("move_forward", ["walk_slow"])
	_check(_near(speed, _config.speed_walk_slow, 0.2),
		"2. Caminhada lenta ≈ %.2f m/s (obtido %.2f)" % [_config.speed_walk_slow, speed])


func _test_walk_fast() -> void:
	await _place(Vector3(0, 0.1, 10))
	var speed := await _measure_speed("move_forward", ["walk_fast"])
	_check(_near(speed, _config.speed_walk_fast, 0.25),
		"3. Caminhada rápida ≈ %.2f m/s (obtido %.2f)" % [_config.speed_walk_fast, speed])


func _test_stealth_walk() -> void:
	await _place(Vector3(0, 0.1, 10))
	var speed := await _measure_speed("move_forward", ["stealth"])
	_check(_near(speed, _config.speed_stealth, 0.2),
		"4. Caminhada furtiva ≈ %.2f m/s (obtido %.2f)" % [_config.speed_stealth, speed])
	_check(bool(_last_measure_info.get("stealth", false)), "4b. Estado furtivo ativo")


func _test_crouch_walk() -> void:
	await _place(Vector3(0, 0.1, 10))
	var speed := await _measure_speed("move_forward", ["crouch"], 50, 40)
	_check(_near(speed, _config.speed_crouch, 0.25),
		"5. Caminhada agachada ≈ %.2f m/s (obtido %.2f)" % [_config.speed_crouch, speed])
	var ch: float = float(_last_measure_info.get("crouch", 0.0))
	_check(ch > 0.5, "5b. Postura agachada ativa (blend %.2f)" % ch)
	_check(str(_last_measure_info.get("state", "")) in ["Crouch Walk", "Crouch"],
		"5c. Estado de agachamento (%s)" % str(_last_measure_info.get("state", "")))


func _test_stealth_crouch_walk() -> void:
	await _place(Vector3(0, 0.1, 10))
	var speed := await _measure_speed("move_forward", ["crouch", "stealth"], 50, 40)
	_check(_near(speed, _config.speed_stealth_crouch, 0.2),
		"6. Caminhada furtiva agachada ≈ %.2f m/s (obtido %.2f)" % [_config.speed_stealth_crouch, speed])


func _test_run() -> void:
	await _place(Vector3(0, 0.1, 10))
	_player.set_run_intensity(1)
	var speed := await _measure_speed("move_forward", ["sprint"], 50, 40)
	_check(_near(speed, _config.speed_run_normal, 0.4),
		"7. Corrida normal ≈ %.2f m/s (obtido %.2f)" % [_config.speed_run_normal, speed])
	_check(str(_last_measure_info.get("state", "")) == "Run", "7b. Estado = Run (%s)" % str(_last_measure_info.get("state", "")))


func _test_stamina_consumption() -> void:
	await _place(Vector3(0, 0.1, 10))
	var stamina: StaminaComponent = _player.get_node("StaminaComponent")
	stamina.set_current(stamina.max_stamina)
	_player.set_run_intensity(2)
	await _hold("move_forward", 120, ["sprint"])
	_check(stamina.current < stamina.max_stamina - 3.0,
		"8. Corrida consome resistência (%.1f/%.1f)" % [stamina.current, stamina.max_stamina])


func _test_stamina_recovery() -> void:
	await _place(Vector3(0, 0.1, 10))
	var stamina: StaminaComponent = _player.get_node("StaminaComponent")
	stamina.set_current(40.0)
	await _hold("move_forward", 180)  # caminhando
	_check(stamina.current > 40.0, "9. Recupera resistência caminhando (%.1f)" % stamina.current)
	# Recuperação em repouso deve ser mais rápida.
	var after_walk := stamina.current
	stamina.set_current(40.0)
	await _settle(150)
	_check(stamina.current > 40.0, "9b. Recupera resistência em repouso (%.1f)" % stamina.current)
	_check(stamina.current >= after_walk - 1.0, "9c. Repouso recupera ao menos tão bem quanto caminhar")


func _test_exhaustion() -> void:
	var origin := Vector3(0, 0.1, 10)
	await _place(origin)
	var stamina: StaminaComponent = _player.get_node("StaminaComponent")
	# Corrida intensa = Shift + X (walk_fast), conforme o Input Map.
	# Drena ~4 pts/s; 100 pts ≈ 25 s. Mantemos o personagem em espaço aberto
	# (teleporte para o início sem zerar a velocidade) para não esbarrar na parede.
	Input.action_press("move_forward")
	Input.action_press("sprint")
	Input.action_press("walk_fast")
	var reached_zero := false
	for i in 1900:
		await physics_frame
		if i % 40 == 0:
			var v := _player.velocity
			_player.global_position = origin
			_player.velocity = v
		if stamina.current <= 0.01:
			reached_zero = true
	Input.action_release("move_forward")
	Input.action_release("sprint")
	Input.action_release("walk_fast")
	_check(reached_zero or stamina.current <= 0.5,
		"10. Resistência esgotada ao correr intenso (%.1f)" % stamina.current)
	_check(stamina.current >= 0.0, "10b. Resistência nunca fica negativa (%.1f)" % stamina.current)
	_check(stamina.is_exhausted(), "10c. Componente marca exaustão")
	# Deve continuar andando (não travar).
	await _settle(5)
	var before := _player.global_position
	await _hold("move_forward", 60)
	var moved := _player.global_position.distance_to(before)
	_check(moved > 0.2, "10d. Continua andando exausto (%.2f m)" % moved)


func _test_conditioning_evolution() -> void:
	await _place(Vector3(0, 0.1, 10))
	var cond: ConditioningComponent = _player.get_node("ConditioningComponent")
	cond.set_conditioning(0.0)
	_player.set_run_intensity(1)
	await _hold("move_forward", 150, ["sprint"])
	_check(cond.conditioning > 0.5, "11. Condicionamento evolui correndo (%.2f)" % cond.conditioning)
	# Retornos decrescentes: ganho no topo deve ser menor que no início.
	cond.set_conditioning(10.0)
	var low_start := cond.conditioning
	cond.add_activity(2.0, 1.0)
	var low_gain := cond.conditioning - low_start
	cond.set_conditioning(90.0)
	var high_start := cond.conditioning
	cond.add_activity(2.0, 1.0)
	var high_gain := cond.conditioning - high_start
	_check(high_gain < low_gain, "11b. Retornos decrescentes (baixo %.3f > alto %.3f)" % [low_gain, high_gain])
	_check(high_gain > 0.0, "11c. Ainda evolui no topo (%.3f)" % high_gain)
	# Não chega ao máximo rapidamente.
	cond.set_conditioning(0.0)
	cond.add_activity(60.0, 1.0)
	_check(cond.conditioning < 80.0, "11d. Não atinge condicionamento máximo rápido (%.1f)" % cond.conditioning)


func _test_jump_standing() -> void:
	await _place(Vector3(0, 0.1, 10))
	var ground_y := _player.global_position.y
	_player.request_jump()
	var max_y := ground_y
	for i in 90:
		await physics_frame
		max_y = maxf(max_y, _player.global_position.y)
		if i > 20 and _player.is_on_floor():
			break
	var apex := max_y - ground_y
	_check(apex > 0.6, "12. Pulo parado atinge altura (%.2f m)" % apex)
	_check(_player.is_on_floor(), "12b. Aterrissa após o pulo")
	# Não pode pular de novo no ar (sem pulo infinito).
	await _place(Vector3(0, 0.1, 10))
	_player.request_jump()
	await _settle(6)
	var vy_air := _player.velocity.y
	_player.request_jump()  # tentativa no ar
	await _settle(2)
	_check(_player.velocity.y <= vy_air + 0.5, "12c. Sem pulo infinito no ar")


func _test_jump_moving() -> void:
	await _place(Vector3(0, 0.1, 12))
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
	var before := _player.global_position
	_player.request_jump()
	var airborne := false
	for i in 70:
		await physics_frame
		if not _player.is_on_floor():
			airborne = true
	Input.action_release("move_forward")
	await _settle(20)
	var travelled := _player.global_position.distance_to(before)
	_check(airborne, "13. Pulo em movimento sai do chão")
	_check(travelled > 1.5, "13b. Mantém deslocamento horizontal (%.2f m)" % travelled)


func _test_landing() -> void:
	await _place(Vector3(0, 0.1, 10))
	var landed_info: Array = []
	_player.landed.connect(func(impact: float, hard: bool): landed_info.append([impact, hard]))
	_player.request_jump()
	for i in 120:
		await physics_frame
		if not landed_info.is_empty():
			break
	_check(not landed_info.is_empty(), "14. Evento de aterrissagem disparado")
	if not landed_info.is_empty():
		_check(landed_info[0][0] > 0.0, "14b. Impacto de aterrissagem > 0 (%.2f)" % landed_info[0][0])
	_check(_player.is_on_floor(), "14c. Personagem no chão após aterrissar")


func _test_traverse_low() -> void:
	var front: Vector3 = _arena.get_node("Arena").get_landmark("low_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	var start := _player.global_position
	_player.request_traversal()
	await _settle(10)
	var was_traversing: bool = _player.is_traversing()
	for i in 90:
		await physics_frame
		if not _player.is_traversing() and i > 10:
			break
	await _settle(20)
	var dz := start.z - _player.global_position.z
	_check(was_traversing, "15. Transposição baixa iniciada")
	_check(dz > 0.5, "15b. Passou para o outro lado do obstáculo (%.2f m)" % dz)
	_check(_player.is_on_floor(), "15c. Aterrissou após transpor")


func _test_traverse_medium() -> void:
	var front: Vector3 = _arena.get_node("Arena").get_landmark("medium_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	var start := _player.global_position
	_player.request_traversal()
	await _settle(10)
	var was_traversing: bool = _player.is_traversing()
	for i in 120:
		await physics_frame
		if not _player.is_traversing() and i > 10:
			break
	await _settle(20)
	var dz := start.z - _player.global_position.z
	_check(was_traversing, "16. Transposição média iniciada")
	_check(dz > 0.5, "16b. Passou para o outro lado (%.2f m)" % dz)
	_check(_player.is_on_floor(), "16c. Aterrissou após transpor")


func _test_climb_high() -> void:
	var front: Vector3 = _arena.get_node("Arena").get_landmark("high_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	var start := _player.global_position
	_player.request_traversal()
	await _settle(10)
	var was_traversing: bool = _player.is_traversing()
	for i in 160:
		await physics_frame
		if not _player.is_traversing() and i > 10:
			break
	await _settle(25)
	var dz := start.z - _player.global_position.z
	_check(was_traversing, "17. Escalada alta iniciada")
	_check(dz > 0.5, "17b. Subiu e passou para o outro lado (%.2f m)" % dz)
	_check(_player.is_on_floor(), "17c. Aterrissou após escalar")


func _test_blocked_obstacle() -> void:
	var front: Vector3 = _arena.get_node("Arena").get_landmark("unscalable_wall_front")
	await _place(front, Vector3(0, 0, -1))
	var blocked: Array = []
	_player.traversal_blocked.connect(func(reason: String): blocked.append(reason))
	var start := _player.global_position
	_player.request_traversal()
	await _settle(30)
	_check(not _player.is_traversing(), "18. Barreira impossível não é transposta")
	_check(not blocked.is_empty(), "18b. Recusa reportada (%s)" % (blocked[0] if not blocked.is_empty() else "-"))
	var dz := absf(start.z - _player.global_position.z)
	_check(dz < 0.3, "18c. Personagem não atravessou a geometria (%.2f m)" % dz)


func _test_low_ceiling() -> void:
	var front: Vector3 = _arena.get_node("Arena").get_landmark("low_ceiling_front")
	await _place(front, Vector3(0, 0, -1))
	# Agacha e entra sob o teto.
	Input.action_press("crouch")
	Input.action_press("move_forward")
	await _settle(70)
	var blocked_standing: bool = _player.is_standing_blocked()
	var crouch_h: float = _player.capsule_height()
	Input.action_release("crouch")
	await _settle(40)
	var height_after_release: float = _player.capsule_height()
	Input.action_release("move_forward")
	_check(blocked_standing, "19. Teto baixo detectado sob o obstáculo")
	_check(crouch_h < _config.stand_height - 0.3, "19b. Cápsula reduzida sob o teto (%.2f)" % crouch_h)
	_check(height_after_release < _config.stand_height - 0.3,
		"19c. Não levanta com teto bloqueando (%.2f)" % height_after_release)


func _test_ramp_and_stairs() -> void:
	var arena := _arena.get_node("Arena")
	# Rampa.
	await _place(arena.get_landmark("ramp_base"), Vector3(0, 0, -1))
	var y0 := _player.global_position.y
	await _hold("move_forward", 110)
	var y1 := _player.global_position.y
	_check(y1 > y0 + 0.5, "20. Sobe rampa (y %.2f → %.2f)" % [y0, y1])

	# Escadas.
	await _place(arena.get_landmark("stairs_base"), Vector3(0, 0, -1))
	var sy0 := _player.global_position.y
	await _hold("move_forward", 130)
	var sy1 := _player.global_position.y
	_check(sy1 > sy0 + 0.5, "20b. Sobe escadas (y %.2f → %.2f)" % [sy0, sy1])
	await _settle(40)
	_check(_player.is_on_floor(), "20c. Mantém contato com o chão em escadas (y=%.2f)" % _player.global_position.y)