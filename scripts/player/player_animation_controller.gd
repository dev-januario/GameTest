extends Node
class_name PlayerAnimationController
## Controlador de animação, separado da lógica de movimentação.
##
## Recebe apenas "o que está acontecendo" (velocidade, estado, postura, ar) e
## decide como representar. Com um HumanoidRig articulado, anima de fato as
## articulações (quadril, joelho, tornozelo, ombro, cotovelo, pulso, coluna).
##
## Estratégia em duas camadas:
##  1. Se existir um AnimationPlayer/AnimationTree com animações nomeadas, ele
##     toca a animação correspondente (integração futura com assets reais).
##  2. Caso contrário, anima proceduralmente o rig articulado (este projeto).
##
## As poses são calculadas como alvos por articulação e aplicadas com
## suavização, evitando movimentos robóticos e mantendo transições naturais.

## Nomes de animação esperados (usados se houver AnimationPlayer).
const ANIM_IDLE := "idle"
const ANIM_WALK := "walk"
const ANIM_SLOW_WALK := "slow_walk"
const ANIM_FAST_WALK := "fast_walk"
const ANIM_STEALTH_WALK := "stealth_walk"
const ANIM_CROUCH := "crouch"
const ANIM_CROUCH_WALK := "crouch_walk"
const ANIM_CROUCH_STEALTH := "crouch_stealth_walk"
const ANIM_RUN := "run"
const ANIM_SPRINT := "sprint"
const ANIM_JUMP := "jump"
const ANIM_FALL := "fall"
const ANIM_LAND := "land"
const ANIM_VAULT_LOW := "vault_low"
const ANIM_VAULT_MEDIUM := "vault_medium_one_arm"
const ANIM_CLIMB_HIGH := "climb_high_two_hands"
const ANIM_EXHAUSTED := "exhausted"

@export var animation_player_path: NodePath
@export var animation_tree_path: NodePath

@export var visual_path: NodePath = ^"../Visual"
@export var rig_path: NodePath = ^"../Visual/Rig"

## Altura da pelve em pé (m). Deve casar com o HumanoidRig.
const PELVIS_STAND_Y := 0.92
## Altura da pelve agachado (m).
const PELVIS_CROUCH_Y := 0.62

var _animation_player: AnimationPlayer
var _animation_tree: AnimationTree
var _has_assets: bool = false
var _current_anim: String = ""

var _visual: Node3D
var _rig: HumanoidRig

var _phase: float = 0.0
var _crouch_blend: float = 0.0
var _air_blend: float = 0.0
var _exhausted_blend: float = 0.0
var _traversal_blend: float = 0.0
var _lean: float = 0.0
var _bob: float = 0.0

# Pose atual por articulação (para suavização). Chave = nome lógico.
var _cur: Dictionary = {}
# Pose alvo calculada neste frame.
var _tgt: Dictionary = {}


func _ready() -> void:
	if animation_player_path != NodePath():
		_animation_player = get_node_or_null(animation_player_path) as AnimationPlayer
	if animation_tree_path != NodePath():
		_animation_tree = get_node_or_null(animation_tree_path) as AnimationTree
	_has_assets = _animation_player != null and _animation_player.get_animation_list().size() > 0

	_visual = get_node_or_null(visual_path) as Node3D
	_rig = get_node_or_null(rig_path) as HumanoidRig
	if _rig != null:
		_rig.ensure_built()
		_rig.reset_pose()
		for jn in _rig.joint_names():
			var j := _rig.get_joint(jn)
			if j != null:
				_cur[jn] = j.rotation


## Atualiza a animação. Chamado uma vez por frame de física.
## Parâmetros: delta, speed (m/s), state_name, crouch_ratio (0..1),
## on_floor, vertical_velocity, exhausted, traversal_kind ("", low/medium/high),
## traversal_progress (0..1), move_dir (Vector3).
func update_animation(
	delta: float,
	speed: float,
	state_name: String,
	crouch_ratio: float,
	on_floor: bool,
	vertical_velocity: float,
	exhausted: bool,
	traversal_kind: String,
	traversal_progress: float,
	move_dir: Vector3
) -> void:
	_crouch_blend = lerpf(_crouch_blend, clampf(crouch_ratio, 0.0, 1.0), clampf(12.0 * delta, 0.0, 1.0))
	_air_blend = lerpf(_air_blend, 0.0 if on_floor else 1.0, clampf(10.0 * delta, 0.0, 1.0))
	_exhausted_blend = lerpf(_exhausted_blend, 1.0 if exhausted else 0.0, clampf(6.0 * delta, 0.0, 1.0))
	var target_traversal := 1.0 if traversal_kind != "" else 0.0
	_traversal_blend = lerpf(_traversal_blend, target_traversal, clampf(16.0 * delta, 0.0, 1.0))

	var anim := _pick_animation(speed, state_name, crouch_ratio, on_floor, vertical_velocity, exhausted, traversal_kind)
	if _has_assets:
		_play_asset_animation(anim)
	else:
		_pose(delta, speed, state_name, crouch_ratio, on_floor, vertical_velocity, traversal_kind, traversal_progress)


func _pick_animation(
	speed: float,
	state_name: String,
	crouch_ratio: float,
	on_floor: bool,
	vertical_velocity: float,
	exhausted: bool,
	traversal_kind: String
) -> String:
	match traversal_kind:
		"low":
			return ANIM_VAULT_LOW
		"medium":
			return ANIM_VAULT_MEDIUM
		"high":
			return ANIM_CLIMB_HIGH
	if not on_floor:
		return ANIM_FALL if vertical_velocity < 0.0 else ANIM_JUMP
	if state_name == "Land":
		return ANIM_LAND
	if exhausted and speed < 0.2:
		return ANIM_EXHAUSTED
	if speed < 0.05:
		return ANIM_CROUCH if crouch_ratio > 0.5 else ANIM_IDLE
	var crouched := crouch_ratio > 0.5
	if crouched:
		return ANIM_CROUCH_WALK
	if state_name == "Run":
		return ANIM_SPRINT if speed > 5.2 else ANIM_RUN
	if state_name == "Walk":
		if speed <= 1.1:
			return ANIM_SLOW_WALK
		if speed <= 2.0:
			return ANIM_WALK
		return ANIM_FAST_WALK
	return ANIM_IDLE


func _play_asset_animation(anim: String) -> void:
	if _animation_player == null:
		return
	if anim == _current_anim and _animation_player.is_playing():
		return
	if _animation_player.has_animation(anim):
		_animation_player.play(anim, 0.2)
		_current_anim = anim


# ------------------------------------------------- Animação procedural -----

func _pose(
	delta: float,
	speed: float,
	state_name: String,
	crouch_ratio: float,
	on_floor: bool,
	vertical_velocity: float,
	traversal_kind: String,
	traversal_progress: float
) -> void:
	if _rig == null:
		return

	var crouch := _crouch_blend
	var stealth := state_name == "Walk" and speed > 0.05 and speed < 1.15

	# Cadência do passo (rad/s). Correr acelera a cadência.
	var cadence := 0.0
	if speed > 0.05:
		cadence = clampf(speed * 2.1 + 2.2, 3.0, 14.0)
		if crouch > 0.5:
			cadence *= 0.72
		if stealth:
			cadence *= 0.8
	_phase = fmod(_phase + delta * cadence, TAU)

	# Intensidade geral (0..1) usada em amplitudes.
	var intensity := clampf(speed / 6.0, 0.0, 1.0)
	var stride := sin(_phase)
	var stride_off := sin(_phase + PI)

	# Zera alvos.
	_tgt = {
		"spine": Vector3.ZERO, "neck": Vector3.ZERO, "head": Vector3.ZERO,
		"shoulder_l": Vector3.ZERO, "elbow_l": Vector3.ZERO, "wrist_l": Vector3.ZERO,
		"shoulder_r": Vector3.ZERO, "elbow_r": Vector3.ZERO, "wrist_r": Vector3.ZERO,
		"hip_l": Vector3.ZERO, "knee_l": Vector3.ZERO, "ankle_l": Vector3.ZERO,
		"hip_r": Vector3.ZERO, "knee_r": Vector3.ZERO, "ankle_r": Vector3.ZERO,
	}

	# ---- Locomoção base (caminhada/corrida) ----
	var moving := speed > 0.05
	if moving:
		# Amplitude das pernas cresce com a velocidade.
		var leg_amp := lerpf(0.42, 0.95, intensity)
		var arm_amp := lerpf(0.30, 0.85, intensity)
		# Corrida: joelhos mais altos, tronco inclinado, braços dobrados.
		var knee_base := lerpf(0.15, 0.55, intensity)
		var knee_amp := lerpf(0.25, 0.75, intensity)
		var elbow_bend := lerpf(0.35, 1.45, intensity)

		# Pernas (positivo X = para frente).
		_tgt.hip_l = Vector3(stride * leg_amp, 0.0, 0.0)
		_tgt.hip_r = Vector3(stride_off * leg_amp, 0.0, 0.0)
		# Joelho dobra (negativo X) quando a perna vai para trás/passa.
		_tgt.knee_l = Vector3(-(knee_base + maxf(0.0, -stride) * knee_amp), 0.0, 0.0)
		_tgt.knee_r = Vector3(-(knee_base + maxf(0.0, -stride_off) * knee_amp), 0.0, 0.0)
		# Tornozelo compensa levemente.
		_tgt.ankle_l = Vector3(stride * 0.18, 0.0, 0.0)
		_tgt.ankle_r = Vector3(stride_off * 0.18, 0.0, 0.0)

		# Braços opostos às pernas.
		_tgt.shoulder_l = Vector3(stride_off * arm_amp, 0.0, 0.06)
		_tgt.shoulder_r = Vector3(stride * arm_amp, 0.0, -0.06)
		_tgt.elbow_l = Vector3(elbow_bend, 0.0, 0.0)
		_tgt.elbow_r = Vector3(elbow_bend, 0.0, 0.0)
		_tgt.wrist_l = Vector3(0.1, 0.0, 0.0)
		_tgt.wrist_r = Vector3(0.1, 0.0, 0.0)

		# Tronco inclina para frente com a velocidade; balanço lateral sutil.
		_tgt.spine = Vector3(deg_to_rad(-7.0) * intensity, sin(_phase) * 0.05 * intensity, 0.0)
		# Cabeça estabiliza (olha à frente).
		_tgt.head = Vector3(deg_to_rad(5.0) * intensity, 0.0, 0.0)

		# Balanço vertical do quadril (dois picos por ciclo).
		_bob = -absf(cos(_phase)) * 0.03 * lerpf(0.5, 1.0, intensity)
	else:
		# Idle: pose neutra com respiração leve.
		_tgt.elbow_l = Vector3(0.28, 0.0, 0.0)
		_tgt.elbow_r = Vector3(0.28, 0.0, 0.0)
		_tgt.shoulder_l = Vector3(0.0, 0.0, 0.05)
		_tgt.shoulder_r = Vector3(0.0, 0.0, -0.05)
		_tgt.spine = Vector3(sin(_phase * 0.5) * 0.01, 0.0, 0.0)
		_bob = sin(_phase * 0.9) * 0.006

	# ---- Furtividade: postura mais baixa e cuidadosa ----
	if stealth:
		_tgt.spine.x += deg_to_rad(-9.0)
		_tgt.shoulder_l.x = lerpf(_tgt.shoulder_l.x, 0.35, 0.5)
		_tgt.shoulder_r.x = lerpf(_tgt.shoulder_r.x, 0.35, 0.5)
		_tgt.elbow_l.x = 0.7
		_tgt.elbow_r.x = 0.7
		_bob = -0.02

	# ---- Agachamento: joelhos dobram, pelve desce, tronco inclina ----
	if crouch > 0.01:
		var c := crouch
		_tgt.hip_l.x += 0.75 * c
		_tgt.hip_r.x += 0.75 * c
		_tgt.knee_l.x += -1.15 * c
		_tgt.knee_r.x += -1.15 * c
		_tgt.ankle_l.x += 0.45 * c
		_tgt.ankle_r.x += 0.45 * c
		_tgt.spine.x += deg_to_rad(-18.0) * c
		_tgt.elbow_l.x += 0.25 * c
		_tgt.elbow_r.x += 0.25 * c

	# ---- No ar (pulo/queda) ----
	if not on_floor:
		if vertical_velocity > 0.0:
			# Subindo: pernas recolhem, braços sobem.
			_tgt.hip_l.x = 0.55; _tgt.hip_r.x = 0.35
			_tgt.knee_l.x = -0.9; _tgt.knee_r.x = -0.6
			_tgt.shoulder_l.x = -1.2; _tgt.shoulder_r.x = -1.2
			_tgt.elbow_l.x = 0.9; _tgt.elbow_r.x = 0.9
		else:
			# Caindo: pernas estendem para aterrissar, braços abrem.
			_tgt.hip_l.x = 0.25; _tgt.hip_r.x = 0.15
			_tgt.knee_l.x = -0.35; _tgt.knee_r.x = -0.25
			_tgt.shoulder_l.x = -0.6; _tgt.shoulder_r.x = -0.6
			_tgt.shoulder_l.z = 0.5; _tgt.shoulder_r.z = -0.5
			_tgt.elbow_l.x = 0.5; _tgt.elbow_r.x = 0.5
		_bob = 0.0

	# ---- Aterrissagem (Land): absorve o impacto ----
	if state_name == "Land":
		_tgt.hip_l.x = 0.7; _tgt.hip_r.x = 0.7
		_tgt.knee_l.x = -1.0; _tgt.knee_r.x = -1.0
		_tgt.spine.x = deg_to_rad(-16.0)
		_tgt.shoulder_l.x = 0.4; _tgt.shoulder_r.x = 0.4
		_bob = -0.16

	# ---- Transposição de obstáculos (poses articuladas por progresso) ----
	if traversal_kind != "":
		_pose_traversal(traversal_kind, traversal_progress)

	# ---- Cansaço: tronco cai, cabeça baixa ----
	if _exhausted_blend > 0.01:
		var e := _exhausted_blend
		_tgt.spine.x += deg_to_rad(-12.0) * e
		_tgt.head.x += deg_to_rad(-10.0) * e
		_tgt.shoulder_l.x += 0.2 * e
		_tgt.shoulder_r.x += 0.2 * e

	# Aplica pelve (altura) + articulações com suavização.
	var pelvis_y := lerpf(PELVIS_STAND_Y, PELVIS_CROUCH_Y, crouch) + _bob
	_rig.pelvis.position.y = lerpf(_rig.pelvis.position.y, pelvis_y, clampf(12.0 * delta, 0.0, 1.0))

	var smooth := clampf(20.0 * delta, 0.0, 1.0)
	for jn in _tgt.keys():
		var joint := _rig.get_joint(jn)
		if joint == null:
			continue
		var cur: Vector3 = _cur.get(jn, Vector3.ZERO)
		var target: Vector3 = _tgt[jn]
		cur = cur.lerp(target, smooth)
		joint.rotation = cur
		_cur[jn] = cur


## Poses articuladas para cada tipo de transposição.
func _pose_traversal(kind: String, t: float) -> void:
	match kind:
		"low":
			# Salto simples: pernas recolhem e estendem, braços ajudam o impulso.
			var s := sin(t * PI)
			_tgt.hip_l = Vector3(0.7 * s, 0.0, 0.0)
			_tgt.hip_r = Vector3(0.5 * s, 0.0, 0.0)
			_tgt.knee_l = Vector3(-1.1 * s, 0.0, 0.0)
			_tgt.knee_r = Vector3(-0.8 * s, 0.0, 0.0)
			_tgt.shoulder_l = Vector3(-0.9 * s, 0.0, 0.2)
			_tgt.shoulder_r = Vector3(-0.9 * s, 0.0, -0.2)
			_tgt.elbow_l = Vector3(0.6, 0.0, 0.0)
			_tgt.elbow_r = Vector3(0.6, 0.0, 0.0)
			_tgt.spine = Vector3(deg_to_rad(-14.0) * s, 0.0, 0.0)
		"medium":
			# Parkour com um braço: aproxima, impulsiona, apoia a mão direita,
			# eleva o corpo, passa as pernas e recupera.
			var reach := smoothstep(0.0, 0.45, t)
			var push := smoothstep(0.25, 0.7, t)
			var clear := smoothstep(0.55, 1.0, t)
			# Braço direito estende para o apoio; esquerdo equilibra.
			_tgt.shoulder_r = Vector3(lerpf(0.0, -2.1, reach) + 1.4 * clear, 0.0, -0.25)
			_tgt.elbow_r = Vector3(lerpf(0.3, 0.15, reach) + 0.6 * clear, 0.0, 0.0)
			_tgt.wrist_r = Vector3(-0.3 * reach, 0.0, 0.0)
			_tgt.shoulder_l = Vector3(lerpf(0.0, 0.6, push), 0.0, 0.35)
			_tgt.elbow_l = Vector3(0.9, 0.0, 0.0)
			# Pernas: impulso e passagem lateral.
			_tgt.hip_l = Vector3(lerpf(0.1, 1.3, push) - 0.6 * clear, 0.0, 0.15 * clear)
			_tgt.hip_r = Vector3(lerpf(0.0, 0.9, push) - 0.3 * clear, 0.0, -0.1 * clear)
			_tgt.knee_l = Vector3(lerpf(-0.2, -1.4, push) + 0.6 * clear, 0.0, 0.0)
			_tgt.knee_r = Vector3(lerpf(-0.1, -1.0, push) + 0.4 * clear, 0.0, 0.0)
			_tgt.spine = Vector3(deg_to_rad(-20.0) * sin(t * PI), 0.0, deg_to_rad(10.0) * push * (1.0 - clear))
			_tgt.head = Vector3(deg_to_rad(12.0) * sin(t * PI), 0.0, 0.0)
		"high":
			# Transposição com as duas mãos: apoio duplo, elevação, tronco sobre
			# a superfície, pernas passam e projeção para frente.
			var grab := smoothstep(0.0, 0.35, t)
			var pull := smoothstep(0.2, 0.6, t)
			var mantle := smoothstep(0.5, 0.8, t)
			var swing := smoothstep(0.65, 1.0, t)
			# Dois braços sobem e agarram a borda.
			_tgt.shoulder_l = Vector3(lerpf(0.0, -2.3, grab) + 0.5 * mantle, 0.0, 0.22)
			_tgt.shoulder_r = Vector3(lerpf(0.0, -2.3, grab) + 0.5 * mantle, 0.0, -0.22)
			_tgt.elbow_l = Vector3(lerpf(0.2, 1.7, grab) - 1.2 * pull, 0.0, 0.0)
			_tgt.elbow_r = Vector3(lerpf(0.2, 1.7, grab) - 1.2 * pull, 0.0, 0.0)
			_tgt.wrist_l = Vector3(-0.4 * grab, 0.0, 0.0)
			_tgt.wrist_r = Vector3(-0.4 * grab, 0.0, 0.0)
			# Pernas recolhem para subir e depois passam para o outro lado.
			_tgt.hip_l = Vector3(0.4 * pull + 0.9 * mantle - 0.5 * swing, 0.0, 0.1 * swing)
			_tgt.hip_r = Vector3(0.3 * pull + 0.7 * mantle - 0.3 * swing, 0.0, -0.1 * swing)
			_tgt.knee_l = Vector3(-0.5 * pull - 1.0 * mantle + 0.5 * swing, 0.0, 0.0)
			_tgt.knee_r = Vector3(-0.4 * pull - 0.8 * mantle + 0.4 * swing, 0.0, 0.0)
			_tgt.spine = Vector3(deg_to_rad(-25.0) * grab + deg_to_rad(18.0) * mantle, 0.0, 0.0)
			_tgt.head = Vector3(deg_to_rad(15.0) * grab, 0.0, 0.0)


## Repõe a fase (útil ao reiniciar um teste).
func reset_animation() -> void:
	_phase = 0.0
	_crouch_blend = 0.0
	_air_blend = 0.0
	_exhausted_blend = 0.0
	_traversal_blend = 0.0
	_bob = 0.0
	if _rig != null:
		_rig.reset_pose()
		for jn in _rig.joint_names():
			var j := _rig.get_joint(jn)
			if j != null:
				_cur[jn] = j.rotation
