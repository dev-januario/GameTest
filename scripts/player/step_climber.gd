extends Node
class_name StepClimber
## Subida automática de degraus baixos (calçadas, guias, escadas) para
## CharacterBody3D, sem exigir pulo e sem teletransporte.
##
## Como funciona:
##  1. O PlayerController só consulta quando o movimento horizontal foi
##     bloqueado (barato: uma comparação). Só então rodamos raycasts.
##  2. Um raio horizontal localiza a FACE do degrau e mede a distância até ela.
##  3. Um raio descendente, partindo acima da face, encontra a SUPERFÍCIE
##     SUPERIOR (o piso onde o pé vai apoiar).
##  4. O desnível precisa estar entre `step_min_height` e `step_height` e a
##     face precisa ser quase vertical (rampas são descartadas e seguem pelo
##     deslizamento normal do CharacterBody3D).
##  5. `test_move` confirma que a cápsula elevada avança sem colidir e um raio
##     vertical confirma que há espaço livre acima do destino.
##  6. A execução é interpolada em `duration`: primeiro o corpo SOBE (o pé
##     "apoia" no degrau), depois avança na direção original. A velocidade
##     horizontal é preservada, então o ritmo de caminhada/corrida continua.
##
## Escadas: como cada subida resolve exatamente um degrau e aterrissa no
## patamar seguinte, o próximo degrau é detectado no frame seguinte — a subida
## é degrau por degrau, nunca uma rampa nem um salto para o topo.
##
## DESCIDA (`try_start_descend`): usa raycasts descendentes para medir o piso
## atual e o piso um pouco à frente. A diferença entre eles é o desnível a
## descer; precisa estar entre `step_min_height` e `step_height` (acima disso é
## queda livre e a gravidade resolve). A execução avança primeiro (o pé alcança
## o degrau de baixo) e só então baixa o corpo gradualmente — nunca aplica força
## vertical negativa nem deixa o personagem despencar. Um degrau por vez,
## mantendo o contato dos pés e sem atravessar a geometria.
##
## VELOCIDADE: `_preserved_velocity` recebe a velocidade horizontal INTENCIONADA
## (a que o controlador estava aplicando), multiplicada por um fator de retenção
## por marcha (caminhada 100%, corrida ~85%, sprint ~75%). Assim a corrida
## continua durante a transposição e retorna suavemente ao valor normal ao sair
## do degrau — em vez de reaproveitar a velocidade já zerada pela colisão.
##
## Pernas: a perna que inicia a transposição é a que está à frente no ciclo da
## animação (evita alternância aleatória) e, a partir daí, alterna
## estritamente esquerda/direita a cada degrau — tanto na subida quanto na
## descida.

signal step_started(height: float, foot: int)
signal step_finished(height: float, foot: int)

## 0 = perna esquerda, 1 = perna direita.
const FOOT_LEFT := 0
const FOOT_RIGHT := 1

var active: bool = false
## Progresso da subida atual (0..1).
var progress: float = 0.0
## Perna que lidera a subida atual (FOOT_LEFT / FOOT_RIGHT).
var current_foot: int = FOOT_LEFT
## Altura do último degrau transposto (m).
var last_step_height: float = 0.0
## Quantos degraus foram transpostos desde o último reset.
var steps_completed: int = 0
## Quantos degraus foram DESCidos desde o último reset (diagnóstico/testes).
var steps_descended: int = 0

var _body: CharacterBody3D
var _shape: CollisionShape3D
var _config: MovementConfig

var _start: Vector3 = Vector3.ZERO
var _target: Vector3 = Vector3.ZERO
var _dir: Vector3 = Vector3.ZERO
var _rise: float = 0.0
var _advance: float = 0.0
var _duration: float = 0.15
var _elapsed: float = 0.0
var _preserved_velocity: Vector3 = Vector3.ZERO
var _cooldown: float = 0.0
var _time_since_step: float = 1000.0
var _next_foot: int = FOOT_LEFT
var _foot_seeded: bool = false
## True quando a transição atual é uma DESCIDA.
var _descending: bool = false


func setup(body: CharacterBody3D, shape: CollisionShape3D, config: MovementConfig) -> void:
	_body = body
	_shape = shape
	_config = config


func is_active() -> bool:
	return active


## True se a transição atual é uma descida (para animação/HUD).
func is_descending() -> bool:
	return active and _descending


## Tenta iniciar uma SUBIDA na direção `forward`.
## `velocity` é a velocidade horizontal INTENCIONADA (aplicada antes do
## bloqueio); `retention` é o fator de retenção da marcha (1,0 = sem perda).
## `left_leg_forward` informa qual perna está à frente no ciclo da animação.
## Retorna true se a subida começou.
func try_start(forward: Vector3, velocity: Vector3, left_leg_forward: bool,
		retention: float = 1.0) -> bool:
	if active or _body == null or _config == null:
		return false
	var speed := Vector2(velocity.x, velocity.z).length()
	if _cooldown > 0.0 or speed < 0.15:
		return false

	var dir := forward
	dir.y = 0.0
	if dir.length_squared() < 0.000001:
		return false
	dir = dir.normalized()

	var origin := _body.global_position
	var radius: float = _radius()
	var space := _body.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_body.get_rid()]

	# 1) Face do degrau: raios horizontais em alturas baixas. A face precisa
	#    ser quase vertical (rampas têm normal.y alto e são ignoradas).
	var probe_len := radius + _config.step_probe_extra
	var face_hit: Dictionary = {}
	var heights: Array[float] = [0.05, _config.step_height * 0.5, _config.step_height * 0.9]
	for h in heights:
		var from := origin + Vector3.UP * h
		var to := from + dir * probe_len
		var hit := _ray(space, from, to, exclude)
		if hit.is_empty():
			continue
		if float(hit.normal.y) > _config.step_face_max_normal_y:
			# Superfície inclinada: é rampa, não degrau.
			return false
		face_hit = hit
		break
	if face_hit.is_empty():
		return false

	var face_point: Vector3 = face_hit.position

	# 2) Superfície superior: desce um raio um pouco à frente da face.
	var top_x := face_point.x + dir.x * 0.04
	var top_z := face_point.z + dir.z * 0.04
	var top_from := Vector3(top_x, origin.y + _config.step_height + 0.12, top_z)
	var top_to := Vector3(top_x, origin.y - 0.08, top_z)
	var top_hit := _ray(space, top_from, top_to, exclude)
	if top_hit.is_empty():
		return false
	if float(top_hit.normal.y) < _config.min_surface_normal_y:
		return false

	var rise: float = float(top_hit.position.y) - origin.y
	if rise < _config.step_min_height or rise > _config.step_height + 0.001:
		return false

	# 3) Quanto avançar: até logo depois da face (não até o centro do degrau,
	#    senão a cápsula saltaria para dentro do degrau seguinte em escadas).
	var face_distance := (face_point - origin).dot(dir)
	if face_distance < 0.0:
		face_distance = radius
	var advance := clampf(face_distance + _config.step_land_margin, 0.0,
		radius + _config.step_probe_extra)
	if advance < 0.02:
		return false

	# 4) Espaço livre: a cápsula elevada consegue avançar sem colidir?
	var clearance := 0.03
	var elevated := _body.global_transform.translated(Vector3.UP * (rise + clearance))
	if _body.test_move(elevated, dir * advance):
		return false

	# 5) Espaço livre acima do destino (teto).
	var height: float = _capsule_height()
	var target_y := origin.y + rise + 0.01
	var head_from := Vector3(origin.x + dir.x * advance, target_y + 0.05, origin.z + dir.z * advance)
	var head_to := Vector3(head_from.x, target_y + height + 0.05, head_from.z)
	if not _ray(space, head_from, head_to, exclude).is_empty():
		return false

	# 6) Inicia a execução suave.
	_start = origin
	_target = Vector3(origin.x + dir.x * advance, target_y, origin.z + dir.z * advance)
	_dir = dir
	_rise = rise
	_advance = advance
	_duration = clampf(advance / maxf(speed, 0.5),
		_config.step_min_duration, _config.step_max_duration)
	_elapsed = 0.0
	progress = 0.0
	_descending = false
	# PRESERVA a velocidade horizontal INTENCIONADA (não a já zerada pela
	# colisão), aplicando o fator de retenção da marcha (caminhada 100%,
	# corrida ~85%, sprint ~75%).
	_preserved_velocity = Vector3(dir.x * speed, 0.0, dir.z * speed) * clampf(retention, 0.0, 1.0)
	last_step_height = rise
	current_foot = _resolve_foot(left_leg_forward)
	active = true
	step_started.emit(rise, current_foot)
	return true


## Tenta iniciar uma DESCIDA na direção `forward` (um degrau por vez).
## `velocity` é a velocidade horizontal intencionada; `retention` é o fator de
## retenção da marcha. Retorna true se a descida começou.
func try_start_descend(forward: Vector3, velocity: Vector3, left_leg_forward: bool,
		retention: float = 1.0) -> bool:
	if active or _body == null or _config == null:
		return false
	if not _config.step_descend_enabled:
		return false
	var speed := Vector2(velocity.x, velocity.z).length()
	if _cooldown > 0.0 or speed < 0.15:
		return false

	var dir := forward
	dir.y = 0.0
	if dir.length_squared() < 0.000001:
		return false
	dir = dir.normalized()

	var origin := _body.global_position
	var radius: float = _radius()
	var space := _body.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_body.get_rid()]

	# 1) Piso ATUAL: raio descendente no corpo.
	var cur_hit := _ray(space, origin + Vector3.UP * (_config.step_height + 0.12),
		origin - Vector3.UP * (_config.step_height + 0.30), exclude)
	if cur_hit.is_empty():
		return false
	if float(cur_hit.normal.y) < _config.min_surface_normal_y:
		return false
	var cur_y: float = float(cur_hit.position.y)

	# 2) PRÉ-CHECAGEM barata: há borda logo à frente? Um único raio no bordo
	#    frontal da cápsula. Se o piso ali ainda é o atual, é terreno plano —
	#    sai sem o custo da varredura completa (importante em mundo aberto).
	var front_probe: float = radius * 0.6
	var fp_x := origin.x + dir.x * front_probe
	var fp_z := origin.z + dir.z * front_probe
	var fp_hit := _ray(space, Vector3(fp_x, origin.y + _config.step_height + 0.12, fp_z),
		Vector3(fp_x, origin.y - _config.step_height - 0.30, fp_z), exclude)
	if not fp_hit.is_empty() and float(fp_hit.position.y) > cur_y - _config.step_min_height:
		return false

	# 3) Localiza a BORDA: avança em pequenos passos até o piso atual "acabar"
	#    (cair pelo menos `step_min_height`). Isso mede a distância horizontal
	#    até a face do degrau, essencial para a cápsula conseguir se afastar
	#    dela ao descer (senão o corpo encosta na face e é empurrado de volta).
	var scan_max: float = radius + _config.step_probe_extra
	var scan_step: float = 0.05
	var edge_distance := -1.0
	var d := scan_step
	while d <= scan_max + 0.0001:
		var sx := origin.x + dir.x * d
		var sz := origin.z + dir.z * d
		var s_hit := _ray(space, Vector3(sx, origin.y + _config.step_height + 0.12, sz),
			Vector3(sx, origin.y - _config.step_height - 0.30, sz), exclude)
		if s_hit.is_empty() or float(s_hit.position.y) < cur_y - _config.step_min_height:
			edge_distance = d
			break
		d += scan_step
	if edge_distance < 0.0:
		# Sem borda dentro do alcance: não é degrau.
		return false

	# 4) Quanto avançar: até a borda MAIS o raio da cápsula (para o corpo
	#    limpar a face do degrau) mais uma pequena folga. Um degrau por vez.
	var advance := edge_distance + radius + _config.step_land_margin
	var max_advance: float = radius + _config.step_probe_extra + radius
	if advance > max_advance:
		advance = max_advance

	# 5) Piso de DESTINO: raio descendente na posição final.
	var target_x := origin.x + dir.x * advance
	var target_z := origin.z + dir.z * advance
	var land_hit := _ray(space,
		Vector3(target_x, origin.y + _config.step_height + 0.12, target_z),
		Vector3(target_x, origin.y - _config.step_height - 0.30, target_z), exclude)
	if land_hit.is_empty():
		# Sem piso no destino: é queda livre, não degrau — a gravidade resolve.
		return false
	# O TOPO do degrau de destino precisa ser plano (normal.y alto): assim
	# rampas não disparam a descida (nelas o deslizamento normal resolve).
	if float(land_hit.normal.y) < _config.step_descend_min_top_normal_y:
		return false
	var land_y: float = float(land_hit.position.y)

	var drop: float = cur_y - land_y
	if drop < _config.step_min_height or drop > _config.step_height + 0.001:
		return false

	# 6) Inicia a execução suave (avança e depois desce, nunca queda livre).
	_start = origin
	_target = Vector3(origin.x + dir.x * advance, land_y + 0.01,
		origin.z + dir.z * advance)
	_dir = dir
	_rise = drop
	_advance = advance
	_duration = clampf(advance / maxf(speed, 0.5),
		_config.step_min_duration, _config.step_max_duration)
	_elapsed = 0.0
	progress = 0.0
	_descending = true
	_preserved_velocity = Vector3(dir.x * speed, 0.0, dir.z * speed) * clampf(retention, 0.0, 1.0)
	last_step_height = drop
	current_foot = _resolve_foot(left_leg_forward)
	active = true
	step_started.emit(drop, current_foot)
	return true


## Alterna estritamente a perna; usa o ciclo da animação apenas para escolher
## a primeira perna (ou quando o personagem ficou tempo parado sem subir).
func _resolve_foot(left_leg_forward: bool) -> int:
	if not _foot_seeded or _time_since_step > _config.step_leg_reset_time:
		_foot_seeded = true
		_next_foot = FOOT_LEFT if left_leg_forward else FOOT_RIGHT
	else:
		_next_foot = FOOT_RIGHT if current_foot == FOOT_LEFT else FOOT_LEFT
	return _next_foot


## Avança a subida. Retorna true enquanto estiver ativa.
func tick(delta: float) -> bool:
	if not active:
		return false

	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)
	progress = t

	if _body != null:
		if _descending:
			# Avança primeiro (o pé alcança o degrau de baixo) e desce depois,
			# gradualmente. Nunca aplica força vertical negativa.
			var lead := clampf(_config.step_descend_vertical_lead, 0.0, 0.9)
			var h := smoothstep(0.0, 0.90, t)
			var v := smoothstep(lead, 1.0, t)
			_body.global_position = _start + _dir * (_advance * h) - Vector3.UP * (_rise * v)
		else:
			# Sobe primeiro (o pé apoia), depois avança: evita atravessar a
			# geometria.
			var lead := clampf(_config.step_vertical_lead, 0.1, 1.0)
			var v := smoothstep(0.0, lead, t)
			var h := smoothstep(lead * 0.9, 1.0, t)
			_body.global_position = _start + _dir * (_advance * h) + Vector3.UP * (_rise * v)
		_body.velocity = _preserved_velocity

	if t >= 1.0:
		_finish()
	return active


func _finish() -> void:
	if _body != null:
		_body.global_position = _target
		_body.velocity = _preserved_velocity
	active = false
	progress = 1.0
	steps_completed += 1
	if _descending:
		steps_descended += 1
	_time_since_step = 0.0
	_cooldown = _config.step_cooldown if _config != null else 0.0
	step_finished.emit(_rise, current_foot)


## Deve ser chamado todo frame pelo PlayerController, mesmo sem subida, para
## controlar o cooldown e a janela de re-semente da alternância de pernas.
func update_timers(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if not active:
		_time_since_step += delta


func reset() -> void:
	active = false
	progress = 0.0
	steps_completed = 0
	steps_descended = 0
	last_step_height = 0.0
	current_foot = FOOT_LEFT
	_next_foot = FOOT_LEFT
	_foot_seeded = false
	_cooldown = 0.0
	_time_since_step = 1000.0
	_elapsed = 0.0
	_descending = false


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		exclude: Array[RID]) -> Dictionary:
	var params := PhysicsRayQueryParameters3D.create(from, to)
	params.collision_mask = 1
	params.exclude = exclude
	params.collide_with_areas = false
	params.collide_with_bodies = true
	return space.intersect_ray(params)


## Raio da cápsula atual (lida da shape, que muda ao agachar).
func _radius() -> float:
	if _shape != null and _shape.shape is CapsuleShape3D:
		return (_shape.shape as CapsuleShape3D).radius
	return 0.30


## Altura atual da cápsula (muda ao agachar).
func _capsule_height() -> float:
	if _shape != null and _shape.shape is CapsuleShape3D:
		return (_shape.shape as CapsuleShape3D).height
	return _config.stand_height if _config != null else 1.80