extends Node3D
class_name PedestrianSystem
## Pedestres caminhando nas calçadas.
##
## Cada pedestre é uma MultiMesh (corpo + cabeça) e caminha ao longo de um
## trecho de calçada, dando meia-volta nas pontas. Não há IA de navegação:
## é ambientação. Como o tráfego, nascem longe e somem fora do streaming.

const MAX_PEDS: int = 22
const DESPAWN_DISTANCE: float = 190.0
const SPAWN_DISTANCE: float = 120.0
const SHIRT_COLORS: Array[Color] = [
	Color(0.30, 0.42, 0.62), Color(0.62, 0.30, 0.30), Color(0.85, 0.84, 0.80),
	Color(0.28, 0.48, 0.36), Color(0.52, 0.40, 0.62), Color(0.20, 0.22, 0.26),
	Color(0.72, 0.62, 0.36), Color(0.45, 0.62, 0.70),
]

var data: CityMapData
var kit: CityKit

var _player: Node3D
var _peds: Array[Dictionary] = []
var _body_mm: MultiMeshInstance3D
var _head_mm: MultiMeshInstance3D
var _legs_mm: MultiMeshInstance3D
var _hair_mm: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _spawn_timer: float = 0.0
var _walkways: Array[Dictionary] = []


func setup(city_data: CityMapData, city_kit: CityKit) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_rng.seed = data.city_seed + 90210
	_walkways.clear()
	for road in data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		_walkways.append(road)

	# Peças do pedestre (todas MultiMesh → poucas draw calls):
	#   legs  — calça (cor por instância)
	#   torso — camisa com ombros e braços (cor por instância)
	#   head  — pele
	#   hair  — cabelo
	_legs_mm = kit.make_multimesh(_legs_mesh(), _mat(Color(1, 1, 1)), MAX_PEDS, false, true)
	_legs_mm.name = "PedLegs"
	_legs_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_legs_mm)
	_body_mm = kit.make_multimesh(_torso_mesh(), _mat(Color(1, 1, 1)), MAX_PEDS, false, true)
	_body_mm.name = "PedBodies"
	_body_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body_mm)
	_head_mm = kit.make_multimesh(_head_mesh(), _mat(Color(0.76, 0.58, 0.46)), MAX_PEDS, false, true)
	_head_mm.name = "PedHeads"
	_head_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_head_mm)
	_hair_mm = kit.make_multimesh(_hair_mesh(), _mat(Color(0.13, 0.10, 0.09)), MAX_PEDS, false, true)
	_hair_mm.name = "PedHair"
	_hair_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hair_mm)
	for i in MAX_PEDS:
		_legs_mm.multimesh.set_instance_transform(i, _hidden())
		_body_mm.multimesh.set_instance_transform(i, _hidden())
		_head_mm.multimesh.set_instance_transform(i, _hidden())
		_hair_mm.multimesh.set_instance_transform(i, _hidden())


## Calça: duas pernas em loft (coxa → panturrilha), unidas num único mesh
## para continuar sendo UMA draw call por pedestre.
func _legs_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	# Pernas levemente afastadas (0.10 m entre os centros).
	builder.loft([
		{"y": 0.94, "rx": 0.075, "rz": 0.075},
		{"y": 0.60, "rx": 0.068, "rz": 0.070},
		{"y": 0.30, "rx": 0.055, "rz": 0.058},
		{"y": 0.05, "rx": 0.045, "rz": 0.050},
	], 10, Vector3(-0.058, 0, 0))
	builder.loft([
		{"y": 0.94, "rx": 0.075, "rz": 0.075},
		{"y": 0.60, "rx": 0.068, "rz": 0.070},
		{"y": 0.30, "rx": 0.055, "rz": 0.058},
		{"y": 0.05, "rx": 0.045, "rz": 0.050},
	], 10, Vector3(0.058, 0, 0))
	# Calçados.
	builder.box(Vector3(0.095, 0.075, 0.20), Vector3(-0.058, 0.035, -0.035))
	builder.box(Vector3(0.095, 0.075, 0.20), Vector3(0.058, 0.035, -0.035))
	return builder.commit()


## Torso: camisa com ombros, mangas curtas e braços ao longo do corpo.
func _torso_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	builder.loft([
		{"y": 0.92, "rx": 0.105, "rz": 0.078},
		{"y": 1.02, "rx": 0.100, "rz": 0.075},
		{"y": 1.14, "rx": 0.112, "rz": 0.080},
		{"y": 1.26, "rx": 0.128, "rz": 0.084},
		{"y": 1.38, "rx": 0.130, "rz": 0.080},
		{"y": 1.45, "rx": 0.098, "rz": 0.068},
	], 12)
	# Pescoço (liga o tronco à cabeça — sem ele a cabeça "flutua").
	builder.loft([
		{"y": 1.43, "rx": 0.045, "rz": 0.042},
		{"y": 1.52, "rx": 0.038, "rz": 0.036},
	], 8)
	# Braços (levemente afastados do tronco).
	for sx in [-1.0, 1.0]:
		builder.loft([
			{"y": 1.42, "rx": 0.040, "rz": 0.040},
			{"y": 1.22, "rx": 0.036, "rz": 0.036},
			{"y": 1.02, "rx": 0.030, "rz": 0.030},
			{"y": 0.92, "rx": 0.028, "rz": 0.028},
		], 8, Vector3(0.152 * sx, 0, 0))
		# Mão.
		builder.box(Vector3(0.052, 0.085, 0.030), Vector3(0.155 * sx, 0.865, 0.0))
	return builder.commit()


## Cabeça: crânio + mandíbula (leitura de rosto à distância).
func _head_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	builder.sphere(0.090, Vector3(0, 1.615, 0.004))
	builder.sphere(0.066, Vector3(0, 1.562, -0.020))
	return builder.commit()


## Cabelo: calota que cobre o topo da cabeça.
func _hair_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	builder.sphere_scaled(0.095, Vector3(0, 1.648, 0.012), Vector3(1.0, 0.78, 1.05))
	return builder.commit()


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	m.vertex_color_use_as_albedo = true
	return m


func _hidden() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0))


func _process(delta: float) -> void:
	if data == null or _body_mm == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var ppos := _player.global_position

	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and _peds.size() < MAX_PEDS:
		_spawn_timer = 0.12
		_try_spawn(ppos)

	_advance(delta, ppos)
	_upload(delta)


func _try_spawn(ppos: Vector3) -> void:
	if _walkways.is_empty():
		return
	var player_xz := Vector2(ppos.x, ppos.z)
	# Num mapa de 5 km, filtrar as vias próximas e amostrar perto do jogador.
	var nearby: Array[Dictionary] = []
	for road in _walkways:
		var ra: Vector2 = road["a"]
		var rb: Vector2 = road["b"]
		if _dist_point_segment(player_xz, ra, rb) < SPAWN_DISTANCE * 1.5:
			nearby.append(road)
	if nearby.is_empty():
		nearby = _walkways
	for attempt in 20:
		var road: Dictionary = nearby[_rng.randi_range(0, nearby.size() - 1)]
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var point := _sample_near(player_xz, a, b)
		var dist := point.distance_to(player_xz)
		if dist < SPAWN_DISTANCE * 0.35 or dist > SPAWN_DISTANCE:
			continue
		# Calçada: deslocamento lateral em relação ao eixo da via.
		var fwd := (b - a).normalized()
		var side := Vector2(-fwd.y, fwd.x)
		var offset := float(road["width"]) * 0.5 + CityTypes.SIDEWALK_WIDTH * 0.5
		var dir_sign := 1.0 if _rng.randf() < 0.5 else -1.0
		var start := point + side * offset * dir_sign
		if data.is_water(start):
			continue
		_peds.append({
			"a": a, "b": b, "pos": start,
			"dir": fwd * (1.0 if _rng.randf() < 0.5 else -1.0),
			"offset": offset * dir_sign,
			"speed": _rng.randf_range(0.9, 1.5),
			"phase": _rng.randf() * TAU,
			"color": SHIRT_COLORS[_rng.randi_range(0, SHIRT_COLORS.size() - 1)],
			"height": _rng.randf_range(0.92, 1.06),
			"skin": _rng.randf(),
			"hair": _rng.randf(),
		})
		return


func _dist_point_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return a.lerp(b, t).distance_to(p)


func _sample_near(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	t = clampf(t + _rng.randf_range(-0.04, 0.04), 0.0, 1.0)
	return a.lerp(b, t)


func _advance(delta: float, ppos: Vector3) -> void:
	var keep: Array[Dictionary] = []
	for ped in _peds:
		var pos: Vector2 = ped["pos"]
		var dir: Vector2 = ped["dir"]
		pos += dir * float(ped["speed"]) * delta
		var a: Vector2 = ped["a"]
		var b: Vector2 = ped["b"]
		# Meia-volta nas pontas do trecho.
		if pos.distance_to(b) < 2.0 or pos.distance_to(a) < 2.0:
			ped["dir"] = -dir
		ped["pos"] = pos
		ped["phase"] = float(ped["phase"]) + delta * 7.5
		if pos.distance_to(Vector2(ppos.x, ppos.z)) > DESPAWN_DISTANCE:
			continue
		keep.append(ped)
	_peds = keep


func _upload(delta: float) -> void:
	var count := mini(_peds.size(), MAX_PEDS)
	for i in count:
		var ped: Dictionary = _peds[i]
		var pos: Vector2 = ped["pos"]
		var dir: Vector2 = ped["dir"]
		var fwd := dir.normalized()
		var side := Vector2(-fwd.y, fwd.x)
		var center := pos + side * float(ped["offset"])
		var h: float = ped["height"]
		var yaw := atan2(fwd.x, fwd.y)
		# Balanço sutil ao andar (bob vertical).
		var bob := absf(sin(float(ped["phase"]))) * 0.028
		var basis := Basis(Vector3.UP, yaw)
		var ground := data.height_at(center)
		# Um único escalonamento vertical (altura natural do pedestre) + bob.
		var xf := Transform3D(basis * Basis.from_scale(Vector3(h, h, h)),
			Vector3(center.x, ground + bob, center.y))
		_legs_mm.multimesh.set_instance_transform(i, xf)
		_body_mm.multimesh.set_instance_transform(i, xf)
		_head_mm.multimesh.set_instance_transform(i, xf)
		_hair_mm.multimesh.set_instance_transform(i, xf)
		var shirt: Color = ped["color"]
		_body_mm.multimesh.set_instance_color(i, shirt)
		_legs_mm.multimesh.set_instance_color(i, shirt.darkened(0.55))
		# Pele e cabelo variam pouco entre pedestres (leve diversidade).
		_head_mm.multimesh.set_instance_color(i,
			Color(0.76, 0.58, 0.46).lightened(float(ped["skin"]) * 0.12))
		_hair_mm.multimesh.set_instance_color(i,
			Color(0.13, 0.10, 0.09).lerp(Color(0.42, 0.30, 0.18), float(ped["hair"])))
	for i in range(count, MAX_PEDS):
		_legs_mm.multimesh.set_instance_transform(i, _hidden())
		_body_mm.multimesh.set_instance_transform(i, _hidden())
		_head_mm.multimesh.set_instance_transform(i, _hidden())
		_hair_mm.multimesh.set_instance_transform(i, _hidden())


func pedestrian_count() -> int:
	return _peds.size()


func clear_all() -> void:
	_peds.clear()
	if _body_mm != null:
		for i in MAX_PEDS:
			_body_mm.multimesh.set_instance_transform(i, _hidden())
			_head_mm.multimesh.set_instance_transform(i, _hidden())
			_legs_mm.multimesh.set_instance_transform(i, _hidden())
			_hair_mm.multimesh.set_instance_transform(i, _hidden())