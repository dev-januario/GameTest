extends Node3D
class_name ScenarioLights
## Iluminação real dos postes (pool de luzes) para o cenário experimental.
##
## O renderer Compatibility tem um orçamento baixo de luzes pontuais. Em vez de
## criar uma OmniLight3D por poste (20 luzes sempre ativas), mantemos um POOL
## fixo de luzes e as reatribuímos aos postes MAIS PRÓXIMOS do jogador a cada
## intervalo. Assim só o entorno visível é iluminado, com custo constante.
##
## As luzes são quentes (âmbar), coerentes com o difusor amarelo do poste, e
## só ficam acesas à noite (consulta o `DayNightCycle`).

const MAX_LIGHTS := 10
const LIGHT_RANGE := 16.0
const LIGHT_ENERGY := 2.2
const LIGHT_COLOR := Color(1.0, 0.86, 0.58)
const REFRESH_INTERVAL := 0.4
## Altura das luminárias em relação ao solo do poste (topo do braço).
const HEAD_HEIGHT := 7.15
## Distância extra do braço em direção à via (o difusor fica sobre a pista).
const HEAD_REACH := 2.6

var day_night: DayNightCycle

var _heads: Array[Vector3] = []
var _lights: Array[OmniLight3D] = []
var _player: Node3D
var _accum: float = 0.0


func setup(day_night_cycle: DayNightCycle) -> void:
	day_night = day_night_cycle
	_collect_heads()
	_build_pool()
	set_process(true)


## Posição de cada luminária (sobre a via, na ponta do braço).
func _collect_heads() -> void:
	_heads.clear()
	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		var dir: Vector2 = (spec["dir"] as Vector2).normalized()
		var gy := _ground_y(p)
		var head := Vector3(p.x + dir.x * HEAD_REACH, gy + HEAD_HEIGHT,
			p.y + dir.y * HEAD_REACH)
		_heads.append(head)


func _ground_y(p: Vector2) -> float:
	var ax := absf(p.x)
	var az := absf(p.y)
	if az >= ScenarioPlan.AVE_CARRIAGE_OUTER and az <= ScenarioPlan.AVE_HALF:
		return ScenarioPlan.CURB_H
	if ax >= 6.0 and ax <= 8.0 and az >= ScenarioPlan.AVE_HALF:
		return ScenarioPlan.CURB_H
	return 0.0


func _build_pool() -> void:
	if _heads.is_empty():
		return
	var n := mini(MAX_LIGHTS, _heads.size())
	for i in n:
		var l := OmniLight3D.new()
		l.name = "LampLight_%d" % i
		l.light_color = LIGHT_COLOR
		l.light_energy = LIGHT_ENERGY
		l.omni_range = LIGHT_RANGE
		l.omni_attenuation = 1.1
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)
	_refresh(true)


func _process(delta: float) -> void:
	if _lights.is_empty():
		return
	_accum += delta
	if _accum >= REFRESH_INTERVAL:
		_accum = 0.0
		_refresh(false)


## `is_night` a partir do horário do ciclo dia/noite (independe de rótulos).
func _is_night() -> bool:
	if day_night == null:
		return false
	var h := day_night.current_hour()
	return h < 6.5 or h >= 17.5


func _refresh(force: bool) -> void:
	if _lights.is_empty():
		return
	var night := _is_night()
	if not night:
		# De dia as luzes ficam apagadas; nada a reatribuir.
		for l in _lights:
			l.visible = false
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var pp := _player.global_position
	# Ordena as luminárias pela distância ao jogador e liga as N mais próximas.
	var order: Array[int] = []
	for i in _heads.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _heads[a].distance_squared_to(pp) < _heads[b].distance_squared_to(pp))
	for i in _lights.size():
		var l := _lights[i]
		if i < order.size():
			var hp := _heads[order[i]]
			l.global_position = hp
			l.visible = hp.distance_to(pp) < 120.0
		else:
			l.visible = false


## Quantas luzes estão ativas agora (para testes/depuração).
func active_light_count() -> int:
	var c := 0
	for l in _lights:
		if l.visible:
			c += 1
	return c


func head_count() -> int:
	return _heads.size()