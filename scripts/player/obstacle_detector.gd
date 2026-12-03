extends Node
class_name ObstacleDetector
## Detector de obstáculos à frente do personagem.
##
## Usa poucos raycasts por consulta e só quando solicitado (o PlayerController
## consulta uma vez por frame apenas quando o jogador pede para transpor ou
## quando é útil mostrar um aviso). Classifica o obstáculo em baixo, médio,
## alto ou impossível e valida espaço acima, superfície de apoio e área de
## aterrissagem.

## Resultado de uma detecção.
## Chaves: found, kind, height, top_y, hit_point, top_point, landing_point,
##         forward, reason, can_traverse
var last_result: Dictionary = {}

var _config: MovementConfig
var _body: CharacterBody3D
var _shape: CollisionShape3D

## Camadas de física consideradas "mundo" (onde os obstáculos estão).
@export_flags_3d_physics var world_mask: int = 1


func setup(body: CharacterBody3D, shape: CollisionShape3D, config: MovementConfig) -> void:
	_body = body
	_shape = shape
	_config = config


## Detecta o obstáculo à frente. Retorna o dicionário e guarda em last_result.
## `forward_override` permite consultar numa direção específica (ex.: direção
## para onde o personagem olha/anda). Se zero, usa o -Z do corpo.
func detect(forward_override: Vector3 = Vector3.ZERO) -> Dictionary:
	last_result = _empty()
	if _body == null or _config == null:
		return last_result

	var origin := _body.global_position
	var forward := forward_override
	if forward.length_squared() < 0.0001:
		forward = -_body.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return last_result
	forward = forward.normalized()

	var feet_y := origin.y
	var space := _body.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_body.get_rid()]

	# 1) Raycast horizontal em várias alturas para achar a face frontal.
	var hit_point := Vector3.ZERO
	var found_face := false
	var probe_heights: Array[float] = [0.18, 0.42, 0.72, 1.05, 1.45]
	for h in probe_heights:
		var from := origin + Vector3(0.0, h, 0.0)
		var to := from + forward * _config.probe_distance
		var hit := _ray(space, from, to, exclude)
		if not hit.is_empty():
			hit_point = hit.position
			found_face = true
			break

	if not found_face:
		last_result.reason = "sem_obstaculo"
		return last_result

	last_result.found = true
	last_result.hit_point = hit_point
	last_result.forward = forward

	# 2) Achar o topo: raio vertical descendente de bem acima. O deslocamento
	#    para dentro é pequeno para funcionar também em obstáculos finos (cercas).
	var top_probe := Vector3(hit_point.x, feet_y + 5.0, hit_point.z) + forward * 0.03
	var top_hit := _ray(space, top_probe, Vector3(top_probe.x, feet_y - 0.2, top_probe.z), exclude)
	if top_hit.is_empty():
		last_result.reason = "sem_topo"
		last_result.kind = "unscalable"
		return last_result

	var top_y: float = top_hit.position.y
	var normal: Vector3 = top_hit.normal
	var height := top_y - feet_y
	last_result.top_y = top_y
	last_result.top_point = top_hit.position
	last_result.height = height

	# Obstáculo raso demais? Ignora (é só um degrau).
	if height < _config.obstacle_min_height:
		last_result.found = false
		last_result.reason = "muito_baixo"
		return last_result

	# Desnível dentro do limite de subida automática: NÃO é obstáculo de
	# parkour. O StepClimber resolve esse degrau andando; o "Espaço" aqui não
	# deve disparar nenhuma animação de transposição.
	if height <= _config.step_height + 0.001:
		last_result.found = false
		last_result.kind = "step"
		last_result.reason = "degrau_automatico"
		return last_result

	# 3) Classificar.
	var kind := "unscalable"
	if height <= _config.obstacle_low_max:
		kind = "low"
	elif height <= _config.obstacle_medium_max:
		kind = "medium"
	elif height <= _config.obstacle_high_max:
		kind = "high"
	last_result.kind = kind

	if kind == "unscalable":
		last_result.reason = "alto_demais"
		return last_result

	# 4) Superfície de apoio precisa ser caminhável.
	if normal.y < _config.min_surface_normal_y:
		last_result.reason = "superficie_inclinada"
		return last_result

	# 5) Espaço acima do personagem (teto) — precisa caber em pé.
	var head_from := origin + Vector3(0.0, 0.1, 0.0)
	var head_to := origin + Vector3(0.0, _config.stand_height + 0.15, 0.0)
	if not _ray(space, head_from, head_to, exclude).is_empty():
		last_result.reason = "teto_baixo"
		return last_result

	# 6) Área de aterrissagem: um pouco além do topo.
	var landing_probe := Vector3(top_hit.position.x, feet_y + _config.obstacle_high_max + 1.0, top_hit.position.z) + forward * 1.0
	var landing_hit := _ray(space, landing_probe, Vector3(landing_probe.x, feet_y - 3.0, landing_probe.z), exclude)
	if landing_hit.is_empty():
		last_result.reason = "sem_piso_aterrissagem"
		return last_result
	if landing_hit.normal.y < _config.min_surface_normal_y:
		last_result.reason = "aterrissagem_inclinada"
		return last_result
	# A coluna de aterrissagem não pode ter teto logo acima.
	var land_pos: Vector3 = landing_hit.position
	var land_head_from: Vector3 = land_pos + Vector3(0.0, 0.05, 0.0)
	var land_head_to: Vector3 = land_pos + Vector3(0.0, _config.stand_height + 0.1, 0.0)
	if not _ray(space, land_head_from, land_head_to, exclude).is_empty():
		last_result.reason = "aterrissagem_bloqueada"
		return last_result

	last_result.landing_point = landing_hit.position
	last_result.can_traverse = true
	last_result.reason = "ok"
	return last_result


func _empty() -> Dictionary:
	return {
		"found": false,
		"kind": "none",
		"height": 0.0,
		"top_y": 0.0,
		"hit_point": Vector3.ZERO,
		"top_point": Vector3.ZERO,
		"landing_point": Vector3.ZERO,
		"forward": Vector3.ZERO,
		"reason": "sem_obstaculo",
		"can_traverse": false,
	}


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var params := PhysicsRayQueryParameters3D.create(from, to)
	params.collision_mask = world_mask
	params.exclude = exclude
	params.collide_with_areas = false
	params.collide_with_bodies = true
	return space.intersect_ray(params)