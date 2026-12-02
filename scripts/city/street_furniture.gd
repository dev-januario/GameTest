extends Node3D
class_name StreetFurniture
## Mobiliário urbano: postes de luz, semáforos, placas e lixeiras.
##
## Tudo em MultiMesh por categoria, com poucas centenas de instâncias por
## chunk. É o que faz a rua parecer cidade: sem postes, placas e semáforos,
## a malha viária parece um desenho técnico.

const LAMP_SPACING: float = 46.0
const SIGNAL_SPACING: float = 120.0
const SIGN_SPACING: float = 260.0
const BIN_SPACING: float = 130.0

var data: CityMapData
var kit: CityKit

var _poles: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _signal_poles: MultiMeshInstance3D
var _signal_lights: MultiMeshInstance3D
var _signs: MultiMeshInstance3D
var _bins: MultiMeshInstance3D


func setup(city_data: CityMapData, city_kit: CityKit) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_build(Rect2())


## Constrói apenas o mobiliário dentro do retângulo de um chunk.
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

	var lamp_red := _emissive(Color(1.0, 0.86, 0.55), 2.2)
	var sig_red := _emissive(Color(1.0, 0.18, 0.12), 1.6)
	var sig_green := _emissive(Color(0.20, 1.0, 0.35), 1.6)

	# --- Postes de iluminação ao longo de avenidas e arteriais ---
	for road in data.roads:
		var cls := int(road["class"])
		if cls != CityTypes.RoadClass.AVENUE and cls != CityTypes.RoadClass.ARTERIAL:
			continue
		if bool(road.get("bridge", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var vertical := absf(b.x - a.x) < 0.01
		var half_w := float(road["width"]) * 0.5 + 2.4
		var start := minf(a.y, b.y) if vertical else minf(a.x, b.x)
		var end := maxf(a.y, b.y) if vertical else maxf(a.x, b.x)
		var p := start + LAMP_SPACING * 0.5
		var side := 1.0
		while p < end:
			var point := Vector2(a.x + half_w * side, p) if vertical else Vector2(p, a.y + half_w * side)
			if not data.is_water(point) and _in_scope(point, scope):
				poles.append(Transform3D(
					Basis.from_scale(Vector3(0.16, 7.5, 0.16)),
					Vector3(point.x, 3.75, point.y)))
				# Braço da luminária apontando para a via.
				var arm_off := Vector2(-side * 0.9, 0.0) if vertical else Vector2(0.0, -side * 0.9)
				heads.append(Transform3D(
					Basis.from_scale(Vector3(0.5, 0.18, 1.9)) if vertical
					else Basis.from_scale(Vector3(1.9, 0.18, 0.5)),
					Vector3(point.x + arm_off.x, 7.4, point.y + arm_off.y)))
				side = -side
			p += LAMP_SPACING
	# --- Semáforos nos cruzamentos sinalizados ---
	for node in data.intersections:
		if not bool(node.get("signal", false)):
			continue
		var pos: Vector2 = node["pos"]
		if data.is_water(pos) or not _in_scope(pos, scope):
			continue
		for corner in [Vector2(7.0, 7.0), Vector2(-7.0, -7.0)]:
			var cp: Vector2 = pos + corner
			sig_poles.append(Transform3D(
				Basis.from_scale(Vector3(0.14, 4.2, 0.14)),
				Vector3(cp.x, 2.1, cp.y)))
			sig_lights.append(Transform3D(
				Basis.from_scale(Vector3(0.34, 0.34, 0.34)),
				Vector3(cp.x, 4.15, cp.y)))
	# --- Placas de rua e lixeiras ---
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if a.distance_to(b) < 60.0:
			continue
		var vertical := absf(b.x - a.x) < 0.01
		var half_w := float(road["width"]) * 0.5 + 1.8
		var start := minf(a.y, b.y) if vertical else minf(a.x, b.x)
		var end := maxf(a.y, b.y) if vertical else maxf(a.x, b.x)
		var p := start + SIGN_SPACING
		while p < end:
			var pt := Vector2(a.x + half_w, p) if vertical else Vector2(p, a.y + half_w)
			if not data.is_water(pt) and _in_scope(pt, scope):
				signs.append(Transform3D(
					Basis.from_scale(Vector3(0.10, 2.6, 0.10)),
					Vector3(pt.x, 1.3, pt.y)))
			p += SIGN_SPACING
		var q := start + BIN_SPACING
		while q < end:
			var pt2 := Vector2(a.x - half_w, q) if vertical else Vector2(q, a.y - half_w)
			if not data.is_water(pt2) and _in_scope(pt2, scope):
				bins.append(Transform3D(
					Basis.from_scale(Vector3(0.55, 0.85, 0.55)),
					Vector3(pt2.x, 0.42, pt2.y)))
			q += BIN_SPACING

	_poles = _mm(kit.unit_box(), kit.metal_dark, poles)
	_heads = _mm(kit.unit_box(), lamp_red, heads)
	_signal_poles = _mm(kit.unit_box(), kit.metal_dark, sig_poles)
	_signal_lights = _mm(kit.unit_box(), sig_red, sig_lights)
	_signs = _mm(kit.unit_box(), kit.metal, signs)
	_bins = _mm(kit.unit_box(), kit.metal_dark, bins)


## True se o ponto pertence ao escopo (retângulo vazio = mapa inteiro).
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


## Contagem de instâncias (diagnóstico/testes).
func instance_count() -> int:
	var total := 0
	for n in [_poles, _heads, _signal_poles, _signal_lights, _signs, _bins]:
		if n != null:
			total += n.multimesh.instance_count
	return total