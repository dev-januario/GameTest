extends Node3D
class_name StreetFurniture
## Mobiliário urbano: iluminação pública LED, semáforos, placas e lixeiras.
##
## PROMPT 06:
##  - ILUMINAÇÃO BRANCA (LED ≈4000–5000 K) em TODAS as categorias de via, com
##    espaçamento por hierarquia (residencial mais espaçado, avenida mais denso);
##  - poste + braço + luminária sobre a pista;
##  - luzes REAIS (OmniLight3D) limitadas e agrupadas perto do jogador (pool),
##    para não estourar o orçamento de luzes do renderer Compatibility. A
##    luminária emissiva garante o "brilho" à distância.
##
## Tudo posicionado pelo EIXO da via (projeta vetores) e apoiado em height_at().

## Espaçamento de postes por categoria (m). Menor = mais denso.
const LAMP_SPACING := {
	CityTypes.RoadClass.HIGHWAY: 34.0,
	CityTypes.RoadClass.ARTERIAL: 30.0,
	CityTypes.RoadClass.AVENUE: 28.0,
	CityTypes.RoadClass.COMMERCIAL: 26.0,
	CityTypes.RoadClass.STREET: 34.0,
	CityTypes.RoadClass.RESIDENTIAL: 38.0,
	CityTypes.RoadClass.ACCESS: 40.0,
}
const SIGN_SPACING := 130.0
const BIN_SPACING := 70.0

## Pool de luzes reais: no máximo N OmniLight3D simultâneas, reatribuídas aos
## postes mais próximos do jogador a cada intervalo.
const MAX_REAL_LIGHTS := 12
const LIGHT_RANGE := 22.0
const LIGHT_ENERGY := 1.4
const LIGHT_REFRESH_INTERVAL := 0.35

var data: CityMapData
var kit: CityKit

var _poles: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _signal_poles: MultiMeshInstance3D
var _signal_lights: MultiMeshInstance3D
var _signs: MultiMeshInstance3D
var _bins: MultiMeshInstance3D

## Luzes reais (pool) e a lista de posições de luminárias do chunk.
var _lights: Array[OmniLight3D] = []
var _lamp_positions: Array[Vector3] = []
var _player: Node3D
var _refresh_accum: float = 0.0


func setup(city_data: CityMapData, city_kit: CityKit) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_build(Rect2())


func build_for_rect(city_data: CityMapData, city_kit: CityKit, rect: Rect2) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_build(rect)


func _build(scope: Rect2) -> void:
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var sig_poles: Array[Transform3D] = []
	var sig_lights: Array[Transform3D] = []
	var signs: Array[Transform3D] = []
	var bins: Array[Transform3D] = []

	# --- Iluminação LED branca ao longo de TODAS as vias ---
	for road in data.roads:
		var cls := int(road.get("class", CityTypes.RoadClass.STREET))
		if cls == CityTypes.RoadClass.ACCESS:
			continue
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 16.0:
			continue
		var spacing: float = float(LAMP_SPACING.get(cls, 34.0))
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var half_w := float(road["width"]) * 0.5 + RoadGeometry.sidewalk_width(cls) * 0.5
		var side := 1.0
		var p := spacing * 0.5
		while p < length:
			var base := a + dir * p
			var point := base + nrm * half_w * side
			if not data.is_water(point) and _in_scope(point, scope):
				var gy := data.height_at(point)
				var h := 7.5 if cls <= CityTypes.RoadClass.ARTERIAL else 6.8
				poles.append(Transform3D(
					Basis.from_scale(Vector3(0.15, h, 0.15)),
					Vector3(point.x, gy + h * 0.5, point.y)))
				# Braço da luminária apontando para a via.
				var arm := -nrm * side * 1.1
				heads.append(Transform3D(
					Basis.from_scale(Vector3(0.5, 0.16, 1.5)),
					Vector3(point.x + arm.x, gy + h - 0.1, point.y + arm.y)))
				# Posição da luz real (sobre a pista, um pouco à frente).
				_lamp_positions.append(Vector3(point.x + arm.x, gy + h - 0.2,
					point.y + arm.y))
				side = -side
			p += spacing

	# --- Semáforos nos cruzamentos sinalizados ---
	for node in data.intersections:
		if not bool(node.get("signal", false)):
			continue
		var pos: Vector2 = node["pos"]
		if data.is_water(pos) or not _in_scope(pos, scope):
			continue
		var gy := data.height_at(pos)
		for corner in [Vector2(7.0, 7.0), Vector2(-7.0, -7.0)]:
			var cp: Vector2 = pos + corner
			sig_poles.append(Transform3D(
				Basis.from_scale(Vector3(0.14, 4.2, 0.14)),
				Vector3(cp.x, gy + 2.1, cp.y)))
			sig_lights.append(Transform3D(
				Basis.from_scale(Vector3(0.34, 0.34, 0.34)),
				Vector3(cp.x, gy + 4.15, cp.y)))

	# --- Placas de rua e lixeiras ---
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 60.0:
			continue
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var half_w := float(road["width"]) * 0.5 + 1.2
		var p := SIGN_SPACING
		while p < length:
			var pt := a + dir * p + nrm * half_w
			if not data.is_water(pt) and _in_scope(pt, scope):
				var gy := data.height_at(pt)
				signs.append(Transform3D(
					Basis.from_scale(Vector3(1.0, 2.6, 1.0)),
					Vector3(pt.x, gy + 1.3, pt.y)))
			p += SIGN_SPACING
		var q := BIN_SPACING
		while q < length:
			var pt2 := a + dir * q - nrm * half_w
			if not data.is_water(pt2) and _in_scope(pt2, scope):
				var gy2 := data.height_at(pt2)
				bins.append(Transform3D(
					Basis.from_scale(Vector3(0.55, 0.85, 0.55)),
					Vector3(pt2.x, gy2 + 0.42, pt2.y)))
			q += BIN_SPACING

	_poles = _mm(_pole_mesh(), kit.metal_dark, poles)
	_heads = _mm(_lamp_head_mesh(), kit.lamp_led, heads)
	_signal_poles = _mm(_signal_pole_mesh(), kit.metal_dark, sig_poles)
	_signal_lights = _mm(_signal_head_mesh(), _emissive(Color(0.20, 1.0, 0.35), 1.6), sig_lights)
	_signs = _mm(_sign_mesh(), kit.metal, signs)
	_bins = _mm(_bin_mesh(), kit.metal_dark, bins)

	_build_real_lights()


# ------------------------------------------------ Luzes reais (pool) -----

## Cria até MAX_REAL_LIGHTS OmniLight3D brancas (LED). Elas são reatribuídas aos
## postes mais próximos do jogador em `_process`, então só iluminam o entorno
## visível — custo constante, independente do tamanho da cidade.
func _build_real_lights() -> void:
	if _lamp_positions.is_empty():
		return
	var n := mini(MAX_REAL_LIGHTS, _lamp_positions.size())
	for i in n:
		var l := OmniLight3D.new()
		l.name = "StreetLight_%d" % i
		l.light_color = Color(0.88, 0.93, 1.0)   # branco levemente frio (~4500 K)
		l.light_energy = LIGHT_ENERGY
		l.omni_range = LIGHT_RANGE
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		add_child(l)
		_lights.append(l)
	# Posiciona já no primeiro frame.
	_refresh_lights(true)
	set_process(true)


func _process(delta: float) -> void:
	if _lights.is_empty():
		return
	_refresh_accum += delta
	if _refresh_accum >= LIGHT_REFRESH_INTERVAL:
		_refresh_accum = 0.0
		_refresh_lights(false)


func _refresh_lights(force: bool) -> void:
	if _lights.is_empty():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var pp := _player.global_position
	# Ordena os postes por distância ao jogador e liga os N mais próximos.
	var order: Array[int] = []
	for i in _lamp_positions.size():
		order.append(i)
	order.sort_custom(func(x: int, y: int) -> bool:
		return _lamp_positions[x].distance_squared_to(pp) \
			< _lamp_positions[y].distance_squared_to(pp))
	for i in _lights.size():
		var l := _lights[i]
		if i < order.size():
			var lp: Vector3 = _lamp_positions[order[i]]
			l.global_position = lp
			l.visible = lp.distance_to(pp) < 180.0
		else:
			l.visible = false


## Poste: cilindro cônico com base alargada (uma malha para todos os postes).
func _pole_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.loft([
		{"y": -0.5, "rx": 0.75, "rz": 0.75},
		{"y": -0.44, "rx": 0.58, "rz": 0.58},
		{"y": 0.10, "rx": 0.44, "rz": 0.44},
		{"y": 0.5, "rx": 0.36, "rz": 0.36},
	], 8)
	return b.commit()


## Cabeça da luminária: caixa achatada com braço e difusor inferior.
func _lamp_head_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.box(Vector3(1.0, 0.34, 0.32), Vector3(0, 0.05, 0))
	b.box(Vector3(0.34, 0.14, 0.22), Vector3(0, -0.18, 0))
	return b.commit()


## Poste de semáforo: mastro cilíndrico.
func _signal_pole_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.loft([
		{"y": -0.5, "rx": 0.62, "rz": 0.62},
		{"y": 0.5, "rx": 0.42, "rz": 0.42},
	], 7)
	return b.commit()


## Semáforo: caixa com três lentes (a lente ativa é o material emissivo).
func _signal_head_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.box(Vector3(1.0, 1.0, 1.0), Vector3.ZERO)
	b.box(Vector3(1.16, 0.10, 1.16), Vector3(0, 0.52, 0))
	b.box(Vector3(1.16, 0.10, 1.16), Vector3(0, -0.52, 0))
	return b.commit()


## Placa: poste fino + chapa (a cor vem do material).
func _sign_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.loft([
		{"y": -0.5, "rx": 0.038, "rz": 0.038},
		{"y": 0.5, "rx": 0.030, "rz": 0.030},
	], 6)
	b.box(Vector3(0.56, 0.26, 0.04), Vector3(0, 0.30, 0))
	return b.commit()


## Lixeira: corpo cilíndrico com tampa.
func _bin_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.loft([
		{"y": -0.5, "rx": 0.42, "rz": 0.42},
		{"y": -0.42, "rx": 0.46, "rz": 0.46},
		{"y": 0.34, "rx": 0.48, "rz": 0.48},
		{"y": 0.5, "rx": 0.52, "rz": 0.52},
	], 10)
	return b.commit()


func _in_scope(point: Vector2, scope: Rect2) -> bool:
	return scope.size == Vector2.ZERO or scope.has_point(point)


func _mm(mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := kit.make_multimesh(mesh, material, transforms.size())
	for i in transforms.size():
		mm.multimesh.set_instance_transform(i, transforms[i])
	add_child(mm)
	return mm


func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	return m


func instance_count() -> int:
	var total := 0
	for n in [_poles, _heads, _signal_poles, _signal_lights, _signs, _bins]:
		if n != null:
			total += n.multimesh.instance_count
	return total
