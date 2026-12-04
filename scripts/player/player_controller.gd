extends CharacterBody3D
class_name PlayerController
## Controlador principal do jogador (terceira pessoa).
##
## Responsabilidades:
##  - ler input e traduzir em intenção de movimentação;
##  - aplicar aceleração/desaceleração e rotação gradual;
##  - gerenciar postura (em pé/agachado) e colisão;
##  - pulo com coyote time e buffer, sem pulo infinito;
##  - delegar resistência, condicionamento, ruído, detecção de obstáculos
##    e transposição aos componentes especializados;
##  - delegar representação visual ao PlayerAnimationController.
##
## A lógica de animação NÃO mora aqui. Nenhuma velocidade fica hardcoded:
## tudo vem de `config` (MovementConfig).

signal movement_state_changed(state_name: String)
signal speed_changed(speed: float)
signal stamina_changed(current: float, maximum: float)
signal conditioning_changed(value: float)
signal exhaustion_changed(exhausted: bool)
signal noise_emitted(intensity: int, position: Vector3, kind: String)
signal traversal_available(available: bool, kind: String)
signal traversal_started(kind: String)
signal traversal_finished(kind: String)
signal traversal_blocked(reason: String)
signal landed(impact_speed: float, hard: bool)

@export_group("Configuração")
## Configuração central. Se vazio, cria uma com os valores padrão.
@export var config: MovementConfig

@export_group("Câmera")
@export var mouse_sensitivity_deg: float = 0.16
@export var pitch_min: float = -70.0
@export var pitch_max: float = 55.0
## Direção horizontal inicial da câmera/personagem (graus). 0 = olhando para
## -Z. Usado para nascer de frente para o mar no mapa urbano.
@export var initial_yaw_deg: float = 0.0

@export_group("Depuração")
## Mostra aviso de transposição disponível (usado pela HUD).
@export var enable_debug: bool = true

@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _spring_arm: SpringArm3D = $SpringArm
@onready var _camera: Camera3D = $SpringArm/Camera3D
@onready var _visual: Node3D = $Visual

@onready var _state: MovementStateMachine = $MovementStateMachine
@onready var _stamina: StaminaComponent = $StaminaComponent
@onready var _conditioning: ConditioningComponent = $ConditioningComponent
@onready var _detector: ObstacleDetector = $ObstacleDetector
@onready var _traversal: TraversalController = $TraversalController
@onready var _step_climber: StepClimber = $StepClimber
@onready var _noise: MovementNoise = $MovementNoise
@onready var _anim: PlayerAnimationController = $AnimationController
@onready var _camera_director: CameraDirector = $CameraDirector

var _shape: CapsuleShape3D
var _pitch_deg: float = -8.0
var _mouse_captured: bool = true

var _crouch_blend: float = 0.0
var _camera_in_vehicle: bool = false
var _camera_aim_mode: bool = false
var _crouch_wanted: bool = false
var _stealth: bool = false
var _run_intensity: int = 1  # 0=leve, 1=normal, 2=intensa
var _mode_name: String = "walk_normal"
var _noise_kind: String = "walk"

var _coyote: float = 0.0
var _jump_buffer: float = 0.0
var _land_recovery: float = 0.0
var _prev_vertical: float = 0.0
var _was_on_floor: bool = true

var _current_speed: float = 0.0
var _exhausted: bool = false
var _traversal_hint_kind: String = ""
var _step_distance: float = 0.0
var _hint_timer: float = 0.0
var _was_running: bool = false
var _intended_horizontal: Vector3 = Vector3.ZERO
## Velocidade-alvo da marcha atual (direção do input × velocidade configurada).
## Usada pelo StepClimber para preservar a velocidade SEM encolher a cada degrau
## (se usasse a velocidade atual, o fator de retenção se acumularia degrau a
## degrau, transformando a corrida em caminhada).
var _target_march_velocity: Vector3 = Vector3.ZERO
var _force_crouch_latch: bool = false

# --- Natação ---
## Fonte de profundidade da água (CityMapData). Injetada pelo mundo.
var water_source: Object = null
var _swimming: bool = false
var _water_depth: float = 0.0
var _wade_depth: float = 0.0


func _ready() -> void:
	if config == null:
		config = MovementConfig.default()

	_shape = _collision.shape.duplicate() as CapsuleShape3D
	_collision.shape = _shape
	_shape.height = config.stand_height
	_collision.position.y = config.stand_height * 0.5

	floor_max_angle = deg_to_rad(config.floor_max_angle_deg)
	floor_snap_length = 0.35
	floor_constant_speed = true

	_detector.setup(self, _collision, config)
	_traversal.setup(self, config)
	_step_climber.setup(self, _collision, config)
	_noise.setup(config)

	_stamina.set_max(config.base_stamina + _conditioning.stamina_max_bonus())
	_stamina.stamina_changed.connect(_on_stamina_changed)
	_stamina.exhausted.connect(_on_exhausted)
	_stamina.recovered.connect(_on_recovered)
	_conditioning.conditioning_changed.connect(_on_conditioning_changed)
	_traversal.traversal_finished.connect(_on_traversal_finished)
	_traversal.traversal_cancelled.connect(_on_traversal_cancelled)

	_pitch_deg = clampf(_pitch_deg, pitch_min, pitch_max)
	_spring_arm.rotation.x = deg_to_rad(_pitch_deg)
	_spring_arm.rotation.y = deg_to_rad(initial_yaw_deg)
	_visual.rotation.y = _spring_arm.rotation.y
	_camera_director.setup(self, _spring_arm, _camera, config)
	_capture_mouse(true)
	_state.change(MovementStateMachine.State.IDLE)


# ---------------------------------------------------------------- Input ----

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# Enquanto o mapa está aberto, o ui_cancel fecha o mapa (tratado na HUD).
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		_capture_mouse(false)
		get_viewport().set_input_as_handled()
		return

	if not _mouse_captured:
		if event is InputEventMouseButton and event.pressed:
			_capture_mouse(true)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		# O estado de captura é autoritativo via _mouse_captured (a HUD é a
		# única dona de Input.mouse_mode). Não re-lemos o modo global aqui.
		var motion := event as InputEventMouseMotion
		_spring_arm.rotation.y -= deg_to_rad(motion.relative.x * mouse_sensitivity_deg)
		_pitch_deg = clampf(_pitch_deg - motion.relative.y * mouse_sensitivity_deg, pitch_min, pitch_max)
		_spring_arm.rotation.x = deg_to_rad(_pitch_deg)
		return

	if event.is_action_pressed("stealth"):
		# Alt alterna o modo furtivo (independente da postura).
		_stealth = not _stealth
		get_viewport().set_input_as_handled()
		return

	# Pendurado numa cerca/borda alta: "Espaço" executa o parkour de transposição;
	# "Ctrl"/"S" solta.
	if _traversal.is_hanging():
		if event.is_action_pressed("crouch") or event.is_action_pressed("move_back"):
			_traversal.request_drop()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("jump"):
			_traversal.request_climb()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("jump"):
		# Espaço é contextual: transpor se houver obstáculo válido; senão pular.
		_parkour_or_jump()
		get_viewport().set_input_as_handled()
		return


# ------------------------------------------------------------- Física ------

func _physics_process(delta: float) -> void:
	_step_climber.update_timers(delta)
	if _traversal.active:
		if _traversal.is_hanging():
			# Pendurado: "Ctrl"/"S" solta (o parkour é disparado por "Espaço").
			if Input.is_action_pressed("crouch") or Input.is_action_pressed("move_back"):
				_traversal.request_drop()
				_update_animation(delta)
				return
		_traversal.tick(delta)
		_update_camera_framing(delta)
		_update_animation(delta)
		return

	# Subida automática de degrau em andamento: ela conduz o corpo. Não roda
	# gravidade nem move_and_slide (evita atravessar a geometria e preserva a
	# velocidade horizontal).
	if _step_climber.is_active():
		_step_climber.tick(delta)
		_was_on_floor = true
		_prev_vertical = 0.0
		_current_speed = Vector2(velocity.x, velocity.z).length()
		_update_stamina_and_conditioning(delta)
		_update_noise(delta)
		_update_state()
		_update_camera_framing(delta)
		_update_animation(delta)
		return

	_read_posture_input()
	_update_posture(delta)
	_update_water(delta)
	if _swimming:
		_update_swim(delta)
		_update_stamina_and_conditioning(delta)
		_update_noise(delta)
		_update_state()
		_update_camera_framing(delta)
		_update_animation(delta)
		return
	_update_vertical(delta)
	_update_horizontal(delta)
	_try_step_up()
	_update_landing()
	_update_stamina_and_conditioning(delta)
	_update_noise(delta)
	_update_traversal_hint()
	_update_state()
	_update_camera_framing(delta)
	_update_animation(delta)


## Amostra a água e decide entre vadear e nadar.
func _update_water(_delta: float) -> void:
	_water_depth = water_depth()
	# "superfície" da água = nível da rua (y=0). Profundidade relativa ao corpo.
	var submersion := _water_depth
	_wade_depth = clampf(submersion, 0.0, config.wade_max_depth)
	_swimming = submersion >= config.swim_depth_threshold and not _traversal.active


## Física de natação: flutuação, deslocamento horizontal e vertical.
func _update_swim(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input_dir.x, 0.0, input_dir.y).rotated(Vector3.UP, _spring_arm.rotation.y)
	if direction.length_squared() > 1.0:
		direction = direction.normalized()

	var fast := _pressed("sprint") and _stamina.current > 0.0
	var speed := config.swim_speed_fast if fast else config.swim_speed
	if not fast and _stealth:
		speed *= 0.6
	_noise_kind = "swim"
	_mode_name = "swim_fast" if fast else "swim"

	# Alvo vertical: flutua até a superfície (cabeça fora d'água).
	# y alvo = -(profundidade) + altura de flutuação.
	var surface_y := -maxf(0.0, _water_depth - 1.45)
	var vy := 0.0
	if _water_depth > 0.0:
		vy = clampf((surface_y - global_position.y) * config.swim_buoyancy,
			-config.swim_vertical_speed, config.swim_vertical_speed)
	# Ctrl afunda, Espaço sobe (mergulho).
	if _pressed("crouch"):
		vy = -config.swim_vertical_speed
	elif Input.is_action_pressed("jump"):
		vy = config.swim_vertical_speed

	velocity.y = vy
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * speed, config.acceleration * 0.6 * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_intended_horizontal = horizontal
	_current_speed = horizontal.length()

	move_and_slide()

	# Rotação do visual para a direção de natação.
	if direction.length_squared() > 0.0001 and _current_speed > 0.05:
		var target_yaw := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw,
			clampf(config.turn_speed * delta, 0.0, 1.0))

	# Nadar cansa; correr na água cansa mais.
	var drain := config.stamina_drain_swim * (1.6 if fast else 1.0)
	_stamina.consume(drain * delta)
	_conditioning.add_activity(delta, 0.8)
	speed_changed.emit(_current_speed)


func _read_posture_input() -> void:
	# Ctrl segurado = agachado. Soltar tenta levantar (respeitando teto).
	_crouch_wanted = _pressed("crouch") or _force_crouch_latch
	# Furtividade é um estado alternado por Alt (não depende da postura).


func _update_posture(delta: float) -> void:
	var target := 1.0 if _crouch_wanted else 0.0
	if target < _crouch_blend:
		# Tentando levantar: bloqueia se houver teto.
		if _ceiling_blocks_standing():
			target = 1.0
	_crouch_blend = move_toward(_crouch_blend, target, config.crouch_transition_speed * delta)

	var h := lerpf(config.stand_height, config.crouch_height, _crouch_blend)
	if not is_equal_approx(_shape.height, h):
		_shape.height = h
		_collision.position.y = h * 0.5


func _update_vertical(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = config.coyote_time
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_coyote = maxf(0.0, _coyote - delta)
		velocity.y -= config.gravity * delta

	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if _jump_buffer > 0.0 and _coyote > 0.0 and _land_recovery <= 0.0:
		_do_jump()


func _do_jump() -> void:
	var jump_velocity := sqrt(2.0 * config.gravity * config.jump_height)
	velocity.y = jump_velocity
	_jump_buffer = 0.0
	_coyote = 0.0
	_stamina.consume(config.stamina_cost_jump)
	_conditioning.add_activity(0.15, 0.6)
	_state.change(MovementStateMachine.State.JUMP)



func _update_horizontal(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input_dir.x, 0.0, input_dir.y).rotated(Vector3.UP, _spring_arm.rotation.y)
	if direction.length_squared() > 1.0:
		direction = direction.normalized()

	var target_speed := _select_speed()
	var has_input := direction.length_squared() > 0.0001
	var target_velocity := direction * target_speed
	_target_march_velocity = target_velocity

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var accel := config.acceleration if has_input else config.deceleration
	if not is_on_floor():
		accel *= config.air_control
	if _land_recovery > 0.0:
		accel *= 0.5
		_land_recovery = maxf(0.0, _land_recovery - delta)

	horizontal = horizontal.move_toward(target_velocity, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_intended_horizontal = horizontal

	# Descida automática de degrau: precisa ser detectada ANTES de
	# `move_and_slide`, pois o floor snapping (0,35 m) baixaria o corpo um degrau
	# inteiro de uma vez. Se a descida começar, ela conduz o corpo nos próximos
	# frames e preserva a velocidade — não chamamos move_and_slide neste frame.
	if _try_step_down():
		_current_speed = horizontal.length()
		speed_changed.emit(_current_speed)
		return

	var before := global_position
	move_and_slide()
	var actual := Vector2(global_position.x - before.x, global_position.z - before.z)
	_current_speed = horizontal.length()
	_step_distance = actual.length()

	# PRESERVAÇÃO DE VELOCIDADE: se o avanço foi barrado por uma face de degrau
	# (calçada/escada), `move_and_slide` zera a componente de velocidade contra a
	# parede. Sem isso, no frame seguinte a aceleração recomeçaria do zero — o
	# personagem "trocar de corrida para caminhada" ou travar a cada degrau.
	# Restauramos a velocidade horizontal INTENCIONADA para que a corrida/sprint
	# continue enquanto o StepClimber resolve a transposição no mesmo/next frame.
	if not _step_climber.is_active() and _blocked_by_step_face(horizontal):
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	# Rotação gradual do visual para a direção do deslocamento.
	if has_input and _current_speed > 0.05:
		var target_yaw := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, clampf(config.turn_speed * delta, 0.0, 1.0))

	speed_changed.emit(_current_speed)


## Escolhe a velocidade-alvo conforme postura, furtividade e corrida.
func _select_speed() -> float:
	var c := config
	var crouched := _crouch_blend > 0.5

	# Corrida (Shift) só em pé e fora do modo furtivo.
	if _pressed("sprint") and not crouched and not _stealth and _can_run():
		_noise_kind = "run"
		_mode_name = "run"
		return c.speed_run_normal * _conditioning.run_speed_multiplier()

	if crouched:
		# Agachado: furtivo é mais lento que o deslocamento agachado normal.
		if _stealth:
			_noise_kind = "stealth"
			_mode_name = "stealth_crouch"
			return c.speed_stealth_crouch
		_noise_kind = "crouch"
		_mode_name = "crouch"
		return c.speed_crouch

	if _stealth:
		_noise_kind = "stealth"
		_mode_name = "stealth"
		return c.speed_stealth

	_noise_kind = "walk"
	_mode_name = "walk_normal"
	return c.speed_walk_normal


func _can_run() -> bool:
	# Sem resistência nunca corre. Uma vez correndo, continua até esgotar
	# (permite exaustão real e corrida com duração limitada, nunca infinita).
	if _stamina.current <= 0.0 or _stamina.is_exhausted():
		return false
	return true


## Tenta subir automaticamente um degrau baixo quando o avanço é bloqueado.
## A validação geométrica e a execução suave ficam no StepClimber; aqui só se
## decide QUANDO consultar (barato: só quando há colisão com uma face vertical).
func _try_step_up() -> void:
	if not is_on_floor() or _step_climber.is_active():
		return
	if _crouch_blend > 0.5:
		return
	var horiz := _intended_horizontal
	if horiz.length() < 0.15:
		return
	if not _blocked_by_step_face(horiz):
		return
	# Passa a velocidade-ALVO da marcha (não a velocidade já degradada pela
	# colisão) para o StepClimber preservar o ritmo sem encolher degrau a degrau.
	if _step_climber.try_start(horiz.normalized(), _target_march_velocity, _left_leg_forward(), _step_retention()):
		_state.change(MovementStateMachine.State.STEP_UP)


## Tenta descer automaticamente um degrau baixo (escada/calçada) com progressão
## controlada. Só consulta quando há intenção de movimento horizontal e o corpo
## está apoiado — a geometria e a execução ficam no StepClimber.
## Retorna true se uma descida começou neste frame.
func _try_step_down() -> bool:
	if not is_on_floor() or _step_climber.is_active():
		return false
	if _crouch_blend > 0.5:
		return false
	var horiz := _intended_horizontal
	if horiz.length() < 0.15:
		return false
	# Não descer quando há um degrau SUBINDO à frente (a subida tem prioridade;
	# evita a descida "brigar" com a escada durante a subida).
	if _blocked_by_step_face(horiz):
		return false
	if _step_climber.try_start_descend(horiz.normalized(), _target_march_velocity, _left_leg_forward(), _step_retention()):
		_state.change(MovementStateMachine.State.STEP_UP)
		return true
	return false


## Fator de retenção de velocidade durante a transposição de um degrau, por
## marcha. Caminhada mantém 100%; corrida e sprint reduzem moderadamente sem
## trocar de estado. A velocidade volta ao normal ao sair do degrau.
func _step_retention() -> float:
	if _noise_kind == "run":
		if _pressed("sprint"):
			return config.step_speed_retention_sprint
		return config.step_speed_retention_run
	return config.step_speed_retention_walk


## True se houve colisão com uma face quase vertical contrária ao movimento
## (uma calçada/guia/degrau) — condição para tentar a subida automática.
func _blocked_by_step_face(horiz: Vector3) -> bool:
	var dir := horiz.normalized()
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.y > config.step_face_max_normal_y:
			continue  # chão ou rampa: o deslizamento normal resolve
		if normal.dot(dir) < -0.15:
			return true
	return false


## Perna à frente no ciclo atual da animação (semente da alternância de pernas).
func _left_leg_forward() -> bool:
	return _anim.left_leg_forward()


func _update_landing() -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		var impact := -_prev_vertical
		var hard := impact >= config.hard_landing_speed
		landed.emit(impact, hard)
		if hard:
			_land_recovery = config.landing_recovery_time
			_noise.emit_burst(config.noise_hard_landing, global_position, "land")
			_state.change(MovementStateMachine.State.LAND)
	_was_on_floor = on_floor
	_prev_vertical = velocity.y


func _update_stamina_and_conditioning(delta: float) -> void:
	var moving := _current_speed > 0.1
	var running := _noise_kind == "run" and moving
	var climbing := _traversal.active or _step_climber.is_active()
	_was_running = running

	if climbing:
		_stamina.notify_activity()
		if _step_climber.is_active() and running:
			_stamina.consume(config.stamina_drain_step * delta)
	elif running:
		var drain := config.stamina_drain_normal
		# Custo extra em subida (normal do chão inclinada).
		if is_on_floor() and get_floor_normal().y < 0.98:
			drain += config.stamina_drain_uphill
		_stamina.consume(drain * delta)
		_conditioning.add_activity(delta, 1.0)
	elif moving and is_on_floor():
		# Caminhada longa também treina, com peso menor.
		_conditioning.add_activity(delta, config.conditioning_walk_weight)
		_stamina.regen(delta, true, _conditioning.regen_multiplier())
	elif is_on_floor():
		_stamina.regen(delta, false, _conditioning.regen_multiplier())
	else:
		_stamina.regen(delta, false, _conditioning.regen_multiplier())


func _update_noise(delta: float) -> void:
	_noise.update_steps(delta, _current_speed, _noise_kind, global_position)


func _update_traversal_hint() -> void:
	# Raycasts de detecção são caros: rodamos no máximo ~8x por segundo.
	_hint_timer -= get_physics_process_delta_time()
	if _hint_timer > 0.0:
		return
	_hint_timer = 0.12
	if not enable_debug:
		return
	var kind := ""
	if is_on_floor() and not _traversal.active:
		var info := _detector.detect(_facing_forward())
		if info.get("can_traverse", false):
			kind = str(info.get("kind", ""))
	if kind != _traversal_hint_kind:
		_traversal_hint_kind = kind
		traversal_available.emit(kind != "", kind)


## Espaço contextual: se houver obstáculo válido à frente, inicia a
## transposição (parkour). Caso contrário, agenda um pulo normal.
func _parkour_or_jump() -> void:
	if not _traversal.active and is_on_floor():
		var info := _detector.detect(_facing_forward())
		if info.get("can_traverse", false):
			_try_traversal()
			return
	# Sem obstáculo: pulo convencional (respeita coyote time/buffer).
	_jump_buffer = config.jump_buffer_time


func _try_traversal() -> void:
	if _traversal.active or not is_on_floor():
		return
	var info := _detector.detect(_facing_forward())
	if not info.get("can_traverse", false):
		_state.change(MovementStateMachine.State.BLOCKED)
		traversal_blocked.emit(str(info.get("reason", "invalido")))
		return
	var kind := str(info.get("kind", "low"))
	var cost := config.traversal_cost(kind, _conditioning.climb_cost_discount())
	if not _stamina.can_afford(cost):
		_state.change(MovementStateMachine.State.BLOCKED)
		traversal_blocked.emit("resistencia_insuficiente")
		return
	if _traversal.start(info):
		_stamina.consume(cost)
		_conditioning.add_activity(0.4 if kind == "high" else 0.2, 0.8)
		_state.change(MovementStateMachine.State.CLIMB if kind == "high" else MovementStateMachine.State.VAULT)
		traversal_started.emit(kind)


func _update_state() -> void:
	if _traversal.active:
		return
	if _step_climber.is_active():
		_state.change(MovementStateMachine.State.STEP_UP)
		return
	var new_state := MovementStateMachine.State.IDLE
	if _swimming:
		new_state = MovementStateMachine.State.SWIM
	elif not is_on_floor():
		new_state = MovementStateMachine.State.FALL if velocity.y < 0.0 else MovementStateMachine.State.JUMP
	elif _state.current == MovementStateMachine.State.LAND and _land_recovery > 0.0:
		new_state = MovementStateMachine.State.LAND
	elif _crouch_blend > 0.5:
		new_state = MovementStateMachine.State.CROUCH_WALK if _current_speed > 0.1 else MovementStateMachine.State.CROUCH
	elif _current_speed > 0.1:
		new_state = MovementStateMachine.State.RUN if _noise_kind == "run" else MovementStateMachine.State.WALK
	else:
		new_state = MovementStateMachine.State.IDLE
	_state.change(new_state)


func _update_camera_framing(delta: float) -> void:
	_camera_director.update(delta, _current_camera_activity(), _crouch_blend)


## Traduz o estado do jogador numa atividade de câmera (prioridade única).
## O CameraDirector decide o enquadramento a partir dela.
func _current_camera_activity() -> int:
	var moving := _current_speed > 0.1
	var airborne_or_traversing := _traversal.active or _state.current in [
		MovementStateMachine.State.JUMP,
		MovementStateMachine.State.FALL,
		MovementStateMachine.State.LAND,
		MovementStateMachine.State.VAULT,
		MovementStateMachine.State.CLIMB,
	]
	var running := _mode_name == "run" and moving
	return _camera_director.resolve_activity(
		_camera_in_vehicle,
		_camera_aim_mode,
		_swimming,
		moving,
		airborne_or_traversing,
		running
	)


func _update_animation(delta: float) -> void:
	var traversal_kind := _traversal.kind if _traversal.active else ""
	var move_dir := Vector3(velocity.x, 0.0, velocity.z)
	_anim.update_animation(
		delta,
		_current_speed,
		_state.current_name(),
		_crouch_blend,
		is_on_floor(),
		velocity.y,
		_exhausted,
		traversal_kind,
		_traversal.progress,
		move_dir,
		_traversal.phase_name(),
		_step_climber.progress if _step_climber.is_active() else 0.0,
		_step_climber.current_foot,
		_step_climber.is_descending()
	)


# ------------------------------------------------------------ Helpers ------

func _ceiling_blocks_standing() -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * config.crouch_height
	var to := global_position + Vector3.UP * (config.stand_height + 0.05)
	var params := PhysicsRayQueryParameters3D.create(from, to)
	params.collision_mask = 1
	params.exclude = [get_rid()]
	return not space.intersect_ray(params).is_empty()


## Direção horizontal para onde o personagem olha (visual).
func _facing_forward() -> Vector3:
	var fwd := -_visual.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return Vector3(0, 0, -1)
	return fwd.normalized()


func _pressed(action: String) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action)


func _capture_mouse(enabled: bool) -> void:
	_mouse_captured = enabled
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE


func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_changed.emit(current, maximum)


func _on_exhausted() -> void:
	_exhausted = true
	exhaustion_changed.emit(true)


func _on_recovered() -> void:
	_exhausted = false
	exhaustion_changed.emit(false)


func _on_conditioning_changed(value: float) -> void:
	_stamina.set_max(config.base_stamina + _conditioning.stamina_max_bonus())
	conditioning_changed.emit(value)


func _on_traversal_finished(kind: String) -> void:
	velocity = Vector3.ZERO
	_land_recovery = 0.05
	_state.change(MovementStateMachine.State.IDLE)
	traversal_finished.emit(kind)


func _on_traversal_cancelled(kind: String, reason: String) -> void:
	traversal_blocked.emit(reason)
	traversal_finished.emit(kind)


# ------------------------------------------------------------- Água --------

## Liga a consulta de profundidade da água (chamado pelo CityWorld).
func set_water_source(source: Object) -> void:
	water_source = source


## Profundidade da água na posição atual (0 = terra firme).
func water_depth() -> float:
	if water_source == null or not water_source.has_method("water_depth_at"):
		return 0.0
	var p := Vector2(global_position.x, global_position.z)
	return float(water_source.call("water_depth_at", p))


## True se está nadando (água funda).
func is_swimming() -> bool:
	return _swimming


## Congela/descongela a simulação do jogador (usado pela HUD quando uma UI
## modal — como o mapa — está aberta). Enquanto congelado, nenhum input de
## movimento/câmera é processado.
##
## A HUD é a autoridade do mouse: ela define Input.mouse_mode ANTES de chamar
## este método. Ao descongelar, apenas sincronizamos o flag interno com o modo
## atual e limpamos estados de entrada que possam ter ficado presos, para que o
## personagem volte a responder imediatamente — sem continuar andando/correndo.
func set_gameplay_frozen(frozen: bool) -> void:
	set_physics_process(not frozen)
	set_process(not frozen)
	set_process_unhandled_input(not frozen)
	if frozen:
		# Descarta qualquer movimento residual e estado de ação pressionada.
		velocity = Vector3.ZERO
		_current_speed = 0.0
		_intended_horizontal = Vector3.ZERO
		_jump_buffer = 0.0
		_coyote = 0.0
		_run_intensity = 0
		_crouch_wanted = false
		_stealth = false
		speed_changed.emit(0.0)
	else:
		# Retomada de gameplay: a HUD já recolocou o mouse em CAPTURED. Marcamos
		# a captura explicitamente (não dependemos da leitura de Input.mouse_mode,
		# que é instável em headless) e zeramos buffers/estado de entrada.
		_mouse_captured = true
		_jump_buffer = 0.0
		_coyote = 0.0
		velocity = Vector3.ZERO
		_current_speed = 0.0
		_intended_horizontal = Vector3.ZERO
		# Evita "andar sozinho": se a tecla ficou presa, o próximo frame de
		# física lerá o estado real do teclado e recomeçará do repouso.
		_state.change(MovementStateMachine.State.IDLE)


# ------------------------------------------------------------- API ---------

## Informações para a HUD de depuração.
func get_debug_info() -> Dictionary:
	return {
		"speed": _current_speed,
		"mode": _mode_name,
		"state": _state.current_name(),
		"stamina": _stamina.current,
		"stamina_max": _stamina.max_stamina,
		"stamina_ratio": _stamina.ratio(),
		"conditioning": _conditioning.conditioning,
		"crouch": _crouch_blend,
		"stealth": _stealth,
		"running": _noise_kind == "run" and _current_speed > 0.1,
		"run_intensity": 1,
		"exhausted": _exhausted,
		"on_floor": is_on_floor(),
		"noise": _noise.level,
		"traversal_available": _traversal_hint_kind != "",
		"traversal_kind": _traversal_hint_kind,
		"traversing": _traversal.active,
		"hanging": _traversal.is_hanging(),
		"traversal_phase": _traversal.phase_name(),
		"swimming": _swimming,
		"water_depth": _water_depth,
		"stepping_up": _step_climber.is_active(),
		"stepping_down": _step_climber.is_descending(),
		"step_foot": _step_climber.current_foot,
		"step_height_last": _step_climber.last_step_height,
		"steps_completed": _step_climber.steps_completed,
		"steps_descended": _step_climber.steps_descended,
	}


## Mantido por compatibilidade: agora há uma única corrida (Shift).
func set_run_intensity(_level: int) -> void:
	pass


## Estado atual legível.
func current_state_name() -> String:
	return _state.current_name()


## Velocidade horizontal atual.
func current_speed() -> float:
	return _current_speed


## Força o agachamento (usado em testes e futuras cutscenes).
func force_crouch(enabled: bool) -> void:
	_force_crouch_latch = enabled
	_crouch_wanted = enabled
	if enabled:
		_crouch_blend = 1.0
		_shape.height = config.crouch_height
		_collision.position.y = config.crouch_height * 0.5


## Restaura o estado de movimentação (usado entre testes).
func reset_movement_state() -> void:
	velocity = Vector3.ZERO
	_crouch_blend = 0.0
	_crouch_wanted = false
	_force_crouch_latch = false
	_stealth = false
	_jump_buffer = 0.0
	_coyote = 0.0
	_land_recovery = 0.0
	_exhausted = false
	_was_running = false
	_prev_vertical = 0.0
	_was_on_floor = true
	_current_speed = 0.0
	_intended_horizontal = Vector3.ZERO
	_target_march_velocity = Vector3.ZERO
	_traversal_hint_kind = ""
	_swimming = false
	_water_depth = 0.0
	_traversal.cancel()
	_step_climber.reset()
	_shape.height = config.stand_height
	_collision.position.y = config.stand_height * 0.5
	_camera_director.snap_to(CameraDirector.Activity.WALK)
	if _anim.has_method("reset_animation"):
		_anim.reset_animation()
	_state.change(MovementStateMachine.State.IDLE)


## True se houver um teto impedindo ficar em pé na posição atual.
func is_standing_blocked() -> bool:
	return _ceiling_blocks_standing()


## Altura atual da cápsula de colisão (m).
func capsule_height() -> float:
	return _shape.height if _shape != null else 0.0


## Liga/desliga o modo furtivo (equivalente a apertar Alt).
func set_stealth(enabled: bool) -> void:
	_stealth = enabled


## Aplica o perfil centralizado enquanto o jogador ocupa um veículo.
func set_camera_vehicle_mode(enabled: bool) -> void:
	_camera_in_vehicle = enabled


## RESERVADO (mira futura): liga o perfil de mira no CameraDirector. Hoje o
## gameplay não aciona mira; mantido para que a integração futura não exija
## mudar a arquitetura.
func set_camera_aim_mode(enabled: bool) -> void:
	_camera_aim_mode = enabled
	_camera_director.set_aim_enabled(enabled)


## Conjunto de perfis de câmera ativo (para tuning/testes).
func camera_profiles() -> CameraProfileSet:
	return _camera_director.profile_set()


## True se o modo furtivo está ativo.
func is_stealth() -> bool:
	return _stealth


## Pede um pulo (equivale a apertar o botão; ignora se no ar).
func request_jump() -> void:
	_jump_buffer = config.jump_buffer_time


## Pede uma transposição (equivale a Espaço diante de um obstáculo).
func request_traversal() -> void:
	_try_traversal()


## Consulta o detector de obstáculos na direção em que o personagem olha.
## Útil para HUD/testes; não altera estado.
func detect_obstacle() -> Dictionary:
	return _detector.detect(_facing_forward())


## Nó responsável pela subida automática de degraus (para testes/HUD).
func step_climber() -> StepClimber:
	return _step_climber


## True se uma transposição está em andamento.
func is_traversing() -> bool:
	return _traversal.active


## True se o personagem está pendurado numa borda (obstáculo alto).
func is_hanging() -> bool:
	return _traversal.is_hanging()


## Fase atual da transposição ("", "approach", "hang", "climb").
func traversal_phase() -> String:
	return _traversal.phase_name()


## Olha numa direção horizontal (usado em testes/teleporte de debug).
func face_direction(dir: Vector3) -> void:
	var d := dir
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	_visual.rotation.y = atan2(-d.x, -d.z)
