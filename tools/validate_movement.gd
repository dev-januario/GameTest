extends SceneTree
## Testes automatizados do módulo de movimentação (revisão).
##
## Uso:
##   godot --headless --path . --script tools/validate_movement.gd
##
## Roda em física real: a arena é instanciada e o personagem se move de fato.
## Cada verificação imprime [OK]/[FAIL].
##
## Cobre os 20 itens obrigatórios da revisão:
##  1 altura 1,80 m · 2 proporções · 3 articulações dos braços ·
##  4 articulações das pernas · 5 caminhada normal · 6 caminhada lenta ·
##  7 corrida · 8 corrida até ~30 s · 9 agachar segurando Ctrl ·
##  10 voltar a ficar em pé ao soltar · 11 furtivo em pé · 12 furtivo agachado ·
##  13 agachar + furtivo · 14 pulo · 15 parkour 1 braço (médio) ·
##  16 transposição 2 mãos (alto) · 17 colisões na transposição ·
##  18 dimensões dos obstáculos · 19 câmera nas posturas · 20 HUD.

class TestCameraWaterSource:
	extends RefCounted

	func water_depth_at(_position: Vector2) -> float:
		return 2.0


const ARENA_SCENE := "res://scenes/testing/MovementTestArena.tscn"

var _failures: int = 0
var _checks: int = 0
var _arena: Node3D
var _player: PlayerController
var _config: MovementConfig
var _profiles: CameraProfileSet
var _rig: HumanoidRig
var _last_measure_info: Dictionary = {}


func _initialize() -> void:
	print("== Validação do módulo de movimentação (revisão) ==")
	await _setup()
	if _player == null:
		print("FALHA CRÍTICA: não foi possível carregar a arena/jogador.")
		quit(1)
		return

	await _test_height()
	await _test_proportions()
	await _test_arm_joints()
	await _test_leg_joints()
	await _test_walk_normal()
	await _test_walk_slow()
	await _test_run()
	await _test_run_duration()
	await _test_crouch_hold()
	await _test_crouch_release()
	await _test_stealth_standing()
	await _test_stealth_crouched()
	await _test_crouch_stealth_combination()
	await _test_jump()
	await _test_parkour_medium()
	await _test_climb_high()
	await _test_hang_drop()
	await _test_traversal_collisions()
	await _test_obstacle_dimensions()
	await _test_camera_postures()
	await _test_camera_framing()
	await _test_camera_profiles()
	await _test_camera_profile_direction_independence()
	await _test_camera_acceptance()
	await _test_step_up_curb()
	await _test_step_up_running()
	await _test_step_up_no_jump_animation()
	await _test_step_down()
	await _test_stairs_ascend()
	await _test_stairs_descend()
	await _test_stairs_fast()
	await _test_stairs_descend_running()
	await _test_stairs_descend_sprint()
	await _test_descend_leg_alternation()
	await _test_descend_one_step_at_a_time()
	await _test_stairs_ascend_running_keeps_run_state()
	await _test_stairs_speed_retention()
	await _test_sidewalk_running_ascent_descent()
	await _test_descend_preserves_direction()
	await _test_no_stall_between_steps()
	await _test_speed_restores_on_flat()
	await _test_leg_alternation()
	await _test_stairs_direction_change()
	await _test_step_up_corner()
	await _test_medium_ledge_requires_parkour()
	await _test_debug_interface()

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
	_player = _arena.get_node_or_null("Player") as PlayerController
	_check(_player != null, "Arena contém Player")
	if _player == null:
		return
	_config = _player.config
	_rig = _player.get_node_or_null("Visual/Rig") as HumanoidRig
	_check(_config != null, "Player tem MovementConfig")
	_check(_rig != null, "Player tem HumanoidRig")
	_profiles = _player.camera_profiles()
	_check(_profiles != null, "Player tem CameraProfileSet")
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
	# A movimentação é relativa à câmera: alinhar o SpringArm com a direção
	# pedida para que "move_forward" aponte para onde o teste espera.
	var arm := _player.get_node("SpringArm") as SpringArm3D
	var d := face
	d.y = 0.0
	if d.length_squared() > 0.0001:
		arm.rotation.y = atan2(-d.x, -d.z)
	await _settle(30)


func _hold(action: String, frames: int, extra: Array = []) -> void:
	Input.action_press(action)
	for a in extra:
		Input.action_press(a)
	for i in frames:
		await physics_frame
	Input.action_release(action)
	for a in extra:
		Input.action_release(a)


func _measure_speed(action: String, extra: Array = [], warmup: int = 45, sample: int = 45) -> float:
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
	await _settle(6)
	return total / float(sample)


func _near(value: float, target: float, tolerance: float) -> bool:
	return absf(value - target) <= tolerance


## Dispara uma ação de input real (evento), para acionar handlers de
## _unhandled_input (ex.: o segundo Espaço no pendurado).
func _press_action_event(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var ev_up := InputEventAction.new()
	ev_up.action = action
	ev_up.pressed = false
	Input.parse_input_event(ev_up)


# ------------------------------------------------------------- Testes -----

func _test_height() -> void:
	var h := _rig.measured_height()
	_check(_near(h, 1.80, 0.03), "1. Personagem mede %.3f m (alvo 1,80)" % h)
	# Cápsula de colisão compatível.
	_check(_near(_player.capsule_height(), 1.80, 0.02),
		"1b. Cápsula em pé = %.2f m" % _player.capsule_height())


func _test_proportions() -> void:
	var ankle := _rig.joint_height("ankle_l")
	var knee := _rig.joint_height("knee_l")
	var hip := _rig.joint_height("hip_l")
	var shoulder := _rig.joint_height("shoulder_l")
	var head := _rig.joint_height("head")
	_check(ankle > 0.0 and ankle < 0.15, "2. Tornozelo baixo (y=%.2f)" % ankle)
	_check(knee > ankle and knee < hip, "2b. Joelho entre tornozelo e quadril (y=%.2f)" % knee)
	_check(hip > 0.85 and hip < 1.0, "2c. Quadril na altura humana (y=%.2f)" % hip)
	_check(shoulder > hip + 0.4, "2d. Ombros acima do quadril (y=%.2f)" % shoulder)
	_check(head > shoulder and head < 1.80, "2e. Cabeça acima dos ombros (y=%.2f)" % head)


func _test_arm_joints() -> void:
	# Caminhando, cotovelo e ombro devem se mover.
	await _place(Vector3(0, 0.1, 11))
	Input.action_press("move_forward")
	var max_shoulder := 0.0
	var max_elbow := 0.0
	var max_wrist := 0.0
	for i in 70:
		await physics_frame
		max_shoulder = maxf(max_shoulder, absf(_rig.get_joint("shoulder_l").rotation.x))
		max_elbow = maxf(max_elbow, absf(_rig.get_joint("elbow_l").rotation.x))
		max_wrist = maxf(max_wrist, absf(_rig.get_joint("wrist_l").rotation.x))
	Input.action_release("move_forward")
	await _settle(6)
	_check(max_shoulder > 0.15, "3. Ombro articula ao caminhar (max=%.2f rad)" % max_shoulder)
	_check(max_elbow > 0.2, "3b. Cotovelo articula (max=%.2f rad)" % max_elbow)
	_check(max_wrist > 0.02, "3c. Pulso articula (max=%.2f rad)" % max_wrist)


func _test_leg_joints() -> void:
	await _place(Vector3(0, 0.1, 11))
	Input.action_press("move_forward")
	var max_hip := 0.0
	var max_knee := 0.0
	var max_ankle := 0.0
	for i in 70:
		await physics_frame
		max_hip = maxf(max_hip, absf(_rig.get_joint("hip_l").rotation.x))
		max_knee = maxf(max_knee, absf(_rig.get_joint("knee_l").rotation.x))
		max_ankle = maxf(max_ankle, absf(_rig.get_joint("ankle_l").rotation.x))
	Input.action_release("move_forward")
	await _settle(6)
	_check(max_hip > 0.2, "4. Quadril articula (max=%.2f rad)" % max_hip)
	_check(max_knee > 0.2, "4b. Joelho articula (max=%.2f rad)" % max_knee)
	_check(max_ankle > 0.02, "4c. Tornozelo articula (max=%.2f rad)" % max_ankle)


func _test_walk_normal() -> void:
	await _place(Vector3(0, 0.1, 11))
	var speed := await _measure_speed("move_forward")
	_check(_near(speed, _config.speed_walk_normal, 0.3),
		"5. Caminhada normal ≈ %.2f m/s (obtido %.2f)" % [_config.speed_walk_normal, speed])


func _test_walk_slow() -> void:
	# Caminhada lenta = furtiva em pé (Alt). Verifica a velocidade furtiva.
	await _place(Vector3(0, 0.1, 11))
	_player.set_stealth(true)
	var speed := await _measure_speed("move_forward")
	_player.set_stealth(false)
	_check(_near(speed, _config.speed_stealth, 0.25),
		"6. Caminhada lenta/furtiva ≈ %.2f m/s (obtido %.2f)" % [_config.speed_stealth, speed])


func _test_run() -> void:
	await _place(Vector3(0, 0.1, 11))
	var speed := await _measure_speed("move_forward", ["sprint"])
	_check(_near(speed, _config.speed_run_normal, 0.4),
		"7. Corrida ≈ %.2f m/s (obtido %.2f)" % [_config.speed_run_normal, speed])
	_check(str(_last_measure_info.get("state", "")) == "Run",
		"7b. Estado = Run (%s)" % str(_last_measure_info.get("state", "")))


func _test_run_duration() -> void:
	# Corrida com resistência cheia deve durar ~30 s (drain 3,3/s → ~30 s).
	var st: StaminaComponent = _player.get_node("StaminaComponent")
	var expected := st.max_stamina / _config.stamina_drain_normal
	_check(_near(expected, 30.0, 3.0),
		"8. Duração teórica da corrida ≈ %.1f s (alvo ~30 s)" % expected)
	# Mede na prática mantendo o personagem em espaço aberto.
	var origin := Vector3(0, 0.1, 11)
	await _place(origin)
	var elapsed := 0.0
	var dt := 1.0 / 60.0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var ran_out := false
	for i in 2100:
		await physics_frame
		elapsed += dt
		if i % 40 == 0:
			var v := _player.velocity
			_player.global_position = origin
			_player.velocity = v
		if st.current <= 0.01:
			ran_out = true
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(ran_out, "8b. Resistência esgota após corrida contínua")
	_check(elapsed > 25.0 and elapsed < 35.0,
		"8c. Corrida durou %.1f s (entre 25 e 35)" % elapsed)


func _test_crouch_hold() -> void:
	await _place(Vector3(0, 0.1, 11))
	Input.action_press("crouch")
	await _settle(45)
	var info := _player.get_debug_info()
	var height := _player.capsule_height()
	var knee := _rig.get_joint("knee_l").rotation.x
	var knee_front := _rig.get_joint("knee_r").rotation.x
	var knee_out := _rig.get_joint("hip_l").rotation.z
	var pelvis_y := _rig.pelvis.position.y
	Input.action_release("crouch")
	await _settle(30)
	_check(float(info.get("crouch", 0.0)) > 0.9, "9. Agacha segurando Ctrl (blend=%.2f)" % float(info.get("crouch", 0.0)))
	_check(height < _config.stand_height - 0.3, "9b. Cápsula reduzida (%.2f m)" % height)
	_check(knee_front < -0.8, "9c. Joelho da frente dobra (%.2f rad)" % knee_front)
	_check(knee_out > 0.15, "9c2. Joelho de apoio abre para fora (z=%.2f rad)" % knee_out)
	_check(pelvis_y < 0.75, "9d. Pelve desce (y=%.2f)" % pelvis_y)


func _test_crouch_release() -> void:
	await _place(Vector3(0, 0.1, 11))
	Input.action_press("crouch")
	await _settle(40)
	Input.action_release("crouch")
	await _settle(50)
	var height := _player.capsule_height()
	_check(_near(height, _config.stand_height, 0.05),
		"10. Volta a ficar em pé ao soltar Ctrl (%.2f m)" % height)


func _test_stealth_standing() -> void:
	await _place(Vector3(0, 0.1, 11))
	_player.set_stealth(true)
	await _settle(10)
	var speed := await _measure_speed("move_forward")
	var info := _last_measure_info
	_player.set_stealth(false)
	_check(bool(info.get("stealth", false)), "11. Furtivo ativo em pé")
	_check(_player.capsule_height() > _config.stand_height - 0.1, "11b. Furtivo não agacha (%.2f m)" % _player.capsule_height())
	_check(speed < _config.speed_walk_normal - 0.5, "11c. Furtivo reduz velocidade (%.2f m/s)" % speed)


func _test_stealth_crouched() -> void:
	await _place(Vector3(0, 0.1, 11))
	_player.set_stealth(true)
	Input.action_press("crouch")
	await _settle(40)
	var speed := await _measure_speed("move_forward")
	Input.action_release("crouch")
	_player.set_stealth(false)
	await _settle(20)
	_check(_near(speed, _config.speed_stealth_crouch, 0.2),
		"12. Furtivo agachado ≈ %.2f m/s (obtido %.2f)" % [_config.speed_stealth_crouch, speed])


func _test_crouch_stealth_combination() -> void:
	# Agachado normal deve ser mais rápido que agachado furtivo.
	await _place(Vector3(0, 0.1, 11))
	Input.action_press("crouch")
	await _settle(40)
	var normal_crouch := await _measure_speed("move_forward")
	_player.set_stealth(true)
	var stealth_crouch := await _measure_speed("move_forward")
	Input.action_release("crouch")
	_player.set_stealth(false)
	await _settle(20)
	_check(normal_crouch > stealth_crouch + 0.3,
		"13. Agachado (%.2f) mais rápido que furtivo agachado (%.2f)" % [normal_crouch, stealth_crouch])
	_check(_near(normal_crouch, _config.speed_crouch, 0.3),
		"13b. Caminhada agachada ≈ %.2f m/s" % _config.speed_crouch)


func _test_jump() -> void:
	await _place(Vector3(0, 0.1, 11))
	var ground_y := _player.global_position.y
	_player.request_jump()
	var max_y := ground_y
	var airborne := false
	for i in 100:
		await physics_frame
		max_y = maxf(max_y, _player.global_position.y)
		if not _player.is_on_floor():
			airborne = true
		if i > 20 and _player.is_on_floor():
			break
	var apex := max_y - ground_y
	_check(airborne, "14. Pulo tira o personagem do chão")
	_check(apex > 0.6, "14b. Altura do pulo (%.2f m)" % apex)
	_check(_player.is_on_floor(), "14c. Aterrissa após o pulo")



func _test_parkour_medium() -> void:
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("medium_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	var start := _player.global_position
	_player.request_traversal()
	await _settle(10)
	var traversing := _player.is_traversing()
	# Regra: pernas para a ESQUERDA => braço de apoio DIREITO.
	var max_shoulder_r := 0.0
	var max_shoulder_l := 0.0
	var min_ankle_x := 0.0   # mais negativo = mais para a ESQUERDA
	for i in 140:
		await physics_frame
		max_shoulder_r = maxf(max_shoulder_r, absf(_rig.get_joint("shoulder_r").rotation.x))
		max_shoulder_l = maxf(max_shoulder_l, absf(_rig.get_joint("shoulder_l").rotation.x))
		var ax: float = (_player.get_global_transform().affine_inverse() * _rig.ankle_r.global_position).x
		min_ankle_x = minf(min_ankle_x, ax)
		if not _player.is_traversing() and i > 10:
			break
	await _settle(25)
	var dz := start.z - _player.global_position.z
	_check(traversing, "15. Parkour médio iniciado")
	_check(dz > 0.5, "15b. Passou para o outro lado (%.2f m)" % dz)
	_check(max_shoulder_r > 1.0, "15c. Braço DIREITO é o de apoio (max=%.2f rad)" % max_shoulder_r)
	_check(max_shoulder_r > max_shoulder_l, "15d. Braço de apoio mais ativo que o outro (R=%.2f > L=%.2f)" % [max_shoulder_r, max_shoulder_l])
	_check(min_ankle_x < -0.15, "15e. Pernas varrem para a ESQUERDA (x=%.2f)" % min_ankle_x)
	_check(_player.is_on_floor(), "15f. Aterrissou após o parkour")


func _test_climb_high() -> void:
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("high_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	_player.request_traversal()
	# Fase 1: pula e agarra -> deve FICAR PENDURADO (não atravessar sozinho).
	var reached_hang := false
	for i in 90:
		await physics_frame
		if _player.is_hanging():
			reached_hang = true
			break
	_check(reached_hang, "16. Personagem fica PENDURADO na cerca")
	_check(_player.traversal_phase() == "hang", "16b. Fase = hang (%s)" % _player.traversal_phase())
	# Pendurado, os dois braços ficam acima (ombros articulados).
	var hang_shoulder_l := absf(_rig.get_joint("shoulder_l").rotation.x)
	var hang_shoulder_r := absf(_rig.get_joint("shoulder_r").rotation.x)
	_check(hang_shoulder_l > 1.8 and hang_shoulder_r > 1.8,
		"16c. Dois braços acima ao pendurar (L=%.2f R=%.2f rad)" % [hang_shoulder_l, hang_shoulder_r])
	# Pernas abaixo da cerca (pés no chão/abaixo do topo).
	_check(_player.global_position.y < 1.0, "16d. Pernas abaixo da cerca (y=%.2f)" % _player.global_position.y)
	# Fica parado pendurado (não avança sozinho).
	var hang_pos := _player.global_position
	await _settle(30)
	_check(_player.is_hanging(), "16e. Continua pendurado sem input")
	_check(_player.global_position.distance_to(hang_pos) < 0.1, "16f. Pendurado não se move sozinho")
	# Fase 2: segundo "Espaço" executa o parkour e ultrapassa a cerca.
	_press_action_event("jump")
	await physics_frame
	var saw_vault := false
	var max_shoulder_r := 0.0
	var min_ankle_x := 0.0
	for i in 160:
		await physics_frame
		if _player.traversal_phase() == "vault":
			saw_vault = true
		max_shoulder_r = maxf(max_shoulder_r, absf(_rig.get_joint("shoulder_r").rotation.x))
		var ax: float = (_player.get_global_transform().affine_inverse() * _rig.ankle_r.global_position).x
		min_ankle_x = minf(min_ankle_x, ax)
		if not _player.is_traversing() and i > 10:
			break
	await _settle(30)
	_check(saw_vault, "16g. Segundo Espaço inicia o parkour (fase vault)")
	_check(max_shoulder_r > 1.0, "16h. Apoio transfere para o braço direito (%.2f rad)" % max_shoulder_r)
	_check(min_ankle_x < -0.15, "16i. Pernas passam para a ESQUERDA (x=%.2f)" % min_ankle_x)
	var dz := _player.global_position.z - (front.z - 1.15)
	_check(_player.global_position.z < front.z - 0.5, "16j. Atravessou para o outro lado (z=%.2f)" % _player.global_position.z)
	_check(_player.is_on_floor(), "16k. Aterrissou do outro lado")


func _test_hang_drop() -> void:
	# Soltar com Ctrl/S/Espaço: cai sem subir.
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("high_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	_player.request_traversal()
	var reached_hang := false
	for i in 90:
		await physics_frame
		if _player.is_hanging():
			reached_hang = true
			break
	_check(reached_hang, "16l. Pendurado para testar soltura")
	var hang_y := _player.global_position.y
	# Solta via Ctrl (ação crouch).
	Input.action_press("crouch")
	await physics_frame
	Input.action_release("crouch")
	await _settle(60)
	_check(not _player.is_traversing(), "16m. Soltou a cerca")
	_check(_player.global_position.y <= hang_y + 0.1, "16n. Não subiu ao soltar (caiu)")


func _test_traversal_collisions() -> void:
	# Durante uma transposição, o personagem não deve ficar dentro de geometria.
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("medium_obstacle_front")
	await _place(front, Vector3(0, 0, -1))
	_player.request_traversal()
	var inside_geometry := false
	var space := _player.get_world_3d().direct_space_state
	for i in 60:
		await physics_frame
		if _player.is_traversing():
			var q := PhysicsPointQueryParameters3D.new()
			q.position = _player.global_position + Vector3(0, 0.9, 0)
			q.collision_mask = 1
			q.exclude = [_player.get_rid()]
			if not space.intersect_point(q).is_empty():
				inside_geometry = true
	_check(not inside_geometry, "17. Não atravessa geometria durante transposição")
	await _settle(30)
	_check(_player.is_on_floor(), "17b. Termina apoiado no chão")


func _test_obstacle_dimensions() -> void:
	var arena := _arena.get_node("Arena")
	var low := arena.get_node_or_null("LowObstacle") as StaticBody3D
	var medium := arena.get_node_or_null("MediumObstacle") as StaticBody3D
	var high := arena.get_node_or_null("HighObstacle") as StaticBody3D
	var low_h := _obstacle_height(low)
	var med_h := _obstacle_height(medium)
	var high_h := _obstacle_height(high)
	_check(low_h > 0.0 and low_h <= _config.obstacle_low_max + 0.02,
		"18. Obstáculo baixo ≤ %.2f m (%.2f)" % [_config.obstacle_low_max, low_h])
	_check(med_h > _config.obstacle_low_max and med_h <= _config.obstacle_medium_max,
		"18b. Obstáculo médio em (%.2f, %.2f] (%.2f)" % [_config.obstacle_low_max, _config.obstacle_medium_max, med_h])
	_check(high_h > _config.obstacle_medium_max and high_h <= _config.obstacle_high_max,
		"18c. Obstáculo alto em (%.2f, %.2f] (%.2f)" % [_config.obstacle_medium_max, _config.obstacle_high_max, high_h])


func _obstacle_height(body: StaticBody3D) -> float:
	if body == null:
		return -1.0
	for child in body.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is BoxShape3D:
			return ((child as CollisionShape3D).shape as BoxShape3D).size.y
	return -1.0


func _test_camera_postures() -> void:
	var arm := _player.get_node("SpringArm") as SpringArm3D
	await _place(Vector3(0, 0.1, 11))
	await _settle(20)
	var stand_cam := arm.position.y
	Input.action_press("crouch")
	await _settle(50)
	var crouch_cam := arm.position.y
	Input.action_release("crouch")
	await _settle(50)
	var restored_cam := arm.position.y
	_check(crouch_cam < stand_cam - 0.3, "19. Câmera desce ao agachar (%.2f → %.2f)" % [stand_cam, crouch_cam])
	_check(_near(restored_cam, stand_cam, 0.05), "19b. Câmera volta ao levantar (%.2f)" % restored_cam)


func _test_camera_framing() -> void:
	var arm := _player.get_node("SpringArm") as SpringArm3D
	var camera := _player.get_node("SpringArm/Camera3D") as Camera3D
	await _place(Vector3(0, 0.1, 0))
	await _settle(40)
	_check(_near(arm.spring_length, _profiles.walk.distance, 0.05),
		"19c. Parado usa distância próxima (%.2f m)" % arm.spring_length)
	_check(arm.position.x > 0.0,
		"19c1. Câmera mantém deslocamento discreto sobre o ombro")
	_check(_near(camera.fov, 70.0, 0.01),
		"19c1b. Enquadramento próximo não depende de ampliar o FOV")
	var viewport_width := camera.get_viewport().get_visible_rect().size.x
	var viewport_height := camera.get_viewport().get_visible_rect().size.y
	var walk_focus := _player.global_position + Vector3.UP * _profiles.walk.focus_height
	var walk_subject_x := camera.unproject_position(walk_focus).x / viewport_width
	_check(_near(walk_subject_x, 0.35, 0.03),
		"19c1c. Personagem fica 15%% à esquerda (proporção %.2f)" % walk_subject_x)
	var walk_ankle_y := camera.unproject_position(_rig.get_joint("ankle_l").global_position).y
	_check(walk_ankle_y >= viewport_height * 0.9,
		"19c1e. Pernas ficam fora da área principal durante caminhada")

	var initial_yaw := arm.rotation.y
	for i in 360:
		arm.rotation.y = initial_yaw + TAU * float(i + 1) / 360.0
		await physics_frame
	_check(absf(arm.rotation.y - initial_yaw - TAU) < 0.01,
		"19c1d. Câmera completa uma rotação de 360 graus")
	arm.rotation.y = initial_yaw

	Input.action_press("move_forward")
	await _settle(25)
	_check(_near(arm.spring_length, _profiles.walk.distance, 0.1),
		"19c2. Caminhada normal mantém distância próxima")
	Input.action_release("move_forward")

	_player.set_stealth(true)
	Input.action_press("move_forward")
	await _settle(25)
	_check(_near(arm.spring_length, _profiles.walk.distance, 0.1),
		"19c3. Caminhada furtiva mantém distância próxima")
	Input.action_release("move_forward")
	_player.set_stealth(false)

	await _place(Vector3(0, 0.1, 0))
	Input.action_press("crouch")
	Input.action_press("move_forward")
	await _settle(30)
	_check(_near(arm.spring_length, _profiles.walk.distance, 0.1),
		"19c4. Caminhada agachada mantém distância próxima")
	Input.action_release("crouch")
	Input.action_release("move_forward")

	Input.action_press("move_forward")
	Input.action_press("sprint")
	await physics_frame
	var first_run_distance := arm.spring_length
	await _settle(8)
	var transitioning_distance := arm.spring_length
	_check(transitioning_distance > first_run_distance,
		"19d. Corrida inicia afastamento gradual")
	_check(transitioning_distance < _profiles.run.distance - 0.1,
		"19e. Corrida não salta instantaneamente para o enquadramento distante")
	await _settle(80)
	_check(_near(arm.spring_length, _profiles.run.distance, 0.1),
		"19f. Corrida estabiliza na distância de corpo inteiro (%.2f m)" % arm.spring_length)
	var run_focus := _player.global_position + Vector3.UP * _profiles.run.focus_height
	var run_subject_x := camera.unproject_position(run_focus).x / viewport_width
	_check(_near(run_subject_x, 0.45, 0.03),
		"19f2. Corrida mantém leve deslocamento à esquerda (proporção %.2f)" % run_subject_x)
	var head_screen := camera.unproject_position(_rig.get_joint("head").global_position)
	var left_ankle_screen := camera.unproject_position(_rig.get_joint("ankle_l").global_position)
	var right_ankle_screen := camera.unproject_position(_rig.get_joint("ankle_r").global_position)
	var full_body_visible := head_screen.y >= 0.0 and head_screen.y < viewport_height
	full_body_visible = full_body_visible and left_ankle_screen.y >= 0.0 and left_ankle_screen.y < viewport_height
	full_body_visible = full_body_visible and right_ankle_screen.y >= 0.0 and right_ankle_screen.y < viewport_height
	_check(full_body_visible,
		"19f3. Cabeça e pés permanecem no enquadramento durante corrida")

	Input.action_release("sprint")
	await physics_frame
	var returning_distance := arm.spring_length
	_check(returning_distance < _profiles.run.distance,
		"19g. Ao parar a corrida, a câmera começa a aproximar gradualmente")
	await _settle(80)
	_check(_near(arm.spring_length, _profiles.walk.distance, 0.1),
		"19h. Câmera retorna ao enquadramento próximo (%.2f m)" % arm.spring_length)
	Input.action_release("move_forward")

	_player.request_jump()
	await _settle(4)
	_check(arm.spring_length > _profiles.walk.distance,
		"19i. Salto amplia temporariamente o enquadramento")
	var jump_subject_x := _camera_subject_ratio(camera)
	_check(jump_subject_x > 0.35 and jump_subject_x < 0.45,
		"19i1. Salto inicia deslocamento suave (%.2f)" % jump_subject_x)
	await _settle(45)
	_check(_near(_camera_subject_ratio(camera), 0.45, 0.03),
		"19i2. Salto mantém o perfil de corrida (5% à esquerda)")
	_check(arm.spring_length < _profiles.run.distance + 0.05,
		"19i2b. Salto não afasta mais que a corrida")
	await _settle(80)
	_check(_near(_camera_subject_ratio(camera), 0.35, 0.03),
		"19i3. Após aterrissar, restaura o perfil deslocado")

	var arena := _arena.get_node("Arena")
	var obstacle_front: Vector3 = arena.get_landmark("medium_obstacle_front")
	await _place(obstacle_front)
	_player.request_traversal()
	await _settle(6)
	_check(_player.is_traversing() and arm.spring_length > _profiles.walk.distance,
		"19j. Parkour amplia temporariamente o enquadramento")
	await _settle(80)

	await _place(Vector3(0, 0.1, 11))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _settle(12)
	_check(arm.spring_length < _profiles.run.distance - 0.5,
		"19k. Parede limita a distância da câmera")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(80)
	_check(_near(arm.spring_length, _profiles.walk.distance, 0.1),
		"19l. Câmera recupera a distância quando o obstáculo libera")


func _test_camera_profiles() -> void:
	var arm := _player.get_node("SpringArm") as SpringArm3D
	var camera := _player.get_node("SpringArm/Camera3D") as Camera3D
	await _place(Vector3(0, 0.1, 0))
	_player.set_water_source(TestCameraWaterSource.new())
	await _settle(30)
	_check(_player.is_swimming(), "19m. Estado parado na água é reconhecido")
	_check(_near(_camera_subject_ratio(camera), 0.35, 0.03),
		"19m1. Parado na água mantém o perfil deslocado")

	Input.action_press("move_forward")
	await _settle(30)
	_check(_near(_camera_subject_ratio(camera), 0.45, 0.03),
		"19m2. Natação lenta em movimento usa 5% à esquerda")

	Input.action_press("sprint")
	await _settle(60)
	_check(str(_player.get_debug_info().get("mode", "")) == "swim_fast",
		"19m3. Natação rápida é identificada")
	var surface_swim_ratio := _camera_subject_ratio(camera)
	_check(_near(surface_swim_ratio, 0.45, 0.03),
		"19m4. Natação rápida na superfície usa 5%% à esquerda (ratio=%.2f)" % surface_swim_ratio)

	Input.action_press("crouch")
	await _settle(30)
	_check(_near(_camera_subject_ratio(camera), 0.45, 0.03),
		"19m5. Natação submersa em movimento usa 5% à esquerda")
	Input.action_release("crouch")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(45)
	_check(_near(_camera_subject_ratio(camera), 0.35, 0.03),
		"19m6. Ao reduzir a natação, retorna suavemente ao perfil deslocado")
	_player.set_water_source(null)

	await _place(Vector3(0, 0.1, 0))
	var walk_distance := arm.spring_length
	var walk_height := arm.position.y
	_player.set_camera_vehicle_mode(true)
	await physics_frame
	var entering_ratio := _camera_subject_ratio(camera)
	_check(entering_ratio > 0.35 and entering_ratio < 0.5,
		"19m7. Entrada em veículo inicia transição gradual para o centro")
	await _settle(60)
	_check(_near(_camera_subject_ratio(camera), 0.5, 0.01),
		"19m8. Veículo parado usa o perfil centralizado")
	_check(_near(arm.spring_length, walk_distance, 0.05),
		"19m9. Trocar perfil horizontal não altera a distância")
	_check(_near(arm.position.y, walk_height, 0.05),
		"19m9b. Trocar perfil horizontal não altera a altura")

	_player.set_camera_vehicle_mode(false)
	await physics_frame
	var exiting_ratio := _camera_subject_ratio(camera)
	_check(exiting_ratio > 0.35 and exiting_ratio < 0.5,
		"19m10. Saída do veículo inicia retorno gradual")
	await _settle(60)
	_check(_near(_camera_subject_ratio(camera), 0.35, 0.01),
		"19m11. Saída do veículo restaura o perfil deslocado")


func _camera_subject_ratio(camera: Camera3D) -> float:
	var arm := _player.get_node("SpringArm") as SpringArm3D
	var focus := _player.global_position + Vector3.UP * arm.position.y
	return camera.unproject_position(focus).x / camera.get_viewport().get_visible_rect().size.x


func _test_camera_profile_direction_independence() -> void:
	var arm := _player.get_node("SpringArm") as SpringArm3D
	var camera := _player.get_node("SpringArm/Camera3D") as Camera3D
	var visual := _player.get_node("Visual") as Node3D
	var headings := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	await _place(Vector3(0, 0.1, 0))
	_player.set_water_source(null)
	_player.set_camera_vehicle_mode(false)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _settle(45)

	for i in headings.size():
		var centered_yaw := TAU * float(i) / float(headings.size())
		arm.rotation.y = centered_yaw
		visual.rotation.y = centered_yaw
		await _settle(2)
		_check(_near(_camera_subject_ratio(camera), 0.35, 0.03),
			"19n. Perfil deslocado parado em %s (%.2f)" % [headings[i], _camera_subject_ratio(camera)])
		Input.action_press("move_forward")
		await _settle(12)
		_check(_near(_camera_subject_ratio(camera), 0.35, 0.03),
			"19n. Perfil deslocado caminhando em %s (%.2f)" % [headings[i], _camera_subject_ratio(camera)])
		Input.action_release("move_forward")
		await _settle(20)

	_player.set_camera_vehicle_mode(true)
	await _settle(60)
	for i in headings.size():
		var yaw := TAU * float(i) / float(headings.size())
		arm.rotation.y = yaw
		visual.rotation.y = yaw
		await _settle(2)
		_check(_near(_camera_subject_ratio(camera), 0.5, 0.03),
			"19o. Perfil centralizado parado em %s (%.2f)" % [headings[i], _camera_subject_ratio(camera)])
		Input.action_press("move_forward")
		await _settle(12)
		_check(_near(_camera_subject_ratio(camera), 0.5, 0.03),
			"19o. Perfil centralizado caminhando em %s (%.2f)" % [headings[i], _camera_subject_ratio(camera)])
		Input.action_release("move_forward")
		await _settle(20)

	_player.set_camera_vehicle_mode(false)
	await _settle(45)


## Critérios de aceitação da revisão de câmera (8 itens do prompt).
## 1-2 andar/correr em 8 direções · 3 alternar walk↔run · 4 pular no chão e sobre
## obstáculo · 5 entrar/sair de veículo · 6-7 água parado/nadando · 8 girar por perfil.
func _test_camera_acceptance() -> void:
	var arm := _player.get_node("SpringArm") as SpringArm3D
	var camera := _player.get_node("SpringArm/Camera3D") as Camera3D
	var visual := _player.get_node("Visual") as Node3D
	var headings := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	await _place(Vector3(0, 0.1, 0))
	_player.set_water_source(null)
	_player.set_camera_vehicle_mode(false)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _settle(45)

	# 1-2. Andar e correr em todas as direções: perfil constante (sem depender
	# do eixo global nem da direção absoluta do personagem).
	var walk_ok := true
	var run_ok := true
	for i in headings.size():
		var yaw := TAU * float(i) / float(headings.size())
		arm.rotation.y = yaw
		visual.rotation.y = yaw
		Input.action_press("move_forward")
		await _settle(20)
		if not _near(_camera_subject_ratio(camera), 0.35, 0.03):
			walk_ok = false
		Input.action_press("sprint")
		await _settle(70)
		if not _near(_camera_subject_ratio(camera), 0.45, 0.03):
			run_ok = false
		Input.action_release("sprint")
		Input.action_release("move_forward")
		await _settle(60)
	_check(walk_ok, "21a. Andar em 8 direções mantém 15% à esquerda")
	_check(run_ok, "21b. Correr em 8 direções mantém 5% à esquerda")

	# 3. Alternar repetidamente entre caminhada e corrida sem saltos nem
	# oscilações: distância sempre entre walk e run.
	await _place(Vector3(0, 0.1, 0))
	arm.rotation.y = 0.0
	var transition_ok := true
	for i in 6:
		Input.action_press("move_forward")
		Input.action_press("sprint")
		for f in 20:
			await physics_frame
			if arm.spring_length > _profiles.run.distance + 0.05 or arm.spring_length < _profiles.walk.distance - 0.05:
				transition_ok = false
		Input.action_release("sprint")
		for f in 20:
			await physics_frame
			if arm.spring_length > _profiles.run.distance + 0.05 or arm.spring_length < _profiles.walk.distance - 0.05:
				transition_ok = false
	Input.action_release("move_forward")
	await _settle(60)
	_check(transition_ok,
		"21c. Alternar walk↔run mantém a distância entre os dois perfis (sem saltos)")

	# 4. Pular no chão e sobre obstáculo: corpo inteiro, mas nunca mais afastado
	# que a corrida (sem "jogar a câmera para longe").
	await _place(Vector3(0, 0.1, 0))
	_player.request_jump()
	await _settle(45)
	_check(_near(_camera_subject_ratio(camera), 0.45, 0.03),
		"21d. Pulo no chão usa 5% à esquerda")
	_check(arm.spring_length <= _profiles.run.distance + 0.05,
		"21d2. Pulo no chão não afasta mais que a corrida")
	await _settle(90)
	var arena := _arena.get_node("Arena")
	await _place(arena.get_landmark("medium_obstacle_front"))
	_player.request_traversal()
	await _settle(12)
	_check(arm.spring_length <= _profiles.run.distance + 0.05,
		"21d3. Pular sobre obstáculo não afasta mais que a corrida")
	await _settle(90)

	# 5. Entrar/sair de veículo: centro 0.50, sem alterar distância/altura.
	await _place(Vector3(0, 0.1, 0))
	var walk_distance := arm.spring_length
	var walk_height := arm.position.y
	_player.set_camera_vehicle_mode(true)
	await _settle(60)
	_check(_near(_camera_subject_ratio(camera), 0.5, 0.01),
		"21e. Veículo centraliza o personagem (0.50)")
	_check(_near(arm.spring_length, walk_distance, 0.05),
		"21e2. Veículo preserva a distância")
	_check(_near(arm.position.y, walk_height, 0.05),
		"21e3. Veículo preserva a altura")
	_player.set_camera_vehicle_mode(false)
	await _settle(60)
	_check(_near(_camera_subject_ratio(camera), 0.35, 0.01),
		"21e4. Sair do veículo restaura 15% à esquerda")

	# 6-7. Água parado (0.35) e nadando (0.45).
	await _place(Vector3(0, 0.1, 0))
	_player.set_water_source(TestCameraWaterSource.new())
	await _settle(40)
	_check(_near(_camera_subject_ratio(camera), 0.35, 0.03),
		"21f. Água parado mantém 15% à esquerda")
	Input.action_press("move_forward")
	await _settle(40)
	_check(_near(_camera_subject_ratio(camera), 0.45, 0.03),
		"21f2. Nadando usa 5% à esquerda")
	Input.action_release("move_forward")
	await _settle(40)
	_player.set_water_source(null)

	# 8. Girar o personagem com o perfil de corrida ativo: ratio constante.
	await _place(Vector3(0, 0.1, 0))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _settle(80)
	var run_spin_ok := true
	for i in headings.size():
		var yaw := TAU * float(i) / float(headings.size())
		arm.rotation.y = yaw
		await _settle(3)
		if not _near(_camera_subject_ratio(camera), 0.45, 0.04):
			run_spin_ok = false
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(60)
	_check(run_spin_ok, "21g. Girar com a corrida ativa mantém 5% à esquerda")


# ------------------------------------------- Subida automática (calçadas) ----

## Sobe uma calçada andando (sem pulo), preservando o avanço.
func _test_step_up_curb() -> void:
	var arena := _arena.get_node("Arena")
	for entry in [["curb_low_front", "curb_low", 0.15], ["curb_high_front", "curb_high", 0.28]]:
		var front: Vector3 = arena.get_landmark(entry[0])
		var top: Vector3 = arena.get_landmark(entry[1])
		var target_h: float = entry[2]
		await _place(front, Vector3(0, 0, -1))
		var start_y := _player.global_position.y
		Input.action_press("move_forward")
		var stepped := false
		var max_y := start_y
		for i in 120:
			await physics_frame
			if bool(_player.get_debug_info().get("stepping_up", false)):
				stepped = true
			max_y = maxf(max_y, _player.global_position.y)
			if _player.global_position.y >= top.y - 0.05 and i > 5:
				break
		Input.action_release("move_forward")
		await _settle(30)
		_check(stepped, "22. Subiu a calçada andando (%.2f m) sem pular" % target_h)
		_check(_player.global_position.y >= top.y - 0.06,
			"22b. Ficou SOBRE a calçada de %.2f m (y=%.2f)" % [target_h, _player.global_position.y])
		_check(_player.is_on_floor(), "22c. Permanece apoiado após a subida")
		# Não pode ter flutuado: o pico de altura não ultrapassa o topo + folga.
		_check(max_y <= top.y + 0.12, "22d. Não flutua acima do degrau (pico=%.2f)" % max_y)


## Sobe a calçada correndo.
func _test_step_up_running() -> void:
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("curb_high_front")
	var top: Vector3 = arena.get_landmark("curb_high")
	await _place(front, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var stepped := false
	for i in 140:
		await physics_frame
		if bool(_player.get_debug_info().get("stepping_up", false)):
			stepped = true
		if _player.global_position.y >= top.y - 0.05 and i > 8:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(25)
	_check(stepped, "23. Subiu a calçada correndo (sem pulo)")
	_check(_player.global_position.y >= top.y - 0.06, "23b. Terminou sobre a calçada correndo")


## A subida de calçada NÃO pode disparar parkour/escalada.
func _test_step_up_no_jump_animation() -> void:
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("curb_high_front")
	await _place(front, Vector3(0, 0, -1))
	# Confirma que o detector NÃO classifica a calçada como obstáculo de parkour.
	var info := _player.detect_obstacle()
	_check(not bool(info.get("can_traverse", true)),
		"24. Calçada não é obstáculo de parkour (motivo=%s)" % str(info.get("reason", "")))
	Input.action_press("move_forward")
	var traversed := false
	var jumped := false
	for i in 120:
		await physics_frame
		if _player.is_traversing():
			traversed = true
		var st := str(_player.get_debug_info().get("state", ""))
		if st == "Jump" or st == "Vault" or st == "Climb":
			jumped = true
		if _player.global_position.y >= arena.get_landmark("curb_high").y - 0.05 and i > 5:
			break
	Input.action_release("move_forward")
	await _settle(20)
	_check(not traversed, "24b. Subida de calçada não inicia parkour")
	_check(not jumped, "24c. Subida de calçada não usa estado de pulo/vault/climb")


## Descer a calçada (caminhando para fora) — deve cair/descer naturalmente.
func _test_step_down() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("curb_high")
	# Começa EM CIMA da calçada, olhando para +Z (para fora).
	await _place(Vector3(top.x, top.y + 0.05, top.z), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	for i in 120:
		await physics_frame
		if _player.global_position.y <= 0.1 and i > 8:
			break
	Input.action_release("move_forward")
	await _settle(30)
	_check(_player.global_position.y <= 0.12,
		"25. Desceu da calçada ao chão (y=%.2f)" % _player.global_position.y)
	_check(_player.is_on_floor(), "25b. Aterrissou no chão após descer")


# --------------------------------------------------------------- Escadas ----

## Sobe a escada inteira (6 degraus) andando e confirma progressão degrau a degrau.
func _test_stairs_ascend() -> void:
	var arena := _arena.get_node("Arena")
	var base: Vector3 = arena.get_landmark("stairs_base")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(base, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	var max_steps := 0
	var max_y := _player.global_position.y
	for i in 260:
		await physics_frame
		var info := _player.get_debug_info()
		max_steps = maxi(max_steps, int(info.get("steps_completed", 0)))
		max_y = maxf(max_y, _player.global_position.y)
		if _player.global_position.y >= top.y - 0.25 and i > 20:
			break
	Input.action_release("move_forward")
	await _settle(30)
	_check(max_steps >= 5, "26. Subiu a escada degrau por degrau (degraus=%d)" % max_steps)
	_check(_player.global_position.y >= top.y - 0.35,
		"26b. Alcançou o topo da escada (y=%.2f alvo~%.2f)" % [_player.global_position.y, top.y])
	_check(_player.is_on_floor(), "26c. Termina apoiado no patamar")


## Desce a escada a partir do patamar superior.
func _test_stairs_descend() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	for i in 220:
		await physics_frame
		if _player.global_position.y <= 0.15 and i > 10:
			break
	Input.action_release("move_forward")
	await _settle(30)
	_check(_player.global_position.y <= 0.2,
		"27. Desceu a escada até o chão (y=%.2f)" % _player.global_position.y)
	_check(_player.is_on_floor(), "27b. Aterrissou após descer a escada")


## Sobe a escada correndo.
func _test_stairs_fast() -> void:
	var arena := _arena.get_node("Arena")
	var base: Vector3 = arena.get_landmark("stairs_base")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(base, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var max_steps := 0
	for i in 240:
		await physics_frame
		max_steps = maxi(max_steps, int(_player.get_debug_info().get("steps_completed", 0)))
		if _player.global_position.y >= top.y - 0.25 and i > 15:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(30)
	_check(max_steps >= 5, "28. Subiu a escada correndo (degraus=%d)" % max_steps)
	_check(_player.global_position.y >= top.y - 0.35, "28b. Alcançou o topo correndo")


## Alternância estrita esquerda/direita a cada degrau.
func _test_leg_alternation() -> void:
	var arena := _arena.get_node("Arena")
	var base: Vector3 = arena.get_landmark("stairs_base")
	await _place(base, Vector3(0, 0, -1))
	# Escuta as subidas via debug: registra a perna a cada degrau concluído.
	Input.action_press("move_forward")
	var feet: Array[int] = []
	var last_completed := 0
	for i in 260:
		await physics_frame
		var info := _player.get_debug_info()
		var completed := int(info.get("steps_completed", 0))
		if completed > last_completed:
			feet.append(int(info.get("step_foot", -1)))
			last_completed = completed
		if completed >= 5:
			break
	Input.action_release("move_forward")
	await _settle(20)
	var alternating := feet.size() >= 4
	for k in range(1, feet.size()):
		if feet[k] == feet[k - 1]:
			alternating = false
	_check(alternating, "29. Pernas alternam a cada degrau (%s)" % str(feet))


## Sobe a escada mudando levemente de direção (não trava nem perde o passo).
func _test_stairs_direction_change() -> void:
	var arena := _arena.get_node("Arena")
	var base: Vector3 = arena.get_landmark("stairs_base")
	await _place(base, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	var max_steps := 0
	for i in 260:
		await physics_frame
		# Alterna um leve strafe para simular correção de direção na escada.
		if i % 40 < 20:
			Input.action_press("move_left")
		else:
			Input.action_release("move_left")
		max_steps = maxi(max_steps, int(_player.get_debug_info().get("steps_completed", 0)))
		if max_steps >= 4:
			break
	Input.action_release("move_left")
	Input.action_release("move_forward")
	await _settle(30)
	_check(max_steps >= 3, "30. Subiu degraus mesmo mudando de direção (degraus=%d)" % max_steps)


## Não fica preso numa quina (aproximação diagonal a uma calçada).
func _test_step_up_corner() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("curb_high")
	# Aproxima na diagonal, na direção da quina frontal da calçada.
	var approach := Vector3(top.x - 1.2, 0.1, top.z + 2.2)
	await _place(approach, Vector3(0.5, 0, -1).normalized())
	Input.action_press("move_forward")
	var stuck := true
	var start := _player.global_position
	for i in 160:
		await physics_frame
		if _player.global_position.y >= top.y - 0.06:
			stuck = false
			break
	Input.action_release("move_forward")
	await _settle(20)
	_check(not stuck, "31. Transpõe a quina da calçada sem ficar preso")


## Obstáculo de 0,50 m (> step_height) NÃO deve ser subido andando.
func _test_medium_ledge_requires_parkour() -> void:
	var arena := _arena.get_node("Arena")
	var front: Vector3 = arena.get_landmark("ledge_medium_front")
	var top: Vector3 = arena.get_landmark("ledge_medium")
	await _place(front, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	var climbed := false
	for i in 120:
		await physics_frame
		if _player.global_position.y >= top.y - 0.05:
			climbed = true
			break
	Input.action_release("move_forward")
	await _settle(20)
	_check(not climbed, "32. Obstáculo de 0,50 m NÃO sobe andando (exige parkour)")
	# Mas o detector deve reconhecê-lo como obstáculo transponível.
	var info := _player.detect_obstacle()
	_check(bool(info.get("can_traverse", false)),
		"32b. Obstáculo de 0,50 m é reconhecido pelo parkour (kind=%s)" % str(info.get("kind", "")))


## Desce a escada correndo (progressão degrau a degrau, sem queda livre).
func _test_stairs_descend_running() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var max_desc := 0
	for i in 260:
		await physics_frame
		var info := _player.get_debug_info()
		max_desc = maxi(max_desc, int(info.get("steps_descended", 0)))
		if _player.global_position.y <= 0.12 and i > 10:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(25)
	_check(max_desc >= 4, "33. Desceu a escada correndo degrau a degrau (degraus=%d)" % max_desc)
	_check(_player.global_position.y <= 0.2, "33b. Chegou ao chão correndo (y=%.2f)" % _player.global_position.y)
	_check(_player.is_on_floor(), "33c. Termina apoiado após descer correndo")


## Desce a escada em sprint (Shift mantido), sem virar caminhada.
func _test_stairs_descend_sprint() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var max_desc := 0
	var min_run_speed := 999.0
	for i in 260:
		await physics_frame
		var info := _player.get_debug_info()
		max_desc = maxi(max_desc, int(info.get("steps_descended", 0)))
		# Só mede depois de já ter iniciado a descida (evita a rampa inicial
		# de aceleração a partir do repouso).
		if int(info.get("steps_descended", 0)) >= 1 and _player.current_speed() > 0.2:
			min_run_speed = minf(min_run_speed, _player.current_speed())
		if _player.global_position.y <= 0.12 and i > 10:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(25)
	_check(max_desc >= 4, "34. Desceu a escada em sprint (degraus=%d)" % max_desc)
	_check(min_run_speed > _config.speed_walk_normal * 1.3,
		"34b. Sprint não vira caminhada na descida (mín=%.2f m/s)" % min_run_speed)


## Alternância de pernas na DESCIDA (mesma regra da subida).
func _test_descend_leg_alternation() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	var feet: Array[int] = []
	var last_desc := 0
	for i in 300:
		await physics_frame
		var info := _player.get_debug_info()
		var desc := int(info.get("steps_descended", 0))
		if desc > last_desc:
			feet.append(int(info.get("step_foot", -1)))
			last_desc = desc
		if desc >= 4:
			break
	Input.action_release("move_forward")
	await _settle(20)
	var alternating := feet.size() >= 3
	for k in range(1, feet.size()):
		if feet[k] == feet[k - 1]:
			alternating = false
	_check(alternating, "35. Pernas alternam a cada degrau na DESCIDA (%s)" % str(feet))


## Descida progride UM degrau por vez (não despenca vários de uma vez).
func _test_descend_one_step_at_a_time() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	var step_rise := 0.20  # escada principal da arena
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	var max_single_drop := 0.0
	var prev_y := _player.global_position.y
	var max_desc := 0
	for i in 260:
		await physics_frame
		var y := _player.global_position.y
		if y > 0.1:
			max_single_drop = maxf(max_single_drop, prev_y - y)
		prev_y = y
		max_desc = maxi(max_desc, int(_player.get_debug_info().get("steps_descended", 0)))
		if y <= 0.12 and i > 10:
			break
	Input.action_release("move_forward")
	await _settle(20)
	_check(max_single_drop < step_rise * 1.8,
		"36. Descida é um degrau por vez (maior queda/frame=%.3f m)" % max_single_drop)
	_check(max_desc >= 4, "36b. Contou degraus descidos individualmente (%d)" % max_desc)


## Sobe a escada correndo e permanece em estado Run (não troca p/ caminhada).
func _test_stairs_ascend_running_keeps_run_state() -> void:
	var arena := _arena.get_node("Arena")
	var base: Vector3 = arena.get_landmark("stairs_base")
	await _place(base, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var saw_run_on_stairs := false
	var saw_walk_on_stairs := false
	for i in 240:
		await physics_frame
		var info := _player.get_debug_info()
		var y := _player.global_position.y
		if y > 0.15:
			var st := str(info.get("state", ""))
			if st == "Run":
				saw_run_on_stairs = true
			if st == "Walk":
				saw_walk_on_stairs = true
		if y >= arena.get_landmark("stairs_top").y - 0.25 and i > 15:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(25)
	_check(saw_run_on_stairs, "37. Subida correndo mantém estado Run")
	_check(not saw_walk_on_stairs, "37b. Não troca para Walk ao subir correndo")


## Retenção de velocidade ao subir escada correndo (≈95%).
func _test_stairs_speed_retention() -> void:
	var arena := _arena.get_node("Arena")
	await _place(Vector3(0, 0.1, 11), Vector3(0, 0, -1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _settle(45)
	var flat := _player.current_speed()
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(20)
	var base: Vector3 = arena.get_landmark("stairs_base")
	await _place(base, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var sum := 0.0
	var n := 0
	for i in 240:
		await physics_frame
		var info := _player.get_debug_info()
		if bool(info.get("stepping_up", false)):
			sum += _player.current_speed()
			n += 1
		if _player.global_position.y >= arena.get_landmark("stairs_top").y - 0.25 and i > 15:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(20)
	var avg := sum / maxf(1.0, n)
	var retention := avg / maxf(0.01, flat)
	_check(retention >= 0.88,
		"38. Corrida mantém ≥88%% da velocidade na escada (%.0f%%)" % (retention * 100.0))
	_check(retention <= 1.05,
		"38b. Não ultrapassa a velocidade de corrida (%.0f%%)" % (retention * 100.0))


## Sobe e desce a calçada longa CORRENDO sem parar nem desacelerar demais.
func _test_sidewalk_running_ascent_descent() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("sidewalk")
	var front: Vector3 = arena.get_landmark("sidewalk_front")
	await _place(front, Vector3(0, 0, -1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var stepped_up := false
	var min_speed_up := 999.0
	for i in 160:
		await physics_frame
		var info := _player.get_debug_info()
		if bool(info.get("stepping_up", false)):
			stepped_up = true
			min_speed_up = minf(min_speed_up, _player.current_speed())
		if _player.global_position.y >= top.y - 0.05 and i > 8:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(20)
	_check(stepped_up, "39. Subiu a calçada correndo")
	_check(_player.global_position.y >= top.y - 0.06, "39b. Ficou sobre a calçada correndo")
	_check(min_speed_up > _config.speed_walk_normal * 1.3,
		"39c. Corrida não desacelera na subida da calçada (mín=%.2f)" % min_speed_up)

	await _place(Vector3(top.x, top.y + 0.05, top.z), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var stepped_down := false
	var min_speed_down := 999.0
	for i in 160:
		await physics_frame
		var info := _player.get_debug_info()
		if bool(info.get("stepping_down", false)):
			stepped_down = true
			min_speed_down = minf(min_speed_down, _player.current_speed())
		if _player.global_position.y <= 0.12 and i > 10:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(20)
	_check(stepped_down, "39d. Desceu a calçada correndo (assistido)")
	_check(_player.global_position.y <= 0.12, "39e. Chegou ao chão da calçada")
	_check(min_speed_down > _config.speed_walk_normal * 1.3,
		"39f. Corrida não desacelera na descida da calçada (mín=%.2f)" % min_speed_down)


## A direção horizontal é preservada durante a transposição (sem desvio).
func _test_descend_preserves_direction() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	var start_x := _player.global_position.x
	Input.action_press("move_forward")
	var max_dx := 0.0
	for i in 200:
		await physics_frame
		max_dx = maxf(max_dx, absf(_player.global_position.x - start_x))
		if _player.global_position.y <= 0.12 and i > 10:
			break
	Input.action_release("move_forward")
	await _settle(20)
	_check(max_dx < 0.15, "40. Direção preservada na descida (desvio lateral=%.3f m)" % max_dx)


## Não há travamento/pausa longa entre degraus consecutivos na descida.
func _test_no_stall_between_steps() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	var min_speed := 999.0
	var stalled_frames := 0
	for i in 220:
		await physics_frame
		var y := _player.global_position.y
		if y > 0.12:
			var s := _player.current_speed()
			min_speed = minf(min_speed, s)
			if s < 0.3:
				stalled_frames += 1
		if y <= 0.12 and i > 10:
			break
	Input.action_release("move_forward")
	await _settle(20)
	_check(stalled_frames <= 2,
		"41. Sem travamento entre degraus (frames parados=%d, mín=%.2f)" % [stalled_frames, min_speed])


## Ao voltar ao plano, a velocidade retorna suavemente ao valor normal.
func _test_speed_restores_on_flat() -> void:
	var arena := _arena.get_node("Arena")
	var top: Vector3 = arena.get_landmark("stairs_top")
	await _place(Vector3(top.x, top.y + 0.05, top.z + 0.6), Vector3(0, 0, 1))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 220:
		await physics_frame
		if _player.global_position.y <= 0.12 and i > 10:
			break
	await _settle(50)
	var flat_speed := _player.current_speed()
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _settle(20)
	_check(_near(flat_speed, _config.speed_run_normal, 0.4),
		"42. Velocidade normal restaurada no plano (%.2f m/s)" % flat_speed)


func _test_debug_interface() -> void:
	var d := _player.get_debug_info()
	var keys := ["speed", "mode", "state", "stamina", "conditioning", "crouch", "stealth", "running", "exhausted", "on_floor", "noise", "traversing"]
	var missing: Array = []
	for k in keys:
		if not d.has(k):
			missing.append(k)
	_check(missing.is_empty(), "20. HUD tem todos os campos (faltando: %s)" % str(missing))
	# A velocidade reportada corresponde à velocidade real.
	await _place(Vector3(0, 0.1, 11))
	await _hold("move_forward", 40)
	var reported := float(_player.get_debug_info().get("speed", -1.0))
	var real := _player.current_speed()
	_check(_near(reported, real, 0.05), "20b. Velocidade da HUD = real (%.2f vs %.2f)" % [reported, real])
