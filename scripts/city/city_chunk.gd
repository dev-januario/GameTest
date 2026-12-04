extends Node3D
class_name CityChunk
## Converte os dados de UM chunk em geometria, seguindo o relevo.
##
## PROMPT 04: a malha deixou de ser uma grade plana. Agora:
##  - a pista, a calçada e a colisão de cada via são polígonos que SOBEM e
##    DESÇEM com o terreno (altitude lida do TerrainHeightfield);
##  - prédios são apoiados na altitude local do lote;
##  - a ferrovia (trilhos, dormentes, passagens de nível) é desenhada;
##  - as superfícies usam ArrayMesh (não caixas alinhadas aos eixos), então
##    vias diagonais e curvas funcionam.
##
## Desempenho: MultiMesh por categoria; pista e calçadas usam uma malha única
## por chunk.

var chunk_index: Vector2i = Vector2i.ZERO
var detailed: bool = false
var building_count: int = 0

var _data: CityMapData
var _kit: CityKit
var _rect: Rect2
var _collision_body: StaticBody3D
var _water_material: ShaderMaterial
var _seabed_rects: Array[Rect2] = []
var _riverbed_rects: Array[Rect2] = []
var _sea_barriers: Array[Rect2] = []
var _deep_sea_rects: Array[Rect2] = []

const WATER_BED_DEPTH: float = -0.25
const RIVER_BED_DEPTH: float = 0.15
const WADE_WIDTH: float = 6.0
const WADE_BARRIER_HEIGHT: float = 6.0
const TERRAIN_CELL: float = 25.0


func build(data: CityMapData, index: Vector2i, kit: CityKit, want_detail: bool) -> void:
	_data = data
	_kit = kit
	chunk_index = index
	detailed = want_detail
	_rect = data.chunk_rect(index)
	_kit.ensure_built()
	name = "Chunk_%d_%d" % [index.x, index.y]

	_build_water()
	_build_roads()
	_build_medians()
	_build_sidewalks()
	_build_buildings()
	_build_parks_and_parking()
	_build_special_structures()
	_build_railways()
	if detailed:
		_build_poi_markers()
		var marks := RoadMarkings.new()
		marks.name = "Markings"
		add_child(marks)
		marks.build_for_rect(_data, _kit, _rect)
		_build_speed_bumps()
		_build_vertical_signs()
		var furn := StreetFurniture.new()
		furn.name = "Furniture"
		add_child(furn)
		furn.build_for_rect(_data, _kit, _rect)
		var terr := TerrainFeatures.new()
		terr.name = "Terrain"
		add_child(terr)
		terr.build_for_rect(_data, _kit, _rect)

	_collision_body = StaticBody3D.new()
	_collision_body.name = "Collision"
	_collision_body.collision_layer = 1
	_collision_body.collision_mask = 0
	add_child(_collision_body)
	_build_collision()


# -------------------------------------------------------------- Água -----

func _build_water() -> void:
	_build_coast()
	_build_river()
	_build_sea_wall()


func _build_coast() -> void:
	if _data.coast.is_empty():
		return
	var beach: Rect2 = _data.coast.get("beach_rect", Rect2())
	var sea: Rect2 = _data.coast.get("sea_rect", Rect2())

	var beach_patch := beach.intersection(_rect)
	if beach_patch.size.x > 0.1 and beach_patch.size.y > 0.1:
		add_child(_box_mesh(beach_patch, -0.05, 0.18, _kit.sand))
		var foam := _foam_strip(beach, sea)
		var foam_patch := foam.intersection(_rect)
		if foam_patch.size.x > 0.1 and foam_patch.size.y > 0.1:
			add_child(_box_mesh(foam_patch, 0.14, 0.05, _kit.foam))

	var sea_patch := sea.intersection(_rect)
	if sea_patch.size.x > 0.1 and sea_patch.size.y > 0.1:
		var water := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = sea_patch.size
		water.mesh = plane
		water.material_override = _get_water_material()
		water.position = Vector3(sea_patch.get_center().x, 0.0, sea_patch.get_center().y)
		add_child(water)
		add_child(_box_mesh(sea_patch, -3.4, 0.2, _kit.seabed))
		_deep_sea_rects.append(sea_patch)
		var wade := (coast_wade_rect() as Rect2).intersection(_rect)
		if wade.size.x > 0.1 and wade.size.y > 0.1:
			add_child(_box_mesh(wade, WATER_BED_DEPTH - 0.2, 0.2, _kit.seabed))
			_seabed_rects.append(wade)
		var barrier := (coast_barrier_rect() as Rect2).intersection(_rect)
		if barrier.size.x > 0.01 and barrier.size.y > 0.01:
			_sea_barriers.append(barrier)


func _add_river_bed(rect: Rect2) -> void:
	var bed_y := -RIVER_BED_DEPTH - 0.2
	add_child(_box_mesh(rect, bed_y, 0.2, _kit.riverbed))
	_riverbed_rects.append(rect)


func coast_wade_rect() -> Rect2:
	return _data.coast.get("wade_rect", Rect2())


func coast_barrier_rect() -> Rect2:
	return _data.coast.get("barrier_rect", Rect2())


func _foam_strip(beach: Rect2, sea: Rect2) -> Rect2:
	var side := String(_data.coast.get("side", "east"))
	var width := 2.5
	match side:
		"west":
			return Rect2(Vector2(beach.end.x - width, beach.position.y),
				Vector2(width, beach.size.y))
		"north":
			return Rect2(Vector2(beach.position.x, beach.end.y - width),
				Vector2(beach.size.x, width))
		"south":
			return Rect2(Vector2(beach.position.x, beach.position.y),
				Vector2(beach.size.x, width))
		_:
			return Rect2(Vector2(beach.end.x - width, beach.position.y),
				Vector2(width, beach.size.y))


func _get_water_material() -> ShaderMaterial:
	if _water_material == null:
		_water_material = ShaderMaterial.new()
		_water_material.shader = load("res://shaders/water.gdshader")
	return _water_material


func _build_river() -> void:
	if _data.river.is_empty() or not bool(_data.river.get("enabled", false)):
		return
	for water in _data.river.get("water_rects", []):
		var patch := (water as Rect2).intersection(_rect)
		if patch.size.x <= 0.1 or patch.size.y <= 0.1:
			continue
		_add_river_bed(patch)
		var surface := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = patch.size
		surface.mesh = plane
		surface.material_override = _get_water_material()
		surface.position = Vector3(patch.get_center().x, -1.1, patch.get_center().y)
		add_child(surface)
	_build_bridges()


func _build_bridges() -> void:
	for bridge in _data.river.get("bridges", []):
		var a: Vector2 = bridge.get("a", Vector2.ZERO)
		var b: Vector2 = bridge.get("b", Vector2.ZERO)
		if a == Vector2.ZERO and b == Vector2.ZERO:
			continue
		var road := {"a": a, "b": b, "width": float(bridge.get("width", 10.0))}
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		var quad := RoadGeometry.road_quad_xz(road)
		var verts := PackedVector3Array([
			Vector3(quad[0].x, 0.45, quad[0].y),
			Vector3(quad[1].x, 0.45, quad[1].y),
			Vector3(quad[2].x, 0.45, quad[2].y),
			Vector3(quad[3].x, 0.45, quad[3].y),
		])
		add_child(_mesh_from_quads([verts], _kit.asphalt_light, "BridgeDeck"))
		_add_rail(quad[0], quad[1], 0.45, 0.9)
		_add_rail(quad[3], quad[2], 0.45, 0.9)


func _add_rail(p0: Vector2, p1: Vector2, base: float, height: float) -> void:
	var mid := (p0 + p1) * 0.5
	var dir := (p1 - p0)
	var length := dir.length()
	if length < 0.1:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(length, height, 0.25)
	box.material = _kit.metal
	mi.mesh = box
	mi.position = Vector3(mid.x, base + height * 0.5, mid.y)
	mi.rotation.y = atan2(dir.y, dir.x)
	add_child(mi)


func _river_span_at(z: float) -> Rect2:
	var min_x := INF
	var max_x := -INF
	for water in _data.river.get("water_rects", []):
		var r: Rect2 = water
		if z >= r.position.y - 1.0 and z <= r.end.y + 1.0:
			min_x = minf(min_x, r.position.x)
			max_x = maxf(max_x, r.end.x)
	if min_x == INF:
		return Rect2()
	return Rect2(Vector2(min_x, z - 1.0), Vector2(max_x - min_x, 2.0))


func _build_sea_wall() -> void:
	if _data.coast.is_empty():
		return
	var wall: Rect2 = _data.coast.get("wall_rect", Rect2())
	if not _rect.intersects(wall):
		return
	var height := float(_data.coast.get("wall_height", 40.0))
	var patch := wall.intersection(_rect)
	if patch.size.x <= 0.01 and patch.size.y <= 0.01:
		return
	var body := StaticBody3D.new()
	body.name = "SeaWall"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(patch.size.x, 1.0), height, maxf(patch.size.y, 1.0))
	shape.shape = box
	shape.position = Vector3(patch.get_center().x, height * 0.5, patch.get_center().y)
	body.add_child(shape)


# ------------------------------------------------------------- Vias ------

func _build_roads() -> void:
	# Pista subdividida seguindo o relevo, com asfalto POR CATEGORIA (identidade
	# visual da hierarquia viária). Agrupa por classe para poucas draw calls.
	var by_mat: Dictionary = {}   # material_key -> Array[quad]
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if bool(road.get("tunnel", false)):
			continue
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		var cls := int(road.get("class", CityTypes.RoadClass.STREET))
		var key := cls
		if not by_mat.has(key):
			by_mat[key] = []
		for q in RoadGeometry.road_quads_3d(road, _data):
			(by_mat[key] as Array).append(q)
	var idx := 0
	for key in by_mat:
		var quads: Array = by_mat[key]
		if quads.is_empty():
			continue
		var typed: Array[PackedVector3Array] = []
		for q in quads:
			typed.append(q)
		add_child(_mesh_from_quads(typed, _kit.asphalt_for_class(int(key)),
			"RoadSurface_%d" % idx))
		idx += 1


func _build_sidewalks() -> void:
	var quads: Array[PackedVector3Array] = []
	var curbs: Array[PackedVector3Array] = []
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if bool(road.get("tunnel", false)):
			continue
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		for side in [1.0, -1.0]:
			for seg in RoadGeometry.sidewalk_quads_3d(road, side, _data):
				var c := _poly_center(seg)
				if _data.is_water(Vector2(c.x, c.z)):
					continue
				quads.append(seg)
			for face in RoadGeometry.curb_quads_3d(road, side, _data):
				var cf := _poly_center(face)
				if _data.is_water(Vector2(cf.x, cf.z)):
					continue
				curbs.append(face)
	if not quads.is_empty():
		add_child(_mesh_from_quads(quads, _kit.sidewalk, "Sidewalks"))
	if not curbs.is_empty():
		add_child(_mesh_from_quads(curbs, _kit.curb, "Curbs"))


func _poly_center(poly: PackedVector3Array) -> Vector3:
	var acc := Vector3.ZERO
	for p in poly:
		acc += p
	return acc / float(maxi(1, poly.size()))


func _mesh_from_quads(quads: Array[PackedVector3Array], mat: Material,
		node_name: String) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for quad in quads:
		if quad.size() < 4:
			continue
		var base := verts.size()
		var n := (quad[1] - quad[0]).cross(quad[3] - quad[0])
		n = n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
		# A NORMAL deve apontar para CIMA (pista/calçada/faixa são horizontais).
		# Com a normal para baixo a superfície fica sem luz solar e aparece
		# PRETA. O winding NÃO muda (o mesmo usado no chão, que é visível).
		if n.y < 0.0:
			n = -n
		for p in quad:
			verts.append(p)
			normals.append(n)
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


func _box_mesh(rect: Rect2, y: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, height, rect.size.y)
	box.material = mat
	mi.mesh = box
	mi.position = Vector3(rect.get_center().x, y + height * 0.5, rect.get_center().y)
	return mi


# --------------------------------------------------------- Prédios -------

func _build_buildings() -> void:
	var in_chunk: Array[Dictionary] = []
	for idx in _data.buildings_in_chunk(chunk_index):
		var b: Dictionary = _data.buildings[int(idx)]
		var center: Vector2 = (b["rect"] as Rect2).get_center()
		if _rect.has_point(center):
			in_chunk.append(b)
	building_count = in_chunk.size()
	if in_chunk.is_empty():
		return

	var mm := _kit.make_multimesh(_kit.unit_box(), _kit.facade_material,
		in_chunk.size(), true)
	mm.name = "Buildings"
	for i in in_chunk.size():
		var b: Dictionary = in_chunk[i]
		var r: Rect2 = b["rect"]
		var h := float(b["height"])
		var center := r.get_center()
		var base_y := float(b.get("base_y", _data.height_at(center)))
		mm.multimesh.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3(r.size.x, h, r.size.y)),
			Vector3(center.x, base_y + h * 0.5, center.y)))
		var color: Color = b["color"]
		mm.multimesh.set_instance_custom_data(i,
			Color(color.r, color.g, color.b, float(b["glass"])))
	add_child(mm)

	_build_roof_details(in_chunk)
	_build_style_details(in_chunk)


func _build_style_details(buildings: Array[Dictionary]) -> void:
	var pitched: Array[Transform3D] = []
	var awnings: Array[Transform3D] = []
	var spires: Array[Transform3D] = []
	var tanks: Array[Transform3D] = []
	var chimneys: Array[Transform3D] = []

	for b in buildings:
		var r: Rect2 = b["rect"]
		var h := float(b["height"])
		var c := r.get_center()
		var base_y := float(b.get("base_y", _data.height_at(c)))
		var style := String(b.get("style", "generic"))
		match style:
			"house", "terrace":
				# Telhado de duas águas com beiral: cobre a casa inteira e
				# projeta ~0,4 m além das paredes (leitura de casa, não de caixa).
				var roof_h := clampf(minf(r.size.x, r.size.y) * 0.30, 0.9, 3.2)
				pitched.append(Transform3D(
					Basis.from_scale(Vector3(r.size.x + 0.8, roof_h, r.size.y + 0.8)),
					Vector3(c.x, base_y + h + roof_h * 0.5, c.y)))
			"shopfront", "mixed":
				var front: Vector2 = b["front"]
				var off := front * (r.size.y * 0.5 - 0.6)
				awnings.append(Transform3D(
					Basis.from_scale(Vector3(r.size.x * 0.9, 0.22, 1.8)),
					Vector3(c.x + off.x, base_y + 3.2, c.y + off.y)))
			"apartment":
				tanks.append(Transform3D(
					Basis.from_scale(Vector3(1.6, 1.4, 1.6)),
					Vector3(c.x + r.size.x * 0.2, base_y + h + 0.7, c.y + r.size.y * 0.2)))
			"warehouse":
				chimneys.append(Transform3D(
					Basis.from_scale(Vector3(1.1, 9.0, 1.1)),
					Vector3(c.x, base_y + h + 4.5, c.y)))
			"tower":
				tanks.append(Transform3D(
					Basis.from_scale(Vector3(r.size.x * 0.5, 0.9, r.size.y * 0.5)),
					Vector3(c.x, base_y + h + 0.45, c.y)))
			"church":
				spires.append(Transform3D(
					Basis.from_scale(Vector3(3.2, h * 1.5, 3.2)),
					Vector3(c.x, base_y + h * 0.75, c.y)))

	_mm_opt_mesh(pitched, _kit.roof_tile, _kit.unit_gable(), "PitchedRoofs")
	_mm_opt(awnings, _kit.awning, "Awnings")
	_mm_opt(spires, _kit.concrete, "Spires")
	_mm_opt(tanks, _kit.metal, "WaterTanks")
	_mm_opt(chimneys, _kit.concrete, "Chimneys")


func _mm_opt(transforms: Array[Transform3D], material: Material, node_name: String) -> void:
	_mm_opt_mesh(transforms, material, _kit.unit_box(), node_name)


func _mm_opt_mesh(transforms: Array[Transform3D], material: Material,
		mesh: Mesh, node_name: String) -> void:
	if transforms.is_empty():
		return
	var mm := _kit.make_multimesh(mesh, material, transforms.size())
	mm.name = node_name
	for i in transforms.size():
		mm.multimesh.set_instance_transform(i, transforms[i])
	add_child(mm)


func _build_roof_details(buildings: Array[Dictionary]) -> void:
	var mm := _kit.make_multimesh(_kit.unit_box(), _kit.concrete, buildings.size())
	mm.name = "Roofs"
	var idx := 0
	for b in buildings:
		var r: Rect2 = b["rect"]
		var h := float(b["height"])
		var c := r.get_center()
		var base_y := float(b.get("base_y", _data.height_at(c)))
		mm.multimesh.set_instance_transform(idx, Transform3D(
			Basis.from_scale(Vector3(r.size.x + 0.5, 0.25, r.size.y + 0.5)),
			Vector3(c.x, base_y + h + 0.12, c.y)))
		idx += 1
	add_child(mm)


# ------------------------------------------------- Canteiro central -------

## Canteiro central (median) de arteriais/rodovias: faixa gramada elevada entre
## os sentidos. Só em vias largas e retas o bastante para não invadir as faixas.
func _build_medians() -> void:
	var quads: Array[PackedVector3Array] = []
	var sw := 1.4
	for road in _data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var prof := RoadGeometry.paint_profile(int(road.get("class", CityTypes.RoadClass.STREET)))
		if not bool(prof["median"]):
			continue
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 30.0:
			continue
		# Trecho central (deixa as bocas dos cruzamentos livres).
		var p0 := 12.0
		var p1 := length - 12.0
		var step := RoadGeometry.LENGTH_STEP
		var p := p0
		while p < p1:
			var c0 := a + dir * p
			var c1 := a + dir * minf(p + step, p1)
			var q := PackedVector3Array([
				Vector3(c0.x - nrm.x * sw, 0.0, c0.y - nrm.y * sw),
				Vector3(c1.x - nrm.x * sw, 0.0, c1.y - nrm.y * sw),
				Vector3(c1.x + nrm.x * sw, 0.0, c1.y + nrm.y * sw),
				Vector3(c0.x + nrm.x * sw, 0.0, c0.y + nrm.y * sw),
			])
			for k in 4:
				var pt := Vector2(q[k].x, q[k].z)
				q[k] = Vector3(pt.x, _data.height_at(pt) + CityTypes.CURB_HEIGHT + 0.05, pt.y)
			quads.append(q)
			p += step
	if quads.is_empty():
		return
	add_child(_mesh_from_quads(quads, _kit.median_grass, "Medians"))


# ----------------------------------------------------- Lombadas -----------

## Lombadas (redutores de velocidade) em ruas residenciais/comerciais: uma
## rampa de duas faces com colisão, baixa o suficiente para não "saltar".
func _build_speed_bumps() -> void:
	var mesh_quads: Array[PackedVector3Array] = []
	for road in _data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var cls := int(road.get("class", CityTypes.RoadClass.STREET))
		if cls != CityTypes.RoadClass.RESIDENTIAL and cls != CityTypes.RoadClass.STREET \
				and cls != CityTypes.RoadClass.COMMERCIAL:
			continue
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 70.0:
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var half := float(road["width"]) * 0.5
		# Uma lombada a cada ~90 m, a partir de 45 m.
		var p := 45.0
		while p < length - 45.0:
			var c := a + dir * p
			if _rect.has_point(c) and not _data.is_water(c):
				_add_bump_mesh(mesh_quads, c, dir, nrm, half, road)
			p += 90.0
	if not mesh_quads.is_empty():
		add_child(_mesh_from_quads(mesh_quads, _kit.bump_yellow, "SpeedBumps"))


## Lombada: prisma de duas rampas (subida/descida) com topo plano curto.
func _add_bump_mesh(out: Array[PackedVector3Array], c: Vector2, dir: Vector2,
		nrm: Vector2, half: float, road: Dictionary) -> void:
	var run := 1.6      # comprimento de cada rampa
	var top := 0.9      # topo plano
	var hgt := 0.12     # altura (moderada)
	var y0 := _data.height_at(c)
	# 3 faixas: sobe, topo, desce.
	var segs := [
		{"d0": -run - top * 0.5, "d1": -top * 0.5, "h0": 0.0, "h1": hgt},
		{"d0": -top * 0.5, "d1": top * 0.5, "h0": hgt, "h1": hgt},
		{"d0": top * 0.5, "d1": run + top * 0.5, "h0": hgt, "h1": 0.0},
	]
	for seg in segs:
		var c0: Vector2 = c + dir * float(seg["d0"])
		var c1: Vector2 = c + dir * float(seg["d1"])
		var h0: float = y0 + float(seg["h0"]) + RoadGeometry.ROAD_LIFT
		var h1: float = y0 + float(seg["h1"]) + RoadGeometry.ROAD_LIFT
		out.append(PackedVector3Array([
			Vector3(c0.x - nrm.x * half, h0, c0.y - nrm.y * half),
			Vector3(c1.x - nrm.x * half, h1, c1.y - nrm.y * half),
			Vector3(c1.x + nrm.x * half, h1, c1.y + nrm.y * half),
			Vector3(c0.x + nrm.x * half, h0, c0.y + nrm.y * half),
		]))


# ------------------------------------------------ Sinalização vertical ----

## Placas verticais (padrão brasileiro): PARE (octógono vermelho), velocidade
## máxima (círculo), travessia de pedestres. Em MultiMesh por tipo.
func _build_vertical_signs() -> void:
	var stop_plates: Array[Transform3D] = []
	var speed_plates: Array[Transform3D] = []
	var poles: Array[Transform3D] = []
	var plates_white: Array[Transform3D] = []
	for node in _data.intersections:
		var pos: Vector2 = node["pos"]
		if _data.is_water(pos) or not _rect.has_point(pos):
			continue
		if not bool(node.get("signal", false)):
			continue
		var gy := _data.height_at(pos)
		# Placa PARE aproximando o cruzamento por uma via não-preferencial.
		var roads: Array = node["roads"]
		if roads.is_empty():
			continue
		var road := _road_by_id(int(roads[0]))
		if road.is_empty():
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var half := float(road["width"]) * 0.5
		var side := -1.0 if pos.distance_to(road["a"]) < pos.distance_to(road["b"]) else 1.0
		var base := pos + dir * 6.0 * side + nrm * (half + 0.8)
		var by := _data.height_at(base)
		poles.append(Transform3D(Basis.from_scale(Vector3(0.08, 2.4, 0.08)),
			Vector3(base.x, by + 1.2, base.y)))
		stop_plates.append(Transform3D(
			Basis(Vector3.UP, atan2(dir.x, dir.y)) * Basis.from_scale(Vector3(0.7, 0.7, 0.06)),
			Vector3(base.x, by + 2.1, base.y)))
	# Velocidade: placas em vias residenciais/comerciais (30/40 km/h).
	for road in _data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var cls := int(road.get("class", CityTypes.RoadClass.STREET))
		if cls != CityTypes.RoadClass.RESIDENTIAL and cls != CityTypes.RoadClass.COMMERCIAL:
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 80.0:
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var half := float(road["width"]) * 0.5
		var p := 40.0
		while p < length - 40.0:
			var base := a + dir * p + nrm * (half + 0.7)
			if _rect.has_point(base) and not _data.is_water(base):
				var by := _data.height_at(base)
				poles.append(Transform3D(Basis.from_scale(Vector3(0.07, 2.2, 0.07)),
					Vector3(base.x, by + 1.1, base.y)))
				speed_plates.append(Transform3D(
					Basis(Vector3.UP, atan2(dir.x, dir.y)) * Basis.from_scale(Vector3(0.6, 0.6, 0.06)),
					Vector3(base.x, by + 1.95, base.y)))
			p += 120.0
	_mm_add(poles, _kit.sign_pole, "SignPoles")
	_mm_add(stop_plates, _kit.sign_red, "StopSigns")
	_mm_add(speed_plates, _kit.sign_white, "SpeedSigns")


func _mm_add(transforms: Array[Transform3D], material: Material, node_name: String) -> void:
	if transforms.is_empty():
		return
	var mm := _kit.make_multimesh(_kit.unit_box(), material, transforms.size())
	mm.name = node_name
	for i in transforms.size():
		mm.multimesh.set_instance_transform(i, transforms[i])
	add_child(mm)


func _road_by_id(id: int) -> Dictionary:
	for road in _data.roads:
		if int(road["id"]) == id:
			return road
	return {}


# ----------------------------------------------------- Parque / pátio ----

func _build_parks_and_parking() -> void:
	for idx in _data.blocks_in_chunk(chunk_index):
		var block: Dictionary = _data.blocks[int(idx)]
		var r: Rect2 = block["rect"]
		if not _rect.intersects(r):
			continue
		var patch := r.intersection(_rect)
		if patch.size.x <= 0.5 or patch.size.y <= 0.5:
			continue
		var base_y := float(block.get("base_y", _data.height_at(patch.get_center())))
		if block.get("park", false):
			add_child(_box_mesh(patch, base_y + 0.02, 0.12, _kit.grass))
		elif block.get("parking", false):
			add_child(_box_mesh(patch, base_y + 0.02, 0.10, _kit.parking))


# ------------------------------------------------ Estruturas especiais ---

func _build_special_structures() -> void:
	_build_viaducts()
	_build_roundabout()
	_build_trevos()


func _build_viaducts() -> void:
	for v in _data.viaducts:
		var start: Vector2 = v["start"]
		var end: Vector2 = v["end"]
		var width := float(v["width"])
		var height := float(v["height"])
		var ramp := float(v["ramp_length"])
		var deck_rect := Rect2(
			Vector2(minf(start.x, end.x), start.y - width * 0.5),
			Vector2(absf(end.x - start.x), width))
		if not _rect.intersects(deck_rect.grow(ramp)):
			continue
		var deck_patch := deck_rect.intersection(_rect)
		if deck_patch.size.x > 0.1 and deck_patch.size.y > 0.1:
			add_child(_box_mesh(deck_patch, height, 0.7, _kit.asphalt_light))
			var rail_n := Rect2(Vector2(deck_patch.position.x, deck_patch.position.y),
				Vector2(deck_patch.size.x, 0.25))
			var rail_s := Rect2(Vector2(deck_patch.position.x,
				deck_patch.end.y - 0.25), Vector2(deck_patch.size.x, 0.25))
			add_child(_box_mesh(rail_n, height + 0.7, 0.9, _kit.metal))
			add_child(_box_mesh(rail_s, height + 0.7, 0.9, _kit.metal))
			var px := deck_patch.position.x
			while px < deck_patch.end.x:
				var pillar := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(1.1, height, 1.1)
				box.material = _kit.concrete
				pillar.mesh = box
				pillar.position = Vector3(px + 0.55, height * 0.5, start.y)
				add_child(pillar)
				px += 24.0
		_add_ramp(Vector2(start.x - ramp * 0.5, start.y), ramp, width, height, -1.0)
		_add_ramp(Vector2(end.x + ramp * 0.5, end.y), ramp, width, height, 1.0)


func _add_ramp(center: Vector2, length: float, width: float, height: float, dir: float) -> void:
	var rect := Rect2(Vector2(center.x - length * 0.5, center.y - width * 0.5),
		Vector2(length, width))
	if not _rect.intersects(rect):
		return
	var slope := atan2(height, length)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(length / cos(slope), 0.6, width)
	box.material = _kit.asphalt_light
	mi.mesh = box
	mi.rotation.z = slope * dir
	mi.position = Vector3(center.x, height * 0.5, center.y)
	add_child(mi)


func _build_roundabout() -> void:
	if _data.roundabout_radius <= 0.0:
		return
	var c := _data.roundabout_center
	var r := _data.roundabout_radius
	if not _rect.intersects(Rect2(c - Vector2(r, r), Vector2(r * 2.0, r * 2.0))):
		return
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = 0.06
	cyl.radial_segments = 24
	cyl.material = _kit.asphalt_light
	disc.mesh = cyl
	disc.position = Vector3(c.x, _data.height_at(c) + 0.04, c.y)
	add_child(disc)
	var isl := MeshInstance3D.new()
	var cyl2 := CylinderMesh.new()
	cyl2.top_radius = r * 0.45
	cyl2.bottom_radius = r * 0.45
	cyl2.height = 0.5
	cyl2.radial_segments = 16
	cyl2.material = _kit.grass
	isl.mesh = cyl2
	isl.position = Vector3(c.x, _data.height_at(c) + 0.25, c.y)
	add_child(isl)


func _build_trevos() -> void:
	for t in _data.trevos:
		var center: Vector2 = t["center"]
		if not _rect.intersects(Rect2(center - Vector2(30, 30), Vector2(60, 60))):
			continue
		var a: Vector2 = t.get("ramp_a", center)
		var b: Vector2 = t.get("ramp_b", center)
		var road := {"a": a, "b": b, "width": 5.0, "class": CityTypes.RoadClass.ACCESS}
		var quads := RoadGeometry.road_quads_3d(road, _data)
		add_child(_mesh_from_quads(quads, _kit.asphalt_light, "TrevoRamp"))


# ---------------------------------------------------------- Ferrovia ------

func _build_railways() -> void:
	for railway in _data.railways:
		var points: PackedVector2Array = railway["points"]
		var half := float(railway.get("width", 6.0)) * 0.5
		var rail_a: Array[PackedVector3Array] = []
		var rail_b: Array[PackedVector3Array] = []
		var sleepers: Array[Transform3D] = []
		for k in range(1, points.size()):
			var p0 := points[k - 1]
			var p1 := points[k]
			if not (_rect.grow(20.0).has_point(p0) or _rect.grow(20.0).has_point(p1)):
				continue
			var dir := (p1 - p0).normalized()
			var n := Vector2(-dir.y, dir.x)
			var gauge := 1.5
			rail_a.append(_rail_strip(p0, p1, n * gauge, 0.18))
			rail_b.append(_rail_strip(p0, p1, n * -gauge, 0.18))
			var seg_len := p0.distance_to(p1)
			var steps := maxi(1, int(seg_len / 6.0))
			for s in steps:
				var t := (float(s) + 0.5) / float(steps)
				var sp := p0.lerp(p1, t)
				if not _rect.has_point(sp):
					continue
				var y := _data.height_at(sp)
				sleepers.append(Transform3D(
					Basis(Vector3.UP, atan2(dir.y, dir.x)) * Basis.from_scale(
						Vector3(0.4, 0.12, half * 2.0)),
					Vector3(sp.x, y + 0.06, sp.y)))
		if not rail_a.is_empty():
			add_child(_mesh_from_quads(rail_a, _kit.metal_dark, "RailsA"))
			add_child(_mesh_from_quads(rail_b, _kit.metal_dark, "RailsB"))
		if not sleepers.is_empty():
			var sm := _kit.make_multimesh(_kit.unit_box(), _kit.trunk, sleepers.size())
			sm.name = "Sleepers"
			for i in sleepers.size():
				sm.multimesh.set_instance_transform(i, sleepers[i])
			add_child(sm)
		for crossing in railway.get("level_crossings", []):
			var pos: Vector2 = crossing["pos"]
			if not _rect.has_point(pos):
				continue
			var y := _data.height_at(pos)
			var plate := Rect2(pos - Vector2(4, 4), Vector2(8, 8))
			add_child(_box_mesh(plate, y + 0.02, 0.05, _kit.asphalt_light))


func _rail_strip(p0: Vector2, p1: Vector2, offset: Vector2, width: float) -> PackedVector3Array:
	var a := p0 + offset
	var b := p1 + offset
	var n := Vector2(-(b - a).y, (b - a).x).normalized() * width
	var ya := _data.height_at(a) + 0.16
	var yb := _data.height_at(b) + 0.16
	return PackedVector3Array([
		Vector3(a.x - n.x, ya, a.y - n.y),
		Vector3(b.x - n.x, yb, b.y - n.y),
		Vector3(b.x + n.x, yb, b.y + n.y),
		Vector3(a.x + n.x, ya, a.y + n.y),
	])


# ------------------------------------------------- POIs (detalhe) --------

func _build_poi_markers() -> void:
	var markers: Array[Transform3D] = []
	for poi in _data.pois_near(Vector3(_rect.get_center().x, 0.0, _rect.get_center().y),
			_rect.size.x, ""):
		var pos: Vector3 = poi["pos"]
		if not _rect.has_point(Vector2(pos.x, pos.z)):
			continue
		var y := _data.height_at(Vector2(pos.x, pos.z))
		markers.append(Transform3D(Basis.from_scale(Vector3(0.9, 0.35, 0.12)),
			Vector3(pos.x, y + 4.0, pos.z)))
	if markers.is_empty():
		return
	var mm := _kit.make_multimesh(_kit.unit_box(), _kit.poi_glow, markers.size())
	mm.name = "PoiSigns"
	mm.visibility_range_end = 900.0
	mm.visibility_range_end_margin = 60.0
	for i in markers.size():
		mm.multimesh.set_instance_transform(i, markers[i])
	add_child(mm)


# -------------------------------------------------------- Colisão --------

func _build_collision() -> void:
	for idx in _data.buildings_in_chunk(chunk_index):
		var b: Dictionary = _data.buildings[int(idx)]
		var center: Vector2 = (b["rect"] as Rect2).get_center()
		if not _rect.has_point(center):
			continue
		var r: Rect2 = b["rect"]
		var h := float(b["height"])
		var base_y := float(b.get("base_y", _data.height_at(center)))
		_add_collision_box(Vector3(center.x, base_y + h * 0.5, center.y),
			Vector3(r.size.x, h, r.size.y))

	# Calçadas: colisão por subtrecho, com o TOPO exatamente em CURB_HEIGHT acima
	# do terreno. A base fica no próprio terreno (height_at), então o degrau do
	# meio-fio tem sempre 0,15 m — independente do relevo.
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if bool(road.get("tunnel", false)):
			continue
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		for side in [1.0, -1.0]:
			for seg in RoadGeometry.sidewalk_quads_3d(road, side, _data):
				var c := _poly_center(seg)
				if _data.is_water(Vector2(c.x, c.z)):
					continue
				var ground := _data.height_at(Vector2(c.x, c.z))
				var p0 := Vector2(seg[0].x, seg[0].z)
				var p1 := Vector2(seg[1].x, seg[1].z)
				var seg_len := p0.distance_to(p1)
				if seg_len < 0.05:
					continue
				var angle := atan2(p1.y - p0.y, p1.x - p0.x)
				_add_collision_box_rot(
					Vector3(c.x, ground + CityTypes.CURB_HEIGHT * 0.5, c.z),
					Vector3(seg_len + 0.15, CityTypes.CURB_HEIGHT,
						RoadGeometry.sidewalk_width(int(road.get("class", CityTypes.RoadClass.STREET)))),
					angle)

	for v in _data.viaducts:
		var start: Vector2 = v["start"]
		var end: Vector2 = v["end"]
		var width := float(v["width"])
		var height := float(v["height"])
		var deck_rect := Rect2(
			Vector2(minf(start.x, end.x), start.y - width * 0.5),
			Vector2(absf(end.x - start.x), width))
		var patch := deck_rect.intersection(_rect)
		if patch.size.x > 0.1 and patch.size.y > 0.1:
			_add_collision_box(
				Vector3(patch.get_center().x, height + 0.35, patch.get_center().y),
				Vector3(patch.size.x, 0.7, patch.size.y))
		_add_ramp_collision(Vector2(start.x - float(v["ramp_length"]) * 0.5, start.y),
			float(v["ramp_length"]), width, height, -1.0)
		_add_ramp_collision(Vector2(end.x + float(v["ramp_length"]) * 0.5, end.y),
			float(v["ramp_length"]), width, height, 1.0)

	for rect in _seabed_rects:
		_add_collision_box(
			Vector3(rect.get_center().x, WATER_BED_DEPTH - 0.2, rect.get_center().y),
			Vector3(rect.size.x, 0.4, rect.size.y))
	for rect in _riverbed_rects:
		_add_collision_box(
			Vector3(rect.get_center().x, -RIVER_BED_DEPTH - 0.2, rect.get_center().y),
			Vector3(rect.size.x, 0.4, rect.size.y))
	for rect in _deep_sea_rects:
		_add_collision_box(
			Vector3(rect.get_center().x, -5.3, rect.get_center().y),
			Vector3(rect.size.x, 4.0, rect.size.y))
	for rect in _sea_barriers:
		_add_collision_box(
			Vector3(rect.get_center().x, WADE_BARRIER_HEIGHT * 0.5, rect.get_center().y),
			Vector3(maxf(rect.size.x, 0.6), WADE_BARRIER_HEIGHT, maxf(rect.size.y, 0.6)))

	for bridge in _data.river.get("bridges", []):
		var a: Vector2 = bridge.get("a", Vector2.ZERO)
		var b: Vector2 = bridge.get("b", Vector2.ZERO)
		if a == Vector2.ZERO and b == Vector2.ZERO:
			continue
		var road := {"a": a, "b": b, "width": float(bridge.get("width", 10.0))}
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		var mid := a.lerp(b, 0.5)
		_add_collision_box(Vector3(mid.x, 0.22, mid.y),
			Vector3(a.distance_to(b), 0.45, float(bridge.get("width", 10.0))))

	for railway in _data.railways:
		var points: PackedVector2Array = railway["points"]
		for k in range(1, points.size()):
			var p0 := points[k - 1]
			var p1 := points[k]
			if not (_rect.has_point(p0) or _rect.has_point(p1)):
				continue
			var mid := p0.lerp(p1, 0.5)
			var y := _data.height_at(mid)
			_add_collision_box(Vector3(mid.x, y + 0.02, mid.y),
				Vector3(maxf(2.0, p0.distance_to(p1)), 0.08, float(railway.get("width", 6.0))))

	# Lombadas: colisão em prisma (rampa) para o jogador/veículo passar por cima.
	for road in _data.roads:
		if bool(road.get("bridge", false)) or bool(road.get("tunnel", false)):
			continue
		var cls := int(road.get("class", CityTypes.RoadClass.STREET))
		if cls != CityTypes.RoadClass.RESIDENTIAL and cls != CityTypes.RoadClass.STREET \
				and cls != CityTypes.RoadClass.COMMERCIAL:
			continue
		if not _rect.intersects(RoadGeometry.road_aabb(road)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 70.0:
			continue
		var dir := RoadGeometry.direction(road)
		var nrm := RoadGeometry.normal(road)
		var half := float(road["width"]) * 0.5
		var p := 45.0
		while p < length - 45.0:
			var c := a + dir * p
			if _rect.has_point(c) and not _data.is_water(c):
				_add_bump_collision(c, dir, nrm, half)
			p += 90.0


## Colisão da lombada em 3 degraus baixos (subida, topo, descida) — cada degrau
## bem abaixo do step_height, então não prende e não "salta".
func _add_bump_collision(c: Vector2, dir: Vector2, nrm: Vector2, half: float) -> void:
	var y0 := _data.height_at(c) + RoadGeometry.ROAD_LIFT
	var steps := [{"d": -1.0, "h": 0.06}, {"d": 0.0, "h": 0.12}, {"d": 1.0, "h": 0.06}]
	for st in steps:
		var cc: Vector2 = c + dir * float(st["d"])
		var h: float = float(st["h"])
		var ang := atan2(dir.y, dir.x)
		_add_collision_box_rot(Vector3(cc.x, y0 + h * 0.5, cc.y),
			Vector3(1.1, h, half * 2.0), ang)


func _add_ramp_collision(center: Vector2, length: float, width: float,
		height: float, dir: float) -> void:
	var rect := Rect2(Vector2(center.x - length * 0.5, center.y - width * 0.5),
		Vector2(length, width))
	if not _rect.intersects(rect):
		return
	var steps := 8
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var step_h := height * t
		var x := center.x + dir * (t - 0.5) * length
		_add_collision_box(Vector3(x, step_h * 0.5, center.y),
			Vector3(length / float(steps) + 0.05, step_h, width))


func _add_collision_box(center: Vector3, size: Vector3) -> void:
	if size.x <= 0.01 or size.y <= 0.01 or size.z <= 0.01:
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	_collision_body.add_child(shape)


## Caixa de colisão girada em torno do eixo Y (para calçadas em vias tortas).
func _add_collision_box_rot(center: Vector3, size: Vector3, angle: float) -> void:
	if size.x <= 0.01 or size.y <= 0.01 or size.z <= 0.01:
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	shape.rotation.y = -angle
	_collision_body.add_child(shape)


func stats() -> Dictionary:
	var collisions := 0
	if _collision_body != null:
		collisions = _collision_body.get_child_count()
	return {
		"buildings": building_count,
		"collisions": collisions,
		"children": get_child_count(),
		"detailed": detailed,
	}