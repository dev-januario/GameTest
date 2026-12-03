extends Node
class_name CameraDirector
## Dirige a câmera em terceira pessoa por PERFIS de atividade.
##
## Responsabilidades:
##  - escolher UM perfil por vez (prioridade única, sem disputa entre estados);
##  - aplicar distância, altura/foco, deslocamento horizontal e FOV de forma
##    INDEPENDENTE (mudar o offset não altera distância nem altura);
##  - interpolar tudo de forma suave e independente do FPS;
##  - preservar a prevenção de colisão (raycast) da câmera.
##
## A resolução do estado do jogador (que atividade está ativa) é feita pelo
## PlayerController, que entrega um enum Activity pronto. Este nó não conhece
## input, água ou veículos — apenas o perfil a aplicar.

## Perfis por atividade (editável em resources/camera_profiles.tres).
@export var profiles: CameraProfileSet

## Atividades resolvidas. A ordem aqui também documenta a prioridade de
## resolução feita pelo PlayerController.
enum Activity {
	WALK,
	RUN,
	JUMP,
	VEHICLE,
	SWIM_IDLE,
	SWIM_MOVE,
	AIM,
}

var _player: CharacterBody3D
var _spring_arm: SpringArm3D
var _camera: Camera3D
var _config: MovementConfig

var _offset_ratio: float = 0.0
var _current_activity: int = Activity.WALK
var _aim_enabled: bool = false


## Injeta as dependências e posiciona a câmera no perfil inicial (sem damping).
func setup(player: CharacterBody3D, spring_arm: SpringArm3D, camera: Camera3D, config: MovementConfig) -> void:
	_player = player
	_spring_arm = spring_arm
	_camera = camera
	_config = config
	if profiles == null:
		profiles = CameraProfileSet.default()
	profiles.ensure_complete()
	snap_to(Activity.WALK)


## Perfil correspondente à atividade (com fallback seguro).
func profile_for(activity: int) -> CameraProfile:
	if profiles == null:
		profiles = CameraProfileSet.default().ensure_complete()
	match activity:
		Activity.RUN:
			return profiles.run
		Activity.JUMP:
			return profiles.jump
		Activity.VEHICLE:
			return profiles.vehicle
		Activity.SWIM_IDLE:
			return profiles.swim_idle
		Activity.SWIM_MOVE:
			return profiles.swim_move
		Activity.AIM:
			return profiles.aim
		_:
			return profiles.walk


## Prioridade única de resolução. Recebe os fatos crus do jogador e devolve a
## atividade vencedora. Veículo > mira > água > ar/parkour > corrida > andar.
func resolve_activity(
	in_vehicle: bool,
	aiming: bool,
	swimming: bool,
	moving: bool,
	airborne_or_traversing: bool,
	running: bool
) -> int:
	if in_vehicle:
		return Activity.VEHICLE
	if aiming:
		return Activity.AIM
	if swimming:
		return Activity.SWIM_MOVE if moving else Activity.SWIM_IDLE
	if airborne_or_traversing:
		return Activity.JUMP
	if running:
		return Activity.RUN
	return Activity.WALK


## Aplica o perfil imediatamente (init/reset), sem interpolar.
func snap_to(activity: int) -> void:
	if _spring_arm == null or _camera == null:
		return
	_current_activity = activity
	var profile := profile_for(activity)
	_offset_ratio = profile.horizontal_offset_ratio
	var distance := _distance_before_obstacle(profile.distance)
	_spring_arm.spring_length = distance
	_spring_arm.position.y = profile.focus_height
	_apply_lateral(distance, _offset_ratio)
	_camera.fov = profile.fov


## Atualiza a câmera um passo de física, interpolando em direção ao perfil.
func update(delta: float, activity: int, crouch_blend: float) -> void:
	if _spring_arm == null or _camera == null or _config == null:
		return
	_current_activity = activity
	var profile := profile_for(activity)

	# 1) Distância: alvo do perfil, limitado por obstáculos, amortecido.
	var limited_distance := _distance_before_obstacle(profile.distance)
	var distance_speed := (
		_config.camera_approach_speed
		if limited_distance < _spring_arm.spring_length
		else _config.camera_retreat_speed
	)
	_spring_arm.spring_length = _damp(
		_spring_arm.spring_length, limited_distance, distance_speed, delta
	)

	# 2) Altura/foco: perfil, com modificador de agachamento (independente).
	var focus_height := lerpf(profile.focus_height, profiles.crouch_focus_height, crouch_blend)
	var focus_speed := maxf(_config.camera_approach_speed, _config.camera_retreat_speed)
	_spring_arm.position.y = _damp(
		_spring_arm.position.y, focus_height, focus_speed, delta
	)

	# 3) Deslocamento horizontal: amortecido por perfil (independente).
	_offset_ratio = _damp(
		_offset_ratio,
		profile.horizontal_offset_ratio,
		_config.camera_profile_transition_speed,
		delta
	)
	_apply_lateral(_spring_arm.spring_length, _offset_ratio)

	# 4) FOV: amortecido (zoom óptico futuro; hoje constante).
	if not is_equal_approx(_camera.fov, profile.fov):
		_camera.fov = _damp(_camera.fov, profile.fov, focus_speed * 10.0, delta)


## Liga/desliga o modo mira (RESERVADO). Hoje só sinaliza intenção; o
## PlayerController ainda não emite mira no gameplay. Mantido para que a
## integração futura não exija mudar a arquitetura.
func set_aim_enabled(enabled: bool) -> void:
	_aim_enabled = enabled


func is_aim_enabled() -> bool:
	return _aim_enabled


## Atividade atualmente aplicada (para debug/HUD/testes).
func current_activity() -> int:
	return _current_activity


## Conjunto de perfis em uso (nunca nulo após setup()).
func profile_set() -> CameraProfileSet:
	if profiles == null:
		profiles = CameraProfileSet.default().ensure_complete()
	return profiles


## Distância e offset correntes (para debug/HUD/testes).
func current_offset_ratio() -> float:
	return _offset_ratio


# ------------------------------------------------------------- Interno -----

## Calcula o deslocamento lateral para colocar o personagem a uma fração fixa
## da tela, relativo aos eixos da CÂMERA (nunca eixos globais). Retorna um
## vetor no espaço local do jogador (base do SpringArm).
func _apply_lateral(distance: float, subject_offset_ratio: float) -> void:
	var lateral := _lateral_offset(distance, subject_offset_ratio)
	_spring_arm.position.x = lateral.x
	_spring_arm.position.z = lateral.z


func _lateral_offset(distance: float, subject_offset_ratio: float) -> Vector3:
	if subject_offset_ratio <= 0.0:
		return Vector3.ZERO
	var viewport_size := _camera.get_viewport().get_visible_rect().size
	var aspect_ratio := viewport_size.x / maxf(viewport_size.y, 1.0)
	var half_horizontal_fov_tangent := tan(deg_to_rad(_camera.fov) * 0.5)
	if _camera.keep_aspect == Camera3D.KEEP_HEIGHT:
		half_horizontal_fov_tangent *= aspect_ratio
	var screen_right := _camera.global_transform.basis.x
	screen_right.y = 0.0
	screen_right = screen_right.normalized()
	var local_screen_right := _player.global_transform.basis.inverse() * screen_right
	local_screen_right.y = 0.0
	local_screen_right = local_screen_right.normalized()
	return local_screen_right * (2.0 * subject_offset_ratio * distance * half_horizontal_fov_tangent)


## Distância máxima antes de um obstáculo atrás do personagem (preserva a
## prevenção de colisão existente). Nunca menor que o mínimo configurado.
func _distance_before_obstacle(desired_distance: float) -> float:
	var from := _spring_arm.global_position
	var direction := _spring_arm.global_transform.basis.z.normalized()
	var to := from + direction * desired_distance
	var query := PhysicsRayQueryParameters3D.create(from, to, _spring_arm.collision_mask)
	query.exclude = [_player.get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return desired_distance
	var hit_distance: float = from.distance_to(hit["position"]) - _spring_arm.margin
	return minf(desired_distance, maxf(_config.camera_collision_min_distance, hit_distance))


## Amortecimento exponencial com limite de velocidade, independente do FPS.
func _damp(current: float, target: float, max_speed: float, delta: float) -> float:
	if delta <= 0.0:
		return current
	var smoothing_time := maxf(_config.camera_transition_smoothing, 0.001)
	var damping := 1.0 - exp(-delta / smoothing_time)
	var step := clampf((target - current) * damping, -max_speed * delta, max_speed * delta)
	if absf(target - current) <= absf(step):
		return target
	return current + step