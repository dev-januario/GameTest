extends Node3D
class_name RoadMarkings
## Sinalização horizontal (PROMPT 06): linhas centrais, divisórias de faixa,
## faixas de pedestres, linhas de retenção e demarcação de estacionamento.
##
## Tudo é gerado como quads finos que AMOSTRAM a altitude do terreno em cada
## vértice (RoadGeometry.marking_quad), então a pintura acompanha curvas,
## aclives e declives — nunca flutua sobre o asfalto.
##
## Consistência mapa↔mundo: o perfil de pintura vem de
## RoadGeometry.paint_profile(), a MESMA fonte usada pela hierarquia viária.

## Altura da pintura acima do asfalto (evita z-fighting).
const MARK_LIFT := RoadGeometry.ROAD_LIFT + 0.012

var data: CityMapData
var kit: CityKit

var _white: Array[PackedVector3Array] = []
var _yellow: Array[PackedVector3Array] = []


func build_for_rect(city_data: CityMapData, city_kit: CityKit, rect: Rect2) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_white.clear()
	_yellow.clear()

	_build_center_lines(rect)
	_build_lane_dividers(rect)
	_build_parking_marks(rect)
	_build_crosswalks(rect)

	if not _white.is_empty():
		add_child(_mesh(_white, kit.marking_white, "MarkingsWhite"))
	if not _yellow.is_empty():
		add_child(_mesh(_yellow, kit.marking_yellow, "MarkingsYellow"))


# ------------------------------------------------------- Linhas centrais ---

func _build_center_lines(scope: Rect2) -> void:
	for road in data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var prof := RoadGeometry.paint_profile(int(road["class"]))
		if not bool(prof["center"]):
			continue
		if not _rect_hits(scope, road):
			continue
		var dir := RoadGeometry.direction(road)
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 12.0:
			continue
		var target: Array = _yellow if String(prof["center_color"]) == "yellow" else _white
		# Arteriais/rodovias: linha contínua. Demais: tracejada.
		var solid := int(road["class"]) <= CityTypes.RoadClass.ARTERIAL
		var step := 8.0
		var p := 6.0
		while p < length - 6.0:
			var c := a + dir * p
			if _in_scope(scope, c) and not data.is_water(c):
				var seg_len := (step - 1.5) if not solid else step
				target.append(RoadGeometry.marking_quad(c, dir, seg_len, 0.14,
					data, MARK_LIFT))
			p += step


# ------------------------------------------------- Divisórias de faixa ----

func _build_lane_dividers(scope: Rect2) -> void:
	for road in data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var prof := RoadGeometry.paint_profile(int(road["class"]))
		if int(prof["lanes"]) < 2:
			continue
		if not _rect_hits(scope, road):
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		var half := float(road["width"]) * 0.5
		# Linhas tracejadas brancas separando faixas (a 1/4 e 3/4 da largura).
		for frac in [0.5]:
			var off := half * float(frac)
			var p := 6.0
			while p < length - 6.0:
				var c := a + dir * p + nrm * off
				if _in_scope(scope, c) and not data.is_water(c):
					_white.append(RoadGeometry.marking_quad(c, dir, 4.0, 0.12,
						data, MARK_LIFT))
				c = a + dir * p - nrm * off
				if _in_scope(scope, c) and not data.is_water(c):
					_white.append(RoadGeometry.marking_quad(c, dir, 4.0, 0.12,
						data, MARK_LIFT))
				p += 12.0


# ----------------------------------------------------- Estacionamento -----

func _build_parking_marks(scope: Rect2) -> void:
	for road in data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var prof := RoadGeometry.paint_profile(int(road["class"]))
		if not bool(prof["parking"]):
			continue
		if not _rect_hits(scope, road):
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 40.0:
			continue
		var half := float(road["width"]) * 0.5
		# Vagas paralelas: marcas curtas transversais na borda da pista.
		var p := 20.0
		while p < length - 20.0:
			for side: float in [1.0, -1.0]:
				var c: Vector2 = a + dir * p + nrm * (half - 0.5) * side
				if _in_scope(scope, c) and not data.is_water(c):
					# Marca transversal (perpendicular à via), 0,1 m.
					_white.append(RoadGeometry.marking_quad(c, nrm, 1.9, 0.10,
						data, MARK_LIFT))
			p += 6.0


# ------------------------------------------------- Faixas de pedestres ----

func _build_crosswalks(scope: Rect2) -> void:
	for node in data.intersections:
		var pos: Vector2 = node["pos"]
		if data.is_water(pos) or not _in_scope(scope, pos):
			continue
		if not bool(node.get("signal", false)) and int(node.get("id", 0)) % 3 != 0:
			continue
		var roads: Array = node["roads"]
		# Uma faixa de pedestres por aproximação, pouco antes do cruzamento.
		for rid in roads:
			var road := _road_by_id(int(rid))
			if road.is_empty():
				continue
			var dir := RoadGeometry.direction(road)
			var a: Vector2 = road["a"]
			# Distância da faixa até o cruzamento (entrada da caixa).
			var half := float(road["width"]) * 0.5
			var along := 5.0 + half
			var side := 1.0
			# Aproximação do cruzamento pelo lado de onde a via vem.
			if pos.distance_to(a) > pos.distance_to(road["b"]):
				side = -1.0
			var center := pos + dir * along * side
			_add_zebra(center, dir, float(road["width"]), scope)
			# Linha de retenção logo atrás da faixa.
			var stop_c := center + dir * (2.0) * side
			var lane_half := float(road["width"]) * 0.5 - 0.4
			if _in_scope(scope, stop_c) and not data.is_water(stop_c):
				_white.append(RoadGeometry.marking_quad(stop_c, RoadGeometry.normal(road),
					lane_half * 2.0, 0.30, data, MARK_LIFT))


## Faixa de pedestres (zebra): barras paralelas ao sentido de circulação,
## distribuídas na largura da via.
func _add_zebra(center: Vector2, dir: Vector2, width: float, scope: Rect2) -> void:
	var nrm := Vector2(-dir.y, dir.x)
	var stripe_w := 0.45
	var gap := 0.55
	var depth := 3.2
	var span := width - 1.0
	var offset := -span * 0.5
	while offset < span * 0.5:
		var c := center + nrm * (offset + stripe_w * 0.5)
		if _in_scope(scope, c) and not data.is_water(c):
			_white.append(RoadGeometry.marking_quad(c, dir, depth, stripe_w,
				data, MARK_LIFT))
		offset += stripe_w + gap


# --------------------------------------------------------------- Helpers ---

func _road_by_id(id: int) -> Dictionary:
	for road in data.roads:
		if int(road["id"]) == id:
			return road
	return {}


func _rect_hits(scope: Rect2, road: Dictionary) -> bool:
	return scope.intersects(RoadGeometry.road_aabb(road))


func _in_scope(scope: Rect2, p: Vector2) -> bool:
	return scope.size == Vector2.ZERO or scope.has_point(p)


func _mesh(quads: Array[PackedVector3Array], mat: Material, node_name: String) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for quad in quads:
		if quad.size() < 4:
			continue
		var base := verts.size()
		for p in quad:
			verts.append(p)
			normals.append(Vector3.UP)
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = am
	return mi
