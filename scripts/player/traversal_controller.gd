extends Node
class_name TraversalController
## Executa transposições de obstáculo de forma suave (sem teletransporte).
##
## O PlayerController detecta e valida o obstáculo com o ObstacleDetector e,
## se possível, chama `start()`. Este controlador então move o corpo ao longo
## de uma trajetória pré-calculada durante alguns décimos de segundo, emitindo
## sinais de progresso para a animação. A validação (espaço, piso, resistência)
## é feita ANTES de começar, garantindo que o corpo não atravesse geometria.

signal traversal_started(kind: String)
signal traversal_finished(kind: String)
signal traversal_cancelled(kind: String, reason: String)

## Duração de cada tipo de transposição (s).
@export var low_duration: float = 0.38
@export var medium_duration: float = 0.52
@export var high_duration: float = 0.90

var active: bool = false
var kind: String = ""
var progress: float = 0.0

var _body: CharacterBody3D
var _config: MovementConfig
var _duration: float = 0.4
var _elapsed: float = 0.0
var _points: PackedVector3Array = PackedVector3Array()


func setup(body: CharacterBody3D, config: MovementConfig) -> void:
	_body = body
	_config = config


## Inicia a transposição usando o resultado do ObstacleDetector.
## Retorna false se não houver como executar.
func start(info: Dictionary) -> bool:
	if active or _body == null:
		return false
	if not info.get("can_traverse", false):
		traversal_cancelled.emit(str(info.get("kind", "none")), str(info.get("reason", "invalido")))
		return false

	kind = str(info.get("kind", "low"))
	var start_pos := _body.global_position
	var top_point: Vector3 = info.get("top_point", start_pos)
	var landing: Vector3 = info.get("landing_point", start_pos)
	var forward: Vector3 = info.get("forward", -_body.global_transform.basis.z)

	match kind:
		"low":
			_duration = low_duration
			_points = _build_low_path(start_pos, top_point, landing, forward)
		"medium":
			_duration = medium_duration
			_points = _build_medium_path(start_pos, top_point, landing, forward)
		"high":
			_duration = high_duration
			_points = _build_high_path(start_pos, top_point, landing, forward)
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
	return true


## Avança a transposição. Retorna true enquanto estiver ativa.
func tick(delta: float) -> bool:
	if not active:
		return false
	_elapsed += delta
	progress = clampf(_elapsed / _duration, 0.0, 1.0)
	var pos := _sample_path(progress)
	if _body != null:
		_body.global_position = pos
		_body.velocity = Vector3.ZERO
	if progress >= 1.0:
		_finish()
	return active


## Cancela (ex.: interrupção externa).
func cancel(reason: String = "cancelado") -> void:
	if not active:
		return
	active = false
	var finished_kind := kind
	kind = ""
	traversal_cancelled.emit(finished_kind, reason)


func _finish() -> void:
	active = false
	var finished_kind := kind
	kind = ""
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


func _build_low_path(start: Vector3, top: Vector3, landing: Vector3, forward: Vector3) -> PackedVector3Array:
	# Arco rápido por cima do obstáculo.
	var apex := top + Vector3(0.0, 0.25, 0.0) + forward * 0.15
	return PackedVector3Array([start, apex, landing])


func _build_medium_path(start: Vector3, top: Vector3, landing: Vector3, forward: Vector3) -> PackedVector3Array:
	# Apoio das mãos no topo, impulso e passagem para o outro lado.
	var hand: Vector3 = top + Vector3(0.0, 0.05, 0.0) - forward * 0.15
	var over: Vector3 = Vector3(landing.x, top.y + 0.30, landing.z)
	return PackedVector3Array([start, hand, over, landing])


func _build_high_path(start: Vector3, top: Vector3, landing: Vector3, forward: Vector3) -> PackedVector3Array:
	# Agarrar a borda, suspender, apoiar o corpo e passar para o outro lado.
	var grab: Vector3 = top + Vector3(0.0, -0.55, 0.0) - forward * 0.30
	var hang: Vector3 = top + Vector3(0.0, -0.15, 0.0) - forward * 0.28
	var mantle: Vector3 = top + Vector3(0.0, 0.05, 0.0)
	var over: Vector3 = Vector3(landing.x, top.y + 0.15, landing.z)
	return PackedVector3Array([start, grab, hang, mantle, over, landing])