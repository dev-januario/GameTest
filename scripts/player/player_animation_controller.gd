extends Node
class_name PlayerAnimationController
## Controlador de animação, separado da lógica de movimentação.
##
## Anima as articulações reais do HumanoidRig. As poses são calculadas como
## alvos por articulação e aplicadas com suavização (sem robótica).
##
## Personagem DESTRO: perna de apoio = esquerda, braço de apoio = esquerdo.
## Isso guia o agachamento (joelho esquerdo para fora, direito para frente) e
## o parkour de obstáculo médio (apoio no braço esquerdo, corpo inclina para a
## direita).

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
const ANIM_HANG := "hang"
const ANIM_EXHAUSTED := "exhausted"
const ANIM_STEP_UP := "step_up"

@export var animation_player_path: NodePath
@export var animation_tree_path: NodePath

@export var visual_path: NodePath = ^"../Visual"
@export var rig_path: NodePath = ^"../Visual/Rig"

const PELVIS_STAND_Y := 0.92
const PELVIS_CROUCH_Y := 0.60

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
var _bob: float = 0.0

var _cur: Dictionary = {}
var _tgt: Dictionary = {}

## True quando a perna ESQUERDA está à frente no ciclo de caminhada/corrida.
## Usado pelo StepClimber como semente da alternância de pernas.
var _left_leg_forward: bool = true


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


## Parâmetros: delta, speed, state_name, crouch_ratio, on_floor,
## vertical_velocity, exhausted, traversal_kind, traversal_progress,
## move_dir, traversal_phase ("approach"/"hang"/"climb"/""),
## step_progress (0..1, 0 quando não há transição), step_foot (0=esq, 1=dir)
## e step_descending (true quando a transição é uma DESCIDA de degrau).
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
	move_dir: Vector3,
	traversal_phase: String = "",
	step_progress: float = 0.0,
	step_foot: int = 0,
	step_descending: bool = false
) -> void:
	_crouch_blend = lerpf(_crouch_blend, clampf(crouch_ratio, 0.0, 1.0), clampf(12.0 * delta, 0.0, 1.0))
	_air_blend = lerpf(_air_blend, 0.0 if on_floor else 1.0, clampf(10.0 * delta, 0.0, 1.0))
	_exhausted_blend = lerpf(_exhausted_blend, 1.0 if exhausted else 0.0, clampf(6.0 * delta, 0.0, 1.0))

	var anim := _pick_animation(speed, state_name, crouch_ratio, on_floor, vertical_velocity, exhausted, traversal_kind, traversal_phase)
	if traversal_kind == "" and step_progress > 0.0:
		anim = ANIM_STEP_UP
	if _has_assets:
		_play_asset_animation(anim)
	else:
		_pose(delta, speed, state_name, crouch_ratio, on_floor, vertical_velocity, traversal_kind, traversal_progress, traversal_phase, step_progress, step_foot, step_descending)


func _pick_animation(speed: float, state_name: String, crouch_ratio: float, on_floor: bool, vertical_velocity: float, exhausted: bool, traversal_kind: String, traversal_phase: String) -> String:
	match traversal_kind:
		"low":
			return ANIM_VAULT_LOW
		"medium":
			return ANIM_VAULT_MEDIUM
		"high":
			return ANIM_HANG if traversal_phase == "hang" else ANIM_CLIMB_HIGH
	if not on_floor:
		return ANIM_FALL if vertical_velocity < 0.0 else ANIM_JUMP
	if state_name == "Land":
		return ANIM_LAND
	if exhausted and speed < 0.2:
		return ANIM_EXHAUSTED
	if speed < 0.05:
		return ANIM_CROUCH if crouch_ratio > 0.5 else ANIM_IDLE
	if crouch_ratio > 0.5:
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
	traversal_progress: float,
	traversal_phase: String,
	step_progress: float = 0.0,
	step_foot: int = 0,
	step_descending: bool = false
) -> void:
	if _rig == null:
		return

	var crouch := _crouch_blend
	var stealth := state_name == "Walk" and speed > 0.05 and speed < 1.15

	var cadence := 0.0
	if speed > 0.05:
		cadence = clampf(speed * 2.1 + 2.2, 3.0, 14.0)
		if crouch > 0.5:
			cadence *= 0.72
		if stealth:
			cadence *= 0.8
	_phase = fmod(_phase + delta * cadence, TAU)

	var intensity := clampf(speed / 6.0, 0.0, 1.0)
	var stride := sin(_phase)
	var stride_off := sin(_phase + PI)
	# Semente da alternância de pernas: qual perna está à frente no ciclo.
	if speed > 0.05:
		_left_leg_forward = stride > 0.0

	_tgt = {
		"spine": Vector3.ZERO, "neck": Vector3.ZERO, "head": Vector3.ZERO,
		"shoulder_l": Vector3.ZERO, "elbow_l": Vector3.ZERO, "wrist_l": Vector3.ZERO,
		"shoulder_r": Vector3.ZERO, "elbow_r": Vector3.ZERO, "wrist_r": Vector3.ZERO,
		"hip_l": Vector3.ZERO, "knee_l": Vector3.ZERO, "ankle_l": Vector3.ZERO,
		"hip_r": Vector3.ZERO, "knee_r": Vector3.ZERO, "ankle_r": Vector3.ZERO,
	}

	# ---- Locomoção base ----
	var moving := speed > 0.05
	if moving:
		var leg_amp := lerpf(0.42, 0.95, intensity)
		var arm_amp := lerpf(0.30, 0.85, intensity)
		var knee_base := lerpf(0.15, 0.55, intensity)
		var knee_amp := lerpf(0.25, 0.75, intensity)
		var elbow_bend := lerpf(0.35, 1.45, intensity)

		_tgt.hip_l = Vector3(stride * leg_amp, 0.0, 0.0)
		_tgt.hip_r = Vector3(stride_off * leg_amp, 0.0, 0.0)
		_tgt.knee_l = Vector3(-(knee_base + maxf(0.0, -stride) * knee_amp), 0.0, 0.0)
		_tgt.knee_r = Vector3(-(knee_base + maxf(0.0, -stride_off) * knee_amp), 0.0, 0.0)
		_tgt.ankle_l = Vector3(stride * 0.18, 0.0, 0.0)
		_tgt.ankle_r = Vector3(stride_off * 0.18, 0.0, 0.0)

		_tgt.shoulder_l = Vector3(stride_off * arm_amp, 0.0, deg_to_rad(8.0))
		_tgt.shoulder_r = Vector3(stride * arm_amp, 0.0, deg_to_rad(-8.0))
		_tgt.elbow_l = Vector3(elbow_bend, 0.0, 0.0)
		_tgt.elbow_r = Vector3(elbow_bend, 0.0, 0.0)
		_tgt.wrist_l = Vector3(0.1, 0.0, 0.0)
		_tgt.wrist_r = Vector3(0.1, 0.0, 0.0)

		_tgt.spine = Vector3(deg_to_rad(-7.0) * intensity, sin(_phase) * 0.05 * intensity, 0.0)
		_tgt.head = Vector3(deg_to_rad(5.0) * intensity, 0.0, 0.0)
		_bob = -absf(cos(_phase)) * 0.03 * lerpf(0.5, 1.0, intensity)
	else:
		_tgt.elbow_l = Vector3(0.28, 0.0, 0.0)
		_tgt.elbow_r = Vector3(0.28, 0.0, 0.0)
		_tgt.shoulder_l = Vector3(0.0, 0.0, deg_to_rad(8.0))
		_tgt.shoulder_r = Vector3(0.0, 0.0, deg_to_rad(-8.0))
		_tgt.spine = Vector3(sin(_phase * 0.5) * 0.01, 0.0, 0.0)
		_bob = sin(_phase * 0.9) * 0.006

	if stealth:
		_tgt.spine.x += deg_to_rad(-9.0)
		_tgt.shoulder_l.x = lerpf(_tgt.shoulder_l.x, 0.35, 0.5)
		_tgt.shoulder_r.x = lerpf(_tgt.shoulder_r.x, 0.35, 0.5)
		_tgt.elbow_l.x = 0.7
		_tgt.elbow_r.x = 0.7
		_bob = -0.02

	# ---- Natação: corpo horizontal, braçadas e pernadas alternadas ----
	if state_name == "Swim":
		_apply_swim(delta, speed)

	# ---- Agachamento natural (destro: perna de apoio = esquerda) ----
	if crouch > 0.01:
		_apply_crouch(crouch)

	# ---- No ar ----
	if not on_floor:
		if vertical_velocity > 0.0:
			_apply_jump_air()
		else:
			_apply_fall()
		_bob = 0.0

	# ---- Aterrissagem ----
	if state_name == "Land":
		_tgt.hip_l = Vector3(0.75, 0.0, 0.18)
		_tgt.hip_r = Vector3(0.85, 0.0, -0.10)
		_tgt.knee_l = Vector3(-1.05, 0.0, 0.0)
		_tgt.knee_r = Vector3(-1.25, 0.0, 0.0)
		_tgt.spine = Vector3(deg_to_rad(-16.0), 0.0, deg_to_rad(4.0))
		_tgt.shoulder_l = Vector3(0.5, 0.0, 0.3)
		_tgt.shoulder_r = Vector3(0.5, 0.0, -0.3)
		_tgt.elbow_l = Vector3(0.6, 0.0, 0.0)
		_tgt.elbow_r = Vector3(0.6, 0.0, 0.0)
		_bob = -0.16

	# ---- Transposição ----
	if traversal_kind != "":
		_pose_traversal(traversal_kind, traversal_progress, traversal_phase)

	# ---- Subida/descida automática de degrau (calçada/escada) ----
	if traversal_kind == "" and step_progress > 0.0:
		if step_descending:
			_apply_step_down(step_progress, step_foot)
		else:
			_apply_step_up(step_progress, step_foot)

	# ---- Cansaço ----
	if _exhausted_blend > 0.01:
		var e := _exhausted_blend
		_tgt.spine.x += deg_to_rad(-12.0) * e
		_tgt.head.x += deg_to_rad(-10.0) * e
		_tgt.shoulder_l.x += 0.2 * e
		_tgt.shoulder_r.x += 0.2 * e

	# Aplica pelve + articulações.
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


## Pose de natação: tronco na horizontal, braços em braçada alternada e
## pernas em pernada curta. A pelve sobe para o corpo ficar alinhado à água.
func _apply_swim(delta: float, speed: float) -> void:
	var stroke := _phase * 1.35
	var power := clampf(speed / 3.6, 0.15, 1.0)
	# Tronco deitado (quase horizontal), cabeça erguida para respirar.
	_tgt.spine = Vector3(deg_to_rad(-62.0), 0.0, sin(stroke) * 0.06 * power)
	_tgt.neck = Vector3(deg_to_rad(38.0), 0.0, 0.0)
	_tgt.head = Vector3(deg_to_rad(26.0), 0.0, 0.0)
	# Braçadas alternadas: um braço à frente, outro puxando atrás.
	_tgt.shoulder_l = Vector3(deg_to_rad(-120.0) + sin(stroke) * 0.85 * power,
		0.0, deg_to_rad(28.0))
	_tgt.shoulder_r = Vector3(deg_to_rad(-120.0) + sin(stroke + PI) * 0.85 * power,
		0.0, deg_to_rad(-28.0))
	_tgt.elbow_l = Vector3(0.55 + maxf(0.0, sin(stroke)) * 0.7, 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.55 + maxf(0.0, sin(stroke + PI)) * 0.7, 0.0, 0.0)
	_tgt.wrist_l = Vector3(0.15, 0.0, 0.0)
	_tgt.wrist_r = Vector3(0.15, 0.0, 0.0)
	# Pernadas curtas e rápidas.
	var kick := sin(_phase * 2.4)
	_tgt.hip_l = Vector3(-0.10 + kick * 0.28 * power, 0.0, 0.0)
	_tgt.hip_r = Vector3(-0.10 - kick * 0.28 * power, 0.0, 0.0)
	_tgt.knee_l = Vector3(-0.35 - maxf(0.0, kick) * 0.45, 0.0, 0.0)
	_tgt.knee_r = Vector3(-0.35 - maxf(0.0, -kick) * 0.45, 0.0, 0.0)
	_tgt.ankle_l = Vector3(0.25, 0.0, 0.0)
	_tgt.ankle_r = Vector3(0.25, 0.0, 0.0)
	_bob = 0.0


## Agachamento cotidiano: joelho esquerdo (perna de apoio) abre para fora,
## joelho direito vai para frente. Tronco inclina levemente.
func _apply_crouch(c: float) -> void:
	# Perna de apoio (esquerda): quadril abduz (joelho para fora) e flete menos.
	_tgt.hip_l += Vector3(0.55 * c, 0.0, 0.42 * c)
	_tgt.knee_l += Vector3(-0.75 * c, 0.0, -0.15 * c)
	_tgt.ankle_l += Vector3(0.35 * c, 0.0, 0.10 * c)
	# Perna direita: joelho para frente, flexão maior.
	_tgt.hip_r += Vector3(0.95 * c, 0.0, -0.06 * c)
	_tgt.knee_r += Vector3(-1.35 * c, 0.0, 0.0)
	_tgt.ankle_r += Vector3(0.55 * c, 0.0, 0.0)
	# Tronco inclina à frente e levemente para o lado do apoio.
	_tgt.spine += Vector3(deg_to_rad(-16.0) * c, 0.0, deg_to_rad(-5.0) * c)
	_tgt.head += Vector3(deg_to_rad(12.0) * c, 0.0, 0.0)
	# Braços relaxados à frente, cotovelos levemente dobrados.
	_tgt.shoulder_l += Vector3(0.25 * c, 0.0, 0.10 * c)
	_tgt.shoulder_r += Vector3(0.25 * c, 0.0, -0.10 * c)
	_tgt.elbow_l += Vector3(0.45 * c, 0.0, 0.0)
	_tgt.elbow_r += Vector3(0.45 * c, 0.0, 0.0)


## Pulo: pernas dobram, uma perna à frente e outra atrás, braços sobem para
## dar impulso. (Usado na subida do salto.)
func _apply_jump_air() -> void:
	_tgt.hip_l = Vector3(0.62, 0.0, 0.08)   # perna esquerda à frente
	_tgt.knee_l = Vector3(-0.75, 0.0, 0.0)
	_tgt.ankle_l = Vector3(0.25, 0.0, 0.0)
	_tgt.hip_r = Vector3(-0.32, 0.0, -0.06)  # perna direita atrás
	_tgt.knee_r = Vector3(-0.95, 0.0, 0.0)
	_tgt.ankle_r = Vector3(-0.15, 0.0, 0.0)
	# Braços sobem à frente (impulso), sem cruzar atrás.
	_tgt.shoulder_l = Vector3(-1.15, 0.0, 0.20)
	_tgt.shoulder_r = Vector3(-1.15, 0.0, -0.20)
	_tgt.elbow_l = Vector3(0.55, 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.55, 0.0, 0.0)
	_tgt.spine = Vector3(deg_to_rad(-6.0), 0.0, 0.0)


## Queda: braços abertos para os lados e à frente (equilíbrio), NÃO atrás.
## Pernas afastadas e levemente dobradas, uma à frente e outra atrás.
func _apply_fall() -> void:
	# Braços para os lados e um pouco à frente — nada de cruzar atrás.
	_tgt.shoulder_l = Vector3(-0.35, 0.0, 0.75)
	_tgt.shoulder_r = Vector3(-0.35, 0.0, -0.75)
	_tgt.elbow_l = Vector3(0.55, 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.55, 0.0, 0.0)
	_tgt.wrist_l = Vector3(0.0, 0.0, 0.0)
	_tgt.wrist_r = Vector3(0.0, 0.0, 0.0)
	# Pernas: uma à frente, outra atrás, joelhos levemente dobrados.
	_tgt.hip_l = Vector3(0.30, 0.0, 0.10)
	_tgt.knee_l = Vector3(-0.45, 0.0, 0.0)
	_tgt.ankle_l = Vector3(0.20, 0.0, 0.0)
	_tgt.hip_r = Vector3(-0.18, 0.0, -0.10)
	_tgt.knee_r = Vector3(-0.30, 0.0, 0.0)
	_tgt.ankle_r = Vector3(0.0, 0.0, 0.0)
	_tgt.spine = Vector3(deg_to_rad(4.0), 0.0, 0.0)
	_tgt.head = Vector3(deg_to_rad(6.0), 0.0, 0.0)


func _pose_traversal(kind: String, t: float, phase: String) -> void:
	match kind:
		"low":
			_pose_low_vault(t)
		"medium":
			_pose_medium_vault(t)
		"high":
			_pose_high_climb(t, phase)


## Obstáculo baixo: salto simples com impulso das pernas e aterrissagem.
func _pose_low_vault(t: float) -> void:
	var s := sin(t * PI)
	# Impulso: pernas dobram e estendem, uma à frente e outra atrás.
	_tgt.hip_l = Vector3(0.85 * s, 0.0, 0.10 * s)
	_tgt.knee_l = Vector3(-1.05 * s, 0.0, 0.0)
	_tgt.ankle_l = Vector3(0.30 * s, 0.0, 0.0)
	_tgt.hip_r = Vector3(-0.35 * s, 0.0, -0.08 * s)
	_tgt.knee_r = Vector3(-0.70 * s, 0.0, 0.0)
	_tgt.ankle_r = Vector3(-0.10 * s, 0.0, 0.0)
	# Braços sobem para o impulso e descem na aterrissagem.
	_tgt.shoulder_l = Vector3(-1.0 * s, 0.0, 0.25)
	_tgt.shoulder_r = Vector3(-1.0 * s, 0.0, -0.25)
	_tgt.elbow_l = Vector3(0.5 + 0.3 * (1.0 - s), 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.5 + 0.3 * (1.0 - s), 0.0, 0.0)
	_tgt.spine = Vector3(deg_to_rad(-12.0) * s, 0.0, 0.0)


## Obstáculo médio: parkour com UM braço. As PERNAS varrem para a ESQUERDA
## (trajetória preservada). Pela regra (braço oposto às pernas), o braço de
## apoio é o DIREITO. O corpo inclina para o lado das pernas (esquerda).
func _pose_medium_vault(t: float) -> void:
	var reach := smoothstep(0.0, 0.30, t)     # aproxima e estende o braço
	var plant := smoothstep(0.20, 0.55, t)    # apoia a mão e sobe
	var sweep := smoothstep(0.45, 0.85, t)    # pernas varrem para o lado
	var recover := smoothstep(0.80, 1.0, t)   # recupera a postura

	# Braço DIREITO de apoio: estende à frente e desce sobre o obstáculo.
	_tgt.shoulder_r = Vector3(lerpf(0.0, -1.5, reach) + 1.6 * recover, 0.0, -0.30 * reach)
	_tgt.elbow_r = Vector3(lerpf(0.2, 0.10, reach) + 0.7 * recover, 0.0, 0.0)
	_tgt.wrist_r = Vector3(-0.35 * reach, 0.0, 0.0)
	# Braço ESQUERDO de equilíbrio: abre para o lado oposto.
	_tgt.shoulder_l = Vector3(lerpf(0.0, -0.3, plant), 0.0, 0.9 * plant)
	_tgt.elbow_l = Vector3(0.7, 0.0, 0.0)

	# Corpo inclina para a ESQUERDA (lado das pernas / oposto ao apoio direito).
	_tgt.spine = Vector3(deg_to_rad(-18.0) * sin(t * PI), 0.0, deg_to_rad(-22.0) * plant * (1.0 - recover))
	_tgt.head = Vector3(deg_to_rad(10.0) * sin(t * PI), 0.0, deg_to_rad(8.0) * plant)

	# Pernas: impulso e varredura lateral para a esquerda (PRESERVADO).
	# Perna esquerda (impulso) sobe primeiro; direita varre por cima.
	_tgt.hip_l = Vector3(lerpf(0.1, 1.35, plant) - 0.9 * recover, 0.0, -0.55 * sweep)
	_tgt.knee_l = Vector3(lerpf(-0.2, -1.45, plant) + 0.8 * recover, 0.0, 0.0)
	_tgt.ankle_l = Vector3(0.3 * plant, 0.0, 0.0)
	_tgt.hip_r = Vector3(lerpf(0.0, 1.0, sweep) - 0.5 * recover, 0.0, -0.75 * sweep)
	_tgt.knee_r = Vector3(lerpf(-0.1, -1.15, sweep) + 0.6 * recover, 0.0, 0.0)
	_tgt.ankle_r = Vector3(0.2 * sweep, 0.0, 0.0)


## Obstáculo alto: pula, agarra a borda, PENDURA (phase "hang"), depois sobe
## (phase "climb") empurrando os pés na parede, ou solta.
func _pose_high_climb(t: float, phase: String) -> void:
	match phase:
		"hang":
			_pose_hang()
		"vault":
			_pose_high_vault(t)
		"climb":
			_pose_high_vault(t)
		_:
			# approach: estende os dois braços para agarrar a borda.
			var grab := smoothstep(0.0, 0.6, t)
			_tgt.shoulder_l = Vector3(lerpf(0.0, -2.5, grab), 0.0, 0.20)
			_tgt.shoulder_r = Vector3(lerpf(0.0, -2.5, grab), 0.0, -0.20)
			_tgt.elbow_l = Vector3(lerpf(0.3, 0.25, grab), 0.0, 0.0)
			_tgt.elbow_r = Vector3(lerpf(0.3, 0.25, grab), 0.0, 0.0)
			_tgt.wrist_l = Vector3(-0.45 * grab, 0.0, 0.0)
			_tgt.wrist_r = Vector3(-0.45 * grab, 0.0, 0.0)
			# Pernas recolhem para o salto.
			_tgt.hip_l = Vector3(0.55 * grab, 0.0, 0.08)
			_tgt.knee_l = Vector3(-0.8 * grab, 0.0, 0.0)
			_tgt.hip_r = Vector3(0.40 * grab, 0.0, -0.08)
			_tgt.knee_r = Vector3(-0.7 * grab, 0.0, 0.0)
			_tgt.spine = Vector3(deg_to_rad(-10.0) * grab, 0.0, 0.0)
			_tgt.head = Vector3(deg_to_rad(14.0) * grab, 0.0, 0.0)


## Pose de pendurado: dois braços acima segurando a borda, corpo estendido,
## pernas levemente dobradas balançando.
func _pose_hang() -> void:
	_tgt.shoulder_l = Vector3(-2.75, 0.0, 0.12)
	_tgt.shoulder_r = Vector3(-2.75, 0.0, -0.12)
	_tgt.elbow_l = Vector3(0.20, 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.20, 0.0, 0.0)
	_tgt.wrist_l = Vector3(-0.5, 0.0, 0.0)
	_tgt.wrist_r = Vector3(-0.5, 0.0, 0.0)
	# Corpo pendurado, pernas para baixo, joelhos levemente dobrados.
	_tgt.hip_l = Vector3(0.18, 0.0, 0.06)
	_tgt.knee_l = Vector3(-0.45, 0.0, 0.0)
	_tgt.hip_r = Vector3(0.12, 0.0, -0.06)
	_tgt.knee_r = Vector3(-0.35, 0.0, 0.0)
	_tgt.ankle_l = Vector3(-0.15, 0.0, 0.0)
	_tgt.ankle_r = Vector3(-0.15, 0.0, 0.0)
	_tgt.spine = Vector3(deg_to_rad(2.0), 0.0, 0.0)
	_tgt.head = Vector3(deg_to_rad(-8.0), 0.0, 0.0)


## Subida por parkour a partir do pendurado: puxa com os dois braços, transfere
## o apoio para o braço DIREITO e projeta as pernas para a ESQUERDA (regra:
## braço de apoio oposto ao lado das pernas), eleva o quadril, passa as pernas
## por cima, solta a cerca e projeta o corpo para frente para aterrissar.
## (NÃO é escalada: começa pendurado e termina com varredura lateral.)
func _pose_high_vault(t: float) -> void:
	var pull := smoothstep(0.0, 0.30, t)       # puxa com os dois braços
	var transfer := smoothstep(0.25, 0.55, t)  # transfere p/ o braço direito
	var sweep := smoothstep(0.45, 0.85, t)     # pernas varrem para a esquerda
	var recover := smoothstep(0.80, 1.0, t)    # solta e projeta à frente

	# Braço DIREITO de apoio (sustenta o corpo na transferência).
	_tgt.shoulder_r = Vector3(lerpf(-2.75, -1.3, pull) + 1.5 * recover, 0.0, -0.15)
	_tgt.elbow_r = Vector3(lerpf(0.2, 1.7, pull) - 1.3 * recover, 0.0, 0.0)
	_tgt.wrist_r = Vector3(-0.3 * transfer, 0.0, 0.0)
	# Braço ESQUERDO solta após a transferência e abre para equilíbrio.
	_tgt.shoulder_l = Vector3(lerpf(-2.75, -1.3, pull) + 1.9 * transfer, 0.0, 0.9 * transfer)
	_tgt.elbow_l = Vector3(lerpf(0.2, 1.7, pull) + 0.4 * transfer, 0.0, 0.0)

	# Corpo inclina para a ESQUERDA (lado das pernas / oposto ao apoio direito).
	_tgt.spine = Vector3(deg_to_rad(-22.0) * pull + deg_to_rad(10.0) * recover, 0.0, deg_to_rad(-24.0) * sweep * (1.0 - recover))
	_tgt.head = Vector3(deg_to_rad(12.0) * pull, 0.0, deg_to_rad(8.0) * sweep)

	# Pernas: sobem e varrem para a ESQUERDA (oposto ao braço direito de apoio).
	_tgt.hip_l = Vector3(lerpf(0.18, 1.35, transfer) - 0.9 * recover, 0.0, -0.55 * sweep)
	_tgt.knee_l = Vector3(lerpf(-0.45, -1.45, transfer) + 0.8 * recover, 0.0, 0.0)
	_tgt.ankle_l = Vector3(0.3 * transfer, 0.0, 0.0)
	_tgt.hip_r = Vector3(lerpf(0.12, 1.0, sweep) - 0.5 * recover, 0.0, -0.75 * sweep)
	_tgt.knee_r = Vector3(lerpf(-0.35, -1.15, sweep) + 0.6 * recover, 0.0, 0.0)
	_tgt.ankle_r = Vector3(0.2 * sweep, 0.0, 0.0)


## Subida automática de degrau: a perna que lidera (step_foot) sobe e apoia no
## degrau, o corpo transfere o peso e a perna de trás empurra. O tronco
## inclina levemente para frente e os braços acompanham o equilíbrio.
## `t` percorre 0..1 durante a subida.
func _apply_step_up(t: float, step_foot: int) -> void:
	# Fase da perna que sobe: sobe (0-0.5), apoia (0.5-0.8), recupera (0.8-1).
	var lift := smoothstep(0.0, 0.45, t)
	var plant := smoothstep(0.35, 0.75, t)
	var recover := smoothstep(0.75, 1.0, t)
	var lift_amt := (lift - recover)  # 0 → 1 → 0

	# Pernas: esquerda = step_foot 0, direita = step_foot 1.
	var lead_hip := 1.15 * lift_amt
	var lead_knee := -1.55 * lift_amt
	var lead_ankle := 0.45 * lift_amt
	# Perna de apoio: empurra o corpo (estende), depois volta ao neutro.
	var trail_hip := -0.35 * plant * (1.0 - recover)
	var trail_knee := -0.55 * plant * (1.0 - recover)
	var trail_ankle := 0.25 * plant * (1.0 - recover)

	if step_foot == 0:
		_tgt.hip_l = Vector3(lead_hip, 0.0, 0.05 * lift_amt)
		_tgt.knee_l = Vector3(lead_knee, 0.0, 0.0)
		_tgt.ankle_l = Vector3(lead_ankle, 0.0, 0.0)
		_tgt.hip_r = Vector3(trail_hip, 0.0, -0.05 * plant)
		_tgt.knee_r = Vector3(trail_knee, 0.0, 0.0)
		_tgt.ankle_r = Vector3(trail_ankle, 0.0, 0.0)
	else:
		_tgt.hip_r = Vector3(lead_hip, 0.0, -0.05 * lift_amt)
		_tgt.knee_r = Vector3(lead_knee, 0.0, 0.0)
		_tgt.ankle_r = Vector3(lead_ankle, 0.0, 0.0)
		_tgt.hip_l = Vector3(trail_hip, 0.0, 0.05 * plant)
		_tgt.knee_l = Vector3(trail_knee, 0.0, 0.0)
		_tgt.ankle_l = Vector3(trail_ankle, 0.0, 0.0)

	# Tronco inclina à frente ao subir e volta ao neutro ao concluir.
	_tgt.spine = Vector3(deg_to_rad(-14.0) * lift_amt, 0.0, 0.0)
	_tgt.head = Vector3(deg_to_rad(8.0) * lift_amt, 0.0, 0.0)
	# Braços: leve contrabalanço (o braço oposto à perna que sobe avança).
	var arm_swing := 0.35 * lift_amt
	if step_foot == 0:
		_tgt.shoulder_r = Vector3(-arm_swing, 0.0, deg_to_rad(-8.0))
		_tgt.shoulder_l = Vector3(arm_swing * 0.4, 0.0, deg_to_rad(8.0))
	else:
		_tgt.shoulder_l = Vector3(-arm_swing, 0.0, deg_to_rad(8.0))
		_tgt.shoulder_r = Vector3(arm_swing * 0.4, 0.0, deg_to_rad(-8.0))
	_tgt.elbow_l = Vector3(0.45, 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.45, 0.0, 0.0)
	_bob = -0.02 * lift_amt


## Descida automática de degrau: a perna que lidera (step_foot) desce primeiro
## e procura o degrau de baixo, o corpo transfere o peso e a perna de trás
## acompanha. A alternância é a MESMA da subida (esquerda/direita a cada
## degrau). `t` percorre 0..1 durante a descida.
func _apply_step_down(t: float, step_foot: int) -> void:
	# Fase da perna que desce: procura o degrau (0-0.45), apoia (0.45-0.75),
	# recupera (0.75-1). O tronco inclina levemente para frente (equilíbrio).
	var reach := smoothstep(0.0, 0.45, t)
	var plant := smoothstep(0.35, 0.75, t)
	var recover := smoothstep(0.75, 1.0, t)
	var reach_amt := (reach - recover)  # 0 → 1 → 0

	# Perna líder estende à frente/para baixo procurando o apoio.
	var lead_hip := 0.65 * reach_amt
	var lead_knee := -0.35 * reach_amt
	var lead_ankle := -0.15 * reach_amt
	# Perna de trás empurra o corpo e acompanha.
	var trail_hip := -0.25 * plant * (1.0 - recover)
	var trail_knee := -0.65 * plant * (1.0 - recover)
	var trail_ankle := 0.20 * plant * (1.0 - recover)

	if step_foot == 0:
		_tgt.hip_l = Vector3(lead_hip, 0.0, 0.05 * reach_amt)
		_tgt.knee_l = Vector3(lead_knee, 0.0, 0.0)
		_tgt.ankle_l = Vector3(lead_ankle, 0.0, 0.0)
		_tgt.hip_r = Vector3(trail_hip, 0.0, -0.05 * plant)
		_tgt.knee_r = Vector3(trail_knee, 0.0, 0.0)
		_tgt.ankle_r = Vector3(trail_ankle, 0.0, 0.0)
	else:
		_tgt.hip_r = Vector3(lead_hip, 0.0, -0.05 * reach_amt)
		_tgt.knee_r = Vector3(lead_knee, 0.0, 0.0)
		_tgt.ankle_r = Vector3(lead_ankle, 0.0, 0.0)
		_tgt.hip_l = Vector3(trail_hip, 0.0, 0.05 * plant)
		_tgt.knee_l = Vector3(trail_knee, 0.0, 0.0)
		_tgt.ankle_l = Vector3(trail_ankle, 0.0, 0.0)

	# Tronco inclina levemente à frente para estabilizar a descida.
	_tgt.spine = Vector3(deg_to_rad(-8.0) * reach_amt, 0.0, 0.0)
	_tgt.head = Vector3(deg_to_rad(5.0) * reach_amt, 0.0, 0.0)
	# Braços: leve contrabalanço (o braço oposto à perna líder avança).
	var arm_swing := 0.30 * reach_amt
	if step_foot == 0:
		_tgt.shoulder_r = Vector3(-arm_swing, 0.0, deg_to_rad(-8.0))
		_tgt.shoulder_l = Vector3(arm_swing * 0.4, 0.0, deg_to_rad(8.0))
	else:
		_tgt.shoulder_l = Vector3(-arm_swing, 0.0, deg_to_rad(8.0))
		_tgt.shoulder_r = Vector3(arm_swing * 0.4, 0.0, deg_to_rad(-8.0))
	_tgt.elbow_l = Vector3(0.45, 0.0, 0.0)
	_tgt.elbow_r = Vector3(0.45, 0.0, 0.0)
	_bob = -0.02 * reach_amt


## True quando a perna ESQUERDA está à frente no ciclo de locomoção atual.
func left_leg_forward() -> bool:
	return _left_leg_forward


func reset_animation() -> void:
	_phase = 0.0
	_crouch_blend = 0.0
	_air_blend = 0.0
	_exhausted_blend = 0.0
	_bob = 0.0
	if _rig != null:
		_rig.reset_pose()
		for jn in _rig.joint_names():
			var j := _rig.get_joint(jn)
			if j != null:
				_cur[jn] = j.rotation
