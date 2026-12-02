extends Node
class_name TraversalController
## Executa transposições de obstáculo de forma suave (sem teletransporte).
##
## Tipos:
##  - low    : salto simples por cima.
##  - medium : parkour com UM braço (apoio esquerdo; corpo inclina à direita).
##  - high   : pula, AGARRA a borda, fica PENDURADO (fase "hang"). Um segundo
##             "Espaço" executa o parkour (fase "vault"): puxa, transfere o
##             apoio para um braço, projeta as pernas para o lado oposto, passa
##             a cerca e aterrissa do outro lado. "Ctrl"/"S" solta.
##             Sem deslocamentos instantâneos.
##
## A validação (espaço, piso, resistência) é feita ANTES pelo PlayerController
## via ObstacleDetector. Aqui só se executa a trajetória.

signal traversal_started(kind: String)
signal phase_changed(phase: String)
signal traversal_finished(kind: String)
signal traversal_cancelled(kind: String, reason: String)

enum Phase { NONE, APPROACH, HANG, VAULT }

## Queda vertical (pés -> mãos) quando pendurado. Distância do topo da borda
## até os pés com os braços esticados para cima (~2,05 m no rig de 1,80 m).
const HANG_DROP := 2.05

@export var low_duration: float = 0.42
@export var medium_duration: float = 0.62
@export var high_grab_duration: float = 0.45
@export var high_vault_duration: float = 0.95

var active: bool = false
var kind: String = ""
var phase: int = Phase.NONE
var progress: float = 0.0

var _body: CharacterBody3D
var _config: MovementConfig
var _duration: float = 0.4
var _elapsed: float = 0.0
var _points: PackedVector3Array = PackedVector3Array()
var _hang_position: Vector3 = Vector3.ZERO
var _top_point: Vector3 = Vector3.ZERO
var _landing: Vector3 = Vector3.ZERO
var _forward: Vector3 = Vector3.ZERO


func setup(body: CharacterBody3D, config: MovementConfig) -> void:
	_body = body
	_config = config


func phase_name() -> String:
	match phase:
		Phase.APPROACH:
			return "approach"
		Phase.HANG:
			return "hang"
		Phase.VAULT:
			return "vault"
		_:
			return ""


## True se está pendurado numa borda aguardando o jogador.
func is_hanging() -> bool:
	return active and phase == Phase.HANG


## Inicia a transposição. Retorna false se não houver como executar.
func start(info: Dictionary) -> bool:
	if active or _body == null:
		return false
	if not info.get("can_traverse", false):
		traversal_cancelled.emit(str(info.get("kind", "none")), str(info.get("reason", "invalido")))
		return false

	kind = str(info.get("kind", "low"))
	var start_pos := _body.global_position
	_top_point = info.get("top_point", start_pos)
	_landing = info.get("landing_point", start_pos)
	_forward = info.get("forward", -_body.global_transform.basis.z)
	_forward.y = 0.0
	if _forward.length_squared() < 0.0001:
		_forward = Vector3(0, 0, -1)
	_forward = _forward.normalized()

	match kind:
		"low":
			_duration = low_duration
			_points = _build_low_path(start_pos, _top_point, _landing, _forward)
			phase = Phase.APPROACH
		"medium":
			_duration = medium_duration
			_points = _build_medium_path(start_pos, _top_point, _landing, _forward)
			phase = Phase.APPROACH
		"high":
			# Fase 1: pula e agarra a borda, terminando pendurado.
			_duration = high_grab_duration
			_hang_position = _compute_hang_position()
			_points = PackedVector3Array([start_pos, _hang_position])
			phase = Phase.APPROACH
		_:
			traversal_cancelled.emit(kind, "tipo_desconhecido")
			return false

	if _points.size() < 2:
		traversal_cancelled.emit(kind, "trajetoria_vazia")
		return false

	active = true
	progress = 0.0
	_elapsed = 0.0
	traversal_started.emit(kind)
	phase_changed.emit(phase_name())
	return true


## Avança a transposição. Retorna true enquanto estiver ativa.
func tick(delta: float) -> bool:
	if not active:
		return false

	# Pendurado: aguarda o jogador (não avança sozinho).
	if phase == Phase.HANG:
		if _body != null:
			_body.global_position = _hang_position
			_body.velocity = Vector3.ZERO
		return true

	_elapsed += delta
	progress = clampf(_elapsed / _duration, 0.0, 1.0)
	var pos := _sample_path(progress)
	if _body != null:
		_body.global_position = pos
		_body.velocity = Vector3.ZERO

	if progress >= 1.0:
		_on_segment_end()
	return active


func _on_segment_end() -> void:
	if kind == "high" and phase == Phase.APPROACH:
		# Chegou a agarrar: entra em pendurado e espera o jogador.
		phase = Phase.HANG
		progress = 0.0
		_elapsed = 0.0
		if _body != null:
			_body.global_position = _hang_position
			_body.velocity = Vector3.ZERO
		phase_changed.emit("hang")
		return
	_finish()


## Chamado pelo PlayerController ao pressionar "Espaço" pendurado: executa o
## parkour que ultrapassa a cerca (não é escalada).
func request_climb() -> bool:
	if not active or kind != "high" or phase != Phase.HANG:
		return false
	phase = Phase.VAULT
	progress = 0.0
	_elapsed = 0.0
	_duration = high_vault_duration
	_points = _build_high_vault_path(_hang_position, _top_point, _landing, _forward)
	phase_changed.emit("vault")
	return true


## Chamado ao soltar (Ctrl/S/Espaço): cancela e deixa o corpo cair.
func request_drop() -> void:
	if not active:
		return
	var was_hang := phase == Phase.HANG
	var finished_kind := kind
	active = false
	phase = Phase.NONE
	kind = ""
	progress = 0.0
	if was_hang:
		traversal_cancelled.emit("high", "solto")
	else:
		traversal_cancelled.emit(finished_kind, "cancelado")


func cancel(reason: String = "cancelado") -> void:
	if not active:
		return
	active = false
	var finished_kind := kind
	kind = ""
	phase = Phase.NONE
	progress = 0.0
	traversal_cancelled.emit(finished_kind, reason)


func _finish() -> void:
	active = false
	var finished_kind := kind
	kind = ""
	phase = Phase.NONE
	progress = 0.0
	traversal_finished.emit(finished_kind)


## Interpolação suave (smoothstep) ao longo de uma polilinha.
func _sample_path(t: float) -> Vector3:
	if _points.size() == 1:
		return _points[0]
	var eased := t * t * (3.0 - 2.0 * t)
	var total_segments := _points.size() - 1
	var scaled := eased * float(total_segments)
	var idx := clampi(int(floor(scaled)), 0, total_segments - 1)
	var local := scaled - float(idx)
	return _points[idx].lerp(_points[idx + 1], local)


func _right() -> Vector3:
	return _forward.cross(Vector3.UP).normalized()


func _build_low_path(start: Vector3, top: Vector3, landing: Vector3, forward: Vector3) -> PackedVector3Array:
	var apex := top + Vector3(0.0, 0.20, 0.0) + forward * 0.10
	return PackedVector3Array([start, apex, landing])


func _build_medium_path(start: Vector3, top: Vector3, landing: Vector3, forward: Vector3) -> PackedVector3Array:
	# Apoio da mão no topo; corpo sobe e desloca para a direita (oposto ao
	# braço esquerdo de apoio), depois aterrissa.
	var right := _right()
	var plant: Vector3 = top + Vector3(0.0, -0.15, 0.0) - forward * 0.10
	var over: Vector3 = Vector3(landing.x, top.y + 0.25, landing.z) + right * 0.28
	return PackedVector3Array([start, plant, over, landing])


## Posição (pés) quando pendurado: logo à frente da face, mãos na borda.
func _compute_hang_position() -> Vector3:
	var feet_y := _top_point.y - HANG_DROP
	# Fica encostado na face frontal, um pouco para trás do topo.
	var horizontal := _top_point - _forward * 0.30
	return Vector3(horizontal.x, feet_y, horizontal.z)


## Trajetória de parkour a partir do pendurado: puxa o corpo, eleva o quadril
## acima da cerca, varre as pernas para o lado oposto ao braço de apoio e
## aterrissa do outro lado. Sem escalada (não termina em cima do muro).
func _build_high_vault_path(hang: Vector3, top: Vector3, landing: Vector3, forward: Vector3) -> PackedVector3Array:
	var right := _right()  # lado direito anatômico (UP x forward)
	# 1) puxa o corpo para cima, quadril na altura da borda.
	var pull: Vector3 = Vector3(hang.x, top.y - 0.30, hang.z)
	# 2) quadril acima da cerca, deslocado para a ESQUERDA (oposto ao apoio
	#    direito) — as pernas varrem para o lado esquerdo.
	var over: Vector3 = Vector3(top.x, top.y + 0.35, top.z) - right * 0.30
	# 3) projeta o corpo para frente, sobre o outro lado.
	var clear: Vector3 = Vector3(landing.x, top.y + 0.10, landing.z) - right * 0.10
	# 4) aterrissa do outro lado.
	return PackedVector3Array([hang, pull, over, clear, landing])