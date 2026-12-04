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

const MAX_VEHICLES: int = 16
const DESPAWN_DISTANCE: float = 260.0
const SPAWN_DISTANCE: float = 170.0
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
var _glass_mm: MultiMeshInstance3D
var _wheel_mm: MultiMeshInstance3D
var _rim_mm: MultiMeshInstance3D
var _light_mm: MultiMeshInstance3D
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

	# Carro em 4 MultiMesh (4 draw calls por veículo, custo constante):
	#   body  — carroceria com capô, teto e porta-malas (cor por instância)
	#   glass — para-brisa, vidros laterais e traseiro
	#   wheel — 4 rodas com pneu escuro (a mesma malha para todas)
	#   light — faróis dianteiros e lanternas traseiras
	_body_mm = kit.make_multimesh(_car_body_mesh(), _kit_material(Color(1, 1, 1)),
		MAX_VEHICLES, false, true)
	_body_mm.name = "CarBodies"
	_body_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_mm.custom_aabb = _car_aabb()
	add_child(_body_mm)

	# Vidro escuro e pouco metálico: em LDR (Compatibility) um vidro metálico
	# claro reflete o céu e "estoura" para branco, escondendo a cabine.
	_glass_mm = kit.make_multimesh(_car_glass_mesh(),
		_kit_material(Color(0.06, 0.08, 0.11), 0.30, 0.20), MAX_VEHICLES, false, false)
	_glass_mm.name = "CarGlass"
	_glass_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass_mm.custom_aabb = _car_aabb()
	add_child(_glass_mm)

	_wheel_mm = kit.make_multimesh(_wheel_mesh(), _kit_material(Color(0.16, 0.16, 0.17), 0.85, 0.0),
		MAX_VEHICLES * 4, false, false)
	_wheel_mm.name = "CarWheels"
	_wheel_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# AABB manual: o MultiMesh nasce com instâncias em escala zero; sem um
	# AABB fixo o culling de frustum pode descartar as rodas.
	_wheel_mm.custom_aabb = _car_aabb()
	add_child(_wheel_mm)

	# Aro claro, separado do pneu para o conjunto não virar um disco preto.
	# NÃO metálico: no renderer Compatibility, metal sem sonda de reflexão fica
	# quase preto (não há nada para refletir). Albedo claro + rugosidade média
	# lê como aro de liga.
	_rim_mm = kit.make_multimesh(_rim_mesh(), _kit_material(Color(0.80, 0.81, 0.83), 0.50, 0.0),
		MAX_VEHICLES * 4, false, false)
	_rim_mm.name = "CarRims"
	_rim_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rim_mm.custom_aabb = _car_aabb()
	add_child(_rim_mm)

	_light_mm = kit.make_multimesh(_car_light_mesh(), _kit_light_material(),
		MAX_VEHICLES, false, false)
	_light_mm.name = "CarLights"
	_light_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light_mm.custom_aabb = _car_aabb()
	add_child(_light_mm)

	for i in MAX_VEHICLES:
		_body_mm.multimesh.set_instance_transform(i, _hidden())
		_glass_mm.multimesh.set_instance_transform(i, _hidden())
		_light_mm.multimesh.set_instance_transform(i, _hidden())
	for i in MAX_VEHICLES * 4:
		_wheel_mm.multimesh.set_instance_transform(i, _hidden())
		_rim_mm.multimesh.set_instance_transform(i, _hidden())


## AABB fixo que cobre toda a área onde os carros podem estar (mundo 5×5 km).
## Evita que o frustum culling descarte MultiMeshes cujas instâncias nasceram
## "escondidas" (escala zero).
func _car_aabb() -> AABB:
	return AABB(Vector3(-6000, -400, -6000), Vector3(12000, 1600, 12000))


## Carroceria: capô, teto e porta-malas, com para-lamas e saias.
## Dimensões em espaço local: 1.9 m de largura, 4.4 m de comprimento, Y p/ cima.
func _car_body_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	# Estrutura em degraus, como um carro de verdade. O ponto CRÍTICO é a
	# altura da base: o piso da carroceria fica em y≈0.40, acima do centro da
	# roda (0.34). Assim a metade inferior do pneu aparece por baixo da saia.
	b.box(Vector3(1.30, 0.24, 4.05), Vector3(0, 0.52, 0))       # saia
	b.box(Vector3(1.64, 0.28, 4.30), Vector3(0, 0.80, 0))       # cintura
	b.box(Vector3(1.60, 0.22, 1.16), Vector3(0, 1.00, -1.36))   # capô
	b.box(Vector3(1.60, 0.22, 0.92), Vector3(0, 1.00, 1.56))    # porta-malas
	# Cabine (teto) — mais estreita que a cintura para os vidros aparecerem.
	b.box(Vector3(1.46, 0.44, 1.84), Vector3(0, 1.22, 0.10))
	# Colunas A/B/C: separam os vidros e sustentam o teto.
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.08, 0.44, 0.09), Vector3(0.73 * sx, 1.22, -0.80))
		b.box(Vector3(0.08, 0.44, 0.09), Vector3(0.73 * sx, 1.22, 0.10))
		b.box(Vector3(0.08, 0.44, 0.09), Vector3(0.73 * sx, 1.22, 0.98))
	# Para-lamas: arcos curtos acima das rodas (não tapam o pneu).
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.10, 0.16, 0.92), Vector3(0.86 * sx, 0.72, -1.34))
		b.box(Vector3(0.10, 0.16, 0.92), Vector3(0.86 * sx, 0.72, 1.40))
	# Para-choques.
	b.box(Vector3(1.70, 0.18, 0.18), Vector3(0, 0.56, -2.18))
	b.box(Vector3(1.70, 0.18, 0.18), Vector3(0, 0.56, 2.18))
	# Retrovisores.
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.14, 0.08, 0.09), Vector3(0.94 * sx, 1.16, -0.66))
	return b.commit()


## Vidros: para-brisa inclinado, vidros laterais e traseiro.
func _car_glass_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	# Para-brisa (inclinado para trás no topo).
	var wb := _quad_strip(
		Vector3(-0.72, 0.90, -0.98), Vector3(0.72, 0.90, -0.98),
		Vector3(0.66, 1.32, -0.82), Vector3(-0.66, 1.32, -0.82))
	b.add_quad(wb)
	# Vidro traseiro.
	var wb2 := _quad_strip(
		Vector3(-0.66, 1.32, 1.02), Vector3(0.66, 1.32, 1.02),
		Vector3(0.72, 0.92, 1.06), Vector3(-0.72, 0.92, 1.06))
	b.add_quad(wb2)
	# Vidros laterais (ligeiramente FORA da cabine para não serem ocultados).
	for sx in [-1.0, 1.0]:
		var side := _quad_strip(
			Vector3(0.775 * sx, 0.93, -0.80), Vector3(0.775 * sx, 0.93, 0.88),
			Vector3(0.775 * sx, 1.31, 0.88), Vector3(0.775 * sx, 1.31, -0.80))
		b.add_quad(side)
	return b.commit()


## Roda: pneu escuro com duas tampas (malha própria, eixo em X).
func _wheel_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.cylinder_x(0.34, 0.135, Vector3.ZERO, 12)
	return b.commit()


## Aro: disco claro ligeiramente mais largo que o pneu (aparece dos dois lados).
func _rim_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.cylinder_x(0.20, 0.150, Vector3.ZERO, 10)
	return b.commit()


## Faróis e lanternas (emissivos).
func _car_light_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.34, 0.14, 0.06), Vector3(0.62 * sx, 0.72, -2.16))
		b.box(Vector3(0.30, 0.12, 0.06), Vector3(0.66 * sx, 0.74, 2.16))
	return b.commit()


func _quad_strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a, b, c, d])


func _kit_material(c: Color, roughness: float = 0.55, metallic: float = 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = roughness
	m.metallic = metallic
	m.vertex_color_use_as_albedo = true
	# Vidros são painéis finos: renderizar as duas faces evita que a face
	# interna (voltada para a cabine) seja descartada pelo culling.
	if roughness < 0.40:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Material das luzes do carro: branco-âmbar emissivo, sem custo de luz real.
func _kit_light_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.94, 0.80)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.90, 0.72)
	m.emission_energy_multiplier = 1.8
	m.roughness = 0.25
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
		_spawn_timer = 0.18
		_try_spawn(ppos)

	_advance(delta, ppos)
	_upload()


## Tenta criar um veículo num trecho de via próximo do jogador.
func _try_spawn(ppos: Vector3) -> void:
	if _roads_cache.is_empty():
		return
	var player_xz := Vector2(ppos.x, ppos.z)
	# Num mapa de 5 km, sortear uma via e um ponto ao longo dela raramente
	# cai perto do jogador. Primeiro filtramos as vias que passam perto e
	# depois amostramos o segmento DENTRO da janela do jogador.
	var nearby: Array[Dictionary] = []
	for road in _roads_cache:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var mid := (a + b) * 0.5
		if minf(a.distance_to(player_xz), b.distance_to(player_xz)) < SPAWN_DISTANCE * 2.5 \
				or _dist_point_segment(player_xz, a, b) < SPAWN_DISTANCE * 1.5:
			nearby.append(road)
	if nearby.is_empty():
		nearby = _roads_cache
	for attempt in 60:
		var road: Dictionary = nearby[_rng.randi_range(0, nearby.size() - 1)]
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		# Amostra um ponto do segmento perto do jogador (projeção + jitter).
		var point := _sample_near(player_xz, a, b)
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


## Distância de um ponto ao segmento AB (para filtrar vias próximas).
func _dist_point_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return a.lerp(b, t).distance_to(p)


## Amostra um ponto do segmento AB próximo à projeção do jogador.
func _sample_near(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	var jitter := _rng.randf_range(-0.04, 0.04)
	t = clampf(t + jitter, 0.0, 1.0)
	return a.lerp(b, t)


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
		var ground := data.height_at(center)
		# A malha já tem dimensões reais (4,4 m); só ajustamos o comprimento.
		var s_len := length / 4.4
		var body_basis := basis * Basis.from_scale(Vector3(1.0, 1.0, s_len))
		# +0.04 = ROAD_LIFT: o pneu pousa sobre o asfalto, não afunda nele.
		var origin := Vector3(center.x, ground + 0.04, center.y)
		_body_mm.multimesh.set_instance_transform(i, Transform3D(body_basis, origin))
		_glass_mm.multimesh.set_instance_transform(i, Transform3D(body_basis, origin))
		_light_mm.multimesh.set_instance_transform(i, Transform3D(body_basis, origin))
		var c: Color = car["color"]
		_body_mm.multimesh.set_instance_color(i, c)
		# Rodas: 4 posições fixas no espaço local do carro.
		var wheel_offsets := [
			Vector3(-0.84, 0.34, -1.34), Vector3(0.84, 0.34, -1.34),
			Vector3(-0.84, 0.34, 1.40), Vector3(0.84, 0.34, 1.40),
		]
		for w in 4:
			var off: Vector3 = wheel_offsets[w]
			var local := Vector3(off.x, off.y, off.z * s_len)
			var wpos := origin + body_basis * local
			_wheel_mm.multimesh.set_instance_transform(i * 4 + w,
				Transform3D(basis, wpos))
			_rim_mm.multimesh.set_instance_transform(i * 4 + w,
				Transform3D(basis, wpos))
	for i in range(count, MAX_VEHICLES):
		_body_mm.multimesh.set_instance_transform(i, _hidden())
		_glass_mm.multimesh.set_instance_transform(i, _hidden())
		_light_mm.multimesh.set_instance_transform(i, _hidden())
	for i in range(count * 4, MAX_VEHICLES * 4):
		_wheel_mm.multimesh.set_instance_transform(i, _hidden())
		_rim_mm.multimesh.set_instance_transform(i, _hidden())


func vehicle_count() -> int:
	return _cars.size()


## Desativa o tráfego (usado em testes de desempenho/estabilidade).
func clear_all() -> void:
	_cars.clear()
	if _body_mm != null:
		for i in MAX_VEHICLES:
			_body_mm.multimesh.set_instance_transform(i, _hidden())
			_glass_mm.multimesh.set_instance_transform(i, _hidden())
			_light_mm.multimesh.set_instance_transform(i, _hidden())
		for i in MAX_VEHICLES * 4:
			_wheel_mm.multimesh.set_instance_transform(i, _hidden())
			_rim_mm.multimesh.set_instance_transform(i, _hidden())