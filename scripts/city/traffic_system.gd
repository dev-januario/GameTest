extends Node3D
class_name TrafficSystem
## Tráfego de veículos simples sobre a malha viária.
##
## Desempenho: cada veículo é uma MultiMeshInstance3D com 1 instância
## (carroceria + cabine), ou seja, 2 draw calls por veículo. Nada de física de
## veículo: eles seguem a via, param em cruzamento ocupado e somem fora da
## área carregada. É "cenário vivo", não simulação de trânsito.
##
## Estrutura: a malha viária já expõe tipo de via, mão única e direção. O
## sistema escolhe trechos e faz os veículos percorrerem as pistas na faixa
## correta (à direita do sentido de circulação).

const MAX_VEHICLES: int = 48
const DESPAWN_DISTANCE: float = 900.0
const SPAWN_DISTANCE: float = 620.0
const CAR_COLORS: Array[Color] = [
	Color(0.72, 0.74, 0.78), Color(0.16, 0.17, 0.20), Color(0.62, 0.16, 0.16),
	Color(0.16, 0.30, 0.55), Color(0.20, 0.38, 0.24), Color(0.85, 0.82, 0.72),
	Color(0.55, 0.55, 0.58), Color(0.42, 0.24, 0.16),
]

var data: CityMapData
var kit: CityKit

var _player: Node3D
var _cars: Array[Dictionary] = []
var _body_mm: MultiMeshInstance3D
var _cabin_mm: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _spawn_timer: float = 0.0
var _roads_cache: Array[Dictionary] = []


func setup(city_data: CityMapData, city_kit: CityKit) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_rng.seed = data.city_seed + 31337
	_roads_cache.clear()
	for road in data.roads:
		# Só vias de nível e com largura suficiente para tráfego.
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if int(road["class"]) == CityTypes.RoadClass.ACCESS:
			continue
		_roads_cache.append(road)

	_body_mm = kit.make_multimesh(_kit_box(), _kit_material(Color(1, 1, 1)), MAX_VEHICLES,
		false, true)
	_body_mm.name = "CarBodies"
	_body_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body_mm)

	_cabin_mm = kit.make_multimesh(_kit_box(), _kit_material(Color(0.10, 0.12, 0.16)),
		MAX_VEHICLES, false, true)
	_cabin_mm.name = "CarCabins"
	_cabin_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cabin_mm)

	for i in MAX_VEHICLES:
		_body_mm.multimesh.set_instance_transform(i, _hidden())
		_cabin_mm.multimesh.set_instance_transform(i, _hidden())


func _kit_box() -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	return b


func _kit_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.55
	m.metallic = 0.35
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
	if _spawn_timer <= 0.0 and _cars.size() < MAX_VEHICLES:
		_spawn_timer = 0.35
		_try_spawn(ppos)

	_advance(delta, ppos)
	_upload()


## Tenta criar um veículo num trecho de via próximo do jogador.
func _try_spawn(ppos: Vector3) -> void:
	if _roads_cache.is_empty():
		return
	var player_xz := Vector2(ppos.x, ppos.z)
	for attempt in 40:
		var road: Dictionary = _roads_cache[_rng.randi_range(0, _roads_cache.size() - 1)]
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		# As vias atravessam o mapa inteiro: sorteamos ao longo delas e
		# descartamos o que cai fora do anel de spawn.
		var point := a.lerp(b, _rng.randf())
		var dist := point.distance_to(player_xz)
		if dist < SPAWN_DISTANCE * 0.55 or dist > SPAWN_DISTANCE:
			continue
		var forward := (b - a).normalized()
		if bool(road.get("one_way", false)):
			var dir: Vector2 = road["dir"]
			if forward.dot(dir) < 0.0:
				forward = -forward
		var lane_offset := float(road["width"]) * 0.25
		# Faixa da direita em relação ao sentido de circulação.
		var right := Vector2(-forward.y, forward.x)
		var start := point + right * lane_offset
		_cars.append({
			"road": road,
			"pos": start,
			"forward": forward,
			"speed": _rng.randf_range(7.0, 13.0),
			"lane_offset": lane_offset,
			"right": right,
			"color": CAR_COLORS[_rng.randi_range(0, CAR_COLORS.size() - 1)],
			"length": _rng.randf_range(4.0, 5.2),
		})
		return


## Move os veículos ao longo das vias, com troca de via nos extremos.
func _advance(delta: float, ppos: Vector3) -> void:
	var keep: Array[Dictionary] = []
	for car in _cars:
		var road: Dictionary = car["road"]
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var fwd: Vector2 = car["forward"]
		var pos: Vector2 = car["pos"]
		# Velocidade proporcional ao tipo de via (avenida mais rápida).
		var road_speed := CityTypes.road_speed(int(road["class"])) * 0.42
		var speed: float = minf(float(car["speed"]), road_speed)
		pos += fwd * speed * delta

		# Chegou ao fim do trecho: escolhe um novo trecho a partir daqui.
		if pos.distance_to(b) < 4.0 or pos.distance_to(a) < 4.0:
			var node_pos := b if pos.distance_to(b) < 4.0 else a
			var next := _pick_next_road(node_pos, road)
			if next.is_empty():
				continue
			car["road"] = next
			car["pos"] = node_pos
			var nf: Vector2 = (next["b"] - next["a"]).normalized()
			if bool(next.get("one_way", false)):
				var d: Vector2 = next["dir"]
				if nf.dot(d) < 0.0:
					nf = -nf
			elif nf.dot(fwd) < 0.0:
				nf = -nf
			car["forward"] = nf
			car["right"] = Vector2(-nf.y, nf.x)
			car["lane_offset"] = float(next["width"]) * 0.25
			continue

		car["pos"] = pos
		# Descarta o que ficou muito longe do jogador (fora do streaming).
		if pos.distance_to(Vector2(ppos.x, ppos.z)) > DESPAWN_DISTANCE:
			continue
		keep.append(car)
	_cars = keep


## Escolhe outro trecho que parta do cruzamento informado.
func _pick_next_road(node_pos: Vector2, current: Dictionary) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for road in _roads_cache:
		if int(road["id"]) == int(current["id"]):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if a.distance_to(node_pos) < 3.0 or b.distance_to(node_pos) < 3.0:
			candidates.append(road)
	if candidates.is_empty():
		return {}
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _upload() -> void:
	var count := mini(_cars.size(), MAX_VEHICLES)
	for i in count:
		var car: Dictionary = _cars[i]
		var pos: Vector2 = car["pos"]
		var right: Vector2 = car["right"]
		var lane: float = car["lane_offset"]
		var center := pos + right * lane
		var fwd: Vector2 = car["forward"]
		var yaw := atan2(fwd.x, fwd.y)
		var basis := Basis(Vector3.UP, yaw)
		var length: float = car["length"]
		_body_mm.multimesh.set_instance_transform(i, Transform3D(
			basis * Basis.from_scale(Vector3(1.9, 0.62, length)),
			Vector3(center.x, 0.45, center.y)))
		_cabin_mm.multimesh.set_instance_transform(i, Transform3D(
			basis * Basis.from_scale(Vector3(1.6, 0.55, length * 0.5)),
			Vector3(center.x, 1.0, center.y)))
		var c: Color = car["color"]
		_body_mm.multimesh.set_instance_color(i, c)
		_cabin_mm.multimesh.set_instance_color(i, Color(0.10, 0.12, 0.16))
	for i in range(count, MAX_VEHICLES):
		_body_mm.multimesh.set_instance_transform(i, _hidden())
		_cabin_mm.multimesh.set_instance_transform(i, _hidden())


func vehicle_count() -> int:
	return _cars.size()


## Desativa o tráfego (usado em testes de desempenho/estabilidade).
func clear_all() -> void:
	_cars.clear()
	if _body_mm != null:
		for i in MAX_VEHICLES:
			_body_mm.multimesh.set_instance_transform(i, _hidden())
			_cabin_mm.multimesh.set_instance_transform(i, _hidden())