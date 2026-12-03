extends Node3D
class_name CityChunk
## Converte os dados de UM chunk em geometria.
##
## Desempenho (renderer Compatibility):
##  - prédios: um único MultiMeshInstance3D por chunk (1 draw call) com
##    variação de fachada por INSTANCE_CUSTOM;
##  - calçadas, faixas, postes, árvores, placas: MultiMesh por categoria;
##  - colisão: um StaticBody3D por chunk com caixas (só em chunks próximos);
##  - detalhe (sinalização, mobiliário, árvores, placas de POI) só em chunks
##    próximos: é o LOD em granularidade de chunk.

var chunk_index: Vector2i = Vector2i.ZERO
var detailed: bool = false
var building_count: int = 0

var _data: CityMapData
var _kit: CityKit
var _rect: Rect2
var _collision_body: StaticBody3D
var _water_material: ShaderMaterial
## Retângulos de leito de água dentro deste chunk (recebem colisão rasa).
var _seabed_rects: Array[Rect2] = []
## Leito plano do rio (colisão rasa, sempre atravessável).
var _riverbed_rects: Array[Rect2] = []
var _sea_barriers: Array[Rect2] = []
var _deep_sea_rects: Array[Rect2] = []

## Profundidade do leito do MAR na faixa rasa (m abaixo do nível da rua).
## Precisa ser MENOR que o step_height do jogador (0,32 m) para que ele
## consiga sair da água andando — enquanto não houver natação.
const WATER_BED_DEPTH: float = -0.25
## Profundidade do leito do rio (m abaixo do nível da rua).
## Deve ficar BEM ABAIXO do step_height do jogador (0,32 m) para que ele consiga
## entrar e sair da água andando enquanto não houver natação. Usar 0,30 deixava
## só 0,02 m de margem e o jogador ficava preso na margem com a física real;
## 0,15 m garante subida confortável (a profundidade VISUAL vem do shader).
const RIVER_BED_DEPTH: float = 0.15
## Largura (m) da faixa rasa onde se pode entrar no mar a partir da praia.
const WADE_WIDTH: float = 6.0
## Altura (m) da barreira invisível no limite da faixa rasa.
const WADE_BARRIER_HEIGHT: float = 6.0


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
	_build_sidewalks()
	_build_buildings()
	_build_parks_and_parking()
	_build_special_structures()
	if detailed:
		_build_markings()
		_build_street_furniture()
		_build_poi_markers()
		# Mobiliário urbano (postes, semáforos, placas, lixeiras) do chunk.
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

	# Areia.
	var beach_patch := beach.intersection(_rect)
	if beach_patch.size.x > 0.1 and beach_patch.size.y > 0.1:
		add_child(_box_mesh(beach_patch, -0.05, 0.18, _kit.sand))
		# Espuma na linha da água (faixa clara junto ao mar).
		var foam := _foam_strip(beach, sea)
		var foam_patch := foam.intersection(_rect)
		if foam_patch.size.x > 0.1 and foam_patch.size.y > 0.1:
			add_child(_box_mesh(foam_patch, 0.14, 0.05, _kit.foam))

	# Superfície do mar.
	var sea_patch := sea.intersection(_rect)
	if sea_patch.size.x > 0.1 and sea_patch.size.y > 0.1:
		var water := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = sea_patch.size
		water.mesh = plane
		water.material_override = _get_water_material()
		water.position = Vector3(sea_patch.get_center().x, 0.0, sea_patch.get_center().y)
		add_child(water)
		# Leito profundo (visual, dá profundidade vista da praia) + colisão.
		# A colisão impede cair ao infinito se o jogador chegar aqui por
		# teleporte/depuração; a recuperação de fora-de-limites do CityWorld
		# o devolve à praia.
		add_child(_box_mesh(sea_patch, -3.4, 0.2, _kit.seabed))
		_deep_sea_rects.append(sea_patch)
		# Faixa rasa junto à praia: o jogador pode molhar os pés e sair
		# andando. Além dela, uma barreira impede atravessar o oceano a pé.
		#
		# IMPORTANTE: a faixa e a barreira vêm do retângulo GLOBAL em
		# data.coast e são recortadas por chunk. Calculá-las a partir do
		# pedaço de mar DESTE chunk criava uma faixa rasa nova a cada 60 m
		# (uma "prainha" no meio do oceano, com colisão solta).
		var wade := (coast_wade_rect() as Rect2).intersection(_rect)
		if wade.size.x > 0.1 and wade.size.y > 0.1:
			add_child(_box_mesh(wade, WATER_BED_DEPTH - 0.2, 0.2, _kit.seabed))
			_seabed_rects.append(wade)
		var barrier := (coast_barrier_rect() as Rect2).intersection(_rect)
		if barrier.size.x > 0.01 and barrier.size.y > 0.01:
			_sea_barriers.append(barrier)


## Leito do rio: uma única caixa rasa.
##
## Tentativas anteriores (leito de 3 m, degraus, rampas inclinadas) prendiam o
## jogador ou geravam centenas de colisores. A solução robusta é um leito
## plano a RIVER_BED_DEPTH (0,30 m), abaixo do step_height (0,32 m): o
## jogador entra, atravessa e sai andando sempre. A profundidade "visual" vem
## do shader da água, não da geometria.
func _add_river_bed(rect: Rect2) -> void:
	var bed_y := -RIVER_BED_DEPTH - 0.2
	add_child(_box_mesh(rect, bed_y, 0.2, _kit.riverbed))
	_riverbed_rects.append(rect)


## Faixa rasa global (vem de data.coast, recortada por chunk).
func coast_wade_rect() -> Rect2:
	return _data.coast.get("wade_rect", Rect2())


## Barreira global no limite da faixa rasa (recortada por chunk).
func coast_barrier_rect() -> Rect2:
	return _data.coast.get("barrier_rect", Rect2())


## Faixa rasa (a partir da areia) onde o jogador pode entrar na água.
func _wade_strip(sea: Rect2) -> Rect2:
	var depth := minf(WADE_WIDTH, sea.size.x if sea.size.x < sea.size.y else sea.size.y)
	match String(_data.coast.get("side", "east")):
		"west":
			return Rect2(sea.position, Vector2(depth, sea.size.y))
		"north":
			return Rect2(sea.position, Vector2(sea.size.x, depth))
		"south":
			return Rect2(Vector2(sea.position.x, sea.end.y - depth), Vector2(sea.size.x, depth))
		_:
			# Leste: o mar começa na borda da praia (sea.position.x). A faixa
			# rasa precisa ficar AQUI, não no fim do mar.
			return Rect2(sea.position, Vector2(depth, sea.size.y))


## Barreira fina no limite da faixa rasa (impede atravessar o mar a pé).
func _wade_barrier(sea: Rect2) -> Rect2:
	var depth := minf(WADE_WIDTH, sea.size.x if sea.size.x < sea.size.y else sea.size.y)
	var t := 0.6
	match String(_data.coast.get("side", "east")):
		"west":
			return Rect2(Vector2(sea.position.x + depth, sea.position.y), Vector2(t, sea.size.y))
		"north":
			return Rect2(Vector2(sea.position.x, sea.position.y + depth), Vector2(sea.size.x, t))
		"south":
			return Rect2(Vector2(sea.position.x, sea.end.y - depth - t), Vector2(sea.size.x, t))
		_:
			return Rect2(Vector2(sea.position.x + depth, sea.position.y), Vector2(t, sea.size.y))


## Faixa estreita de espuma na divisa entre areia e mar.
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
	var width := float(_data.river.get("width", 0.0))
	for water in _data.river.get("water_rects", []):
		var patch := (water as Rect2).intersection(_rect)
		if patch.size.x <= 0.1 or patch.size.y <= 0.1:
			continue
		# Leito do rio com margens inclinadas em degraus: água mais funda no
		# centro, mas sempre atravessável a pé (sem natação). Cada degrau fica
		# abaixo do step_height do jogador, então entra e sai sem prender.
		_add_river_bed(patch)
		# Superfície da água.
		var surface := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = patch.size
		surface.mesh = plane
		surface.material_override = _get_water_material()
		surface.position = Vector3(patch.get_center().x, -1.1, patch.get_center().y)
		add_child(surface)

	# Pontes nas vias que cruzam o rio.
	_build_bridges()


func _build_bridges() -> void:
	for bridge in _data.river.get("bridges", []):
		var z := float(bridge.get("z", 0.0))
		var width := float(bridge.get("width", 12.0))
		# Extensão da ponte: cobre o leito do rio nesta altura.
		var span := _river_span_at(z)
		if span.size.x <= 0.1:
			continue
		var patch := span.intersection(_rect)
		if patch.size.x <= 0.1:
			continue
		# Tabuleiro elevado sobre o rio.
		add_child(_box_mesh(patch, 0.0, 0.45, _kit.asphalt_light))
		# Guarda-corpo dos dois lados.
		var rail_n := Rect2(Vector2(patch.position.x, z - width * 0.5),
			Vector2(patch.size.x, 0.3))
		var rail_s := Rect2(Vector2(patch.position.x, z + width * 0.5 - 0.3),
			Vector2(patch.size.x, 0.3))
		add_child(_box_mesh(rail_n, 0.45, 0.9, _kit.metal))
		add_child(_box_mesh(rail_s, 0.45, 0.9, _kit.metal))


## Extensão em X ocupada pelo rio na altura z.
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


## Limite físico invisível no fim do mar.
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
	for road in _data.roads:
		if bool(road.get("elevated", false)):
			continue
		if bool(road.get("bridge", false)):
			continue  # o tabuleiro da ponte é gerado em _build_bridges
		var strip := _road_strip(road)
		var patch := strip.intersection(_rect)
		if patch.size.x <= 0.01 or patch.size.y <= 0.01:
			continue
		add_child(_box_mesh(patch, 0.02, 0.02, _kit.asphalt))


func _road_strip(road: Dictionary) -> Rect2:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var half_w := float(road["width"]) * 0.5
	if absf(b.x - a.x) < 0.01:
		return Rect2(Vector2(a.x - half_w, minf(a.y, b.y)),
			Vector2(half_w * 2.0, absf(b.y - a.y)))
	return Rect2(Vector2(minf(a.x, b.x), a.y - half_w),
		Vector2(absf(b.x - a.x), half_w * 2.0))


func _box_mesh(rect: Rect2, y: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, height, rect.size.y)
	box.material = mat
	mi.mesh = box
	mi.position = Vector3(rect.get_center().x, y + height * 0.5, rect.get_center().y)
	return mi


# --------------------------------------------------------- Calçadas ------

func _build_sidewalks() -> void:
	var sw := CityTypes.SIDEWALK_WIDTH
	var h := CityTypes.CURB_HEIGHT
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var half_w := float(road["width"]) * 0.5
		var vertical := absf(b.x - a.x) < 0.01
		var edges: Array[Rect2] = []
		if vertical:
			var y0 := minf(a.y, b.y)
			var y1 := maxf(a.y, b.y)
			edges.append(Rect2(Vector2(a.x - half_w - sw, y0), Vector2(sw, y1 - y0)))
			edges.append(Rect2(Vector2(a.x + half_w, y0), Vector2(sw, y1 - y0)))
		else:
			var x0 := minf(a.x, b.x)
			var x1 := maxf(a.x, b.x)
			edges.append(Rect2(Vector2(x0, a.y - half_w - sw), Vector2(x1 - x0, sw)))
			edges.append(Rect2(Vector2(x0, a.y + half_w), Vector2(x1 - x0, sw)))
		for edge in edges:
			var patch := edge.intersection(_rect)
			if patch.size.x <= 0.05 or patch.size.y <= 0.05:
				continue
			if _data.is_water(patch.get_center()):
				continue
			add_child(_box_mesh(patch, 0.0, h, _kit.sidewalk))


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
		mm.multimesh.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3(r.size.x, h, r.size.y)),
			Vector3(center.x, h * 0.5, center.y)))
		var color: Color = b["color"]
		mm.multimesh.set_instance_custom_data(i,
			Color(color.r, color.g, color.b, float(b["glass"])))
	add_child(mm)

	_build_roof_details(in_chunk)
	_build_style_details(in_chunk)



## Detalhes que distinguem os estilos: telhado inclinado nas casas, toldo nas
## lojas, torre nas igrejas, caixa d'água nos sobrados e chaminés no
## industrial. Tudo em MultiMesh, 1 draw call por tipo.
func _build_style_details(buildings: Array[Dictionary]) -> void:
	var pitched: Array[Transform3D] = []     # telhado de duas águas
	var awnings: Array[Transform3D] = []     # toldo de loja
	var spires: Array[Transform3D] = []      # torre de igreja
	var tanks: Array[Transform3D] = []       # caixa d'água
	var chimneys: Array[Transform3D] = []    # chaminé industrial

	for b in buildings:
		var r: Rect2 = b["rect"]
		var h := float(b["height"])
		var c := r.get_center()
		var style := String(b.get("style", "generic"))
		match style:
			"house", "terrace":
				# Telhado inclinado: caixa achatada girada 45° sobre a laje.
				var roof_h := minf(3.0, h * 0.35)
				pitched.append(Transform3D(
					Basis.from_scale(Vector3(r.size.x * 0.78, roof_h, r.size.y * 0.78)),
					Vector3(c.x, h + roof_h * 0.4, c.y)))
			"shopfront", "mixed":
				# Toldo sobre a fachada voltada para a rua.
				var front: Vector2 = b["front"]
				var off := front * (r.size.y * 0.5 - 0.6)
				awnings.append(Transform3D(
					Basis.from_scale(Vector3(r.size.x * 0.9, 0.22, 1.8)),
					Vector3(c.x + off.x, 3.2, c.y + off.y)))
			"apartment":
				# Caixa d'água no topo.
				tanks.append(Transform3D(
					Basis.from_scale(Vector3(1.6, 1.4, 1.6)),
					Vector3(c.x + r.size.x * 0.2, h + 0.7, c.y + r.size.y * 0.2)))
			"warehouse":
				# Chaminé alta.
				chimneys.append(Transform3D(
					Basis.from_scale(Vector3(1.1, 9.0, 1.1)),
					Vector3(c.x, h + 4.5, c.y)))
			"tower":
				# Coroamento de cobertura (ar-condicionado).
				tanks.append(Transform3D(
					Basis.from_scale(Vector3(r.size.x * 0.5, 0.9, r.size.y * 0.5)),
					Vector3(c.x, h + 0.45, c.y)))
			"church":
				# Torre sineira: corpo alto e esguio.
				spires.append(Transform3D(
					Basis.from_scale(Vector3(3.2, h * 1.5, 3.2)),
					Vector3(c.x, h * 0.75, c.y)))
	# Igrejas: uma a cada N quadras, em quadra com praça (marcador de bairro).
	if not _data.blocks.is_empty():
		pass

	_mm_opt(pitched, _kit.roof_tile, "PitchedRoofs")
	_mm_opt(awnings, _kit.awning, "Awnings")
	_mm_opt(spires, _kit.concrete, "Spires")
	_mm_opt(tanks, _kit.metal, "WaterTanks")
	_mm_opt(chimneys, _kit.concrete, "Chimneys")


func _mm_opt(transforms: Array[Transform3D], material: Material, node_name: String) -> void:
	if transforms.is_empty():
		return
	var mm := _kit.make_multimesh(_kit.unit_box(), material, transforms.size())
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
		mm.multimesh.set_instance_transform(idx, Transform3D(
			Basis.from_scale(Vector3(r.size.x + 0.5, 0.25, r.size.y + 0.5)),
			Vector3(r.get_center().x, h + 0.12, r.get_center().y)))
		idx += 1
	add_child(mm)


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
		if block.get("park", false):
			add_child(_box_mesh(patch, 0.0, 0.12, _kit.grass))
		elif block.get("parking", false):
			add_child(_box_mesh(patch, 0.0, 0.10, _kit.parking))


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
	var center: Vector2 = _data.roundabout_center
	if not _rect.grow(_data.roundabout_radius).has_point(center):
		return
	var island := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = _data.roundabout_radius * 0.55
	cyl.bottom_radius = _data.roundabout_radius * 0.55
	cyl.height = 0.35
	cyl.radial_segments = 20
	cyl.material = _kit.grass
	island.mesh = cyl
	island.position = Vector3(center.x, 0.17, center.y)
	add_child(island)


func _build_trevos() -> void:
	for t in _data.trevos:
		var center: Vector2 = t["center"]
		if not _rect.grow(120.0).has_point(center):
			continue
		var a: Vector2 = t["ramp_a"]
		var b: Vector2 = t["ramp_b"]
		var mid := (a + b) * 0.5
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(7.5, 0.05, a.distance_to(b))
		box.material = _kit.asphalt_light
		mi.mesh = box
		mi.position = Vector3(mid.x, 0.06, mid.y)
		mi.rotation.y = atan2(b.x - a.x, b.y - a.y)
		add_child(mi)


# ------------------------------------------------------- Sinalização -----

func _build_markings() -> void:
	var dashes: Array[Transform3D] = []
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if int(road["class"]) == CityTypes.RoadClass.ACCESS:
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var vertical := absf(b.x - a.x) < 0.01
		var start := minf(a.y, b.y) if vertical else minf(a.x, b.x)
		var end := maxf(a.y, b.y) if vertical else maxf(a.x, b.x)
		var p := start
		while p < end:
			var point := Vector2(a.x, p) if vertical else Vector2(p, a.y)
			if _rect.has_point(point):
				var size := Vector3(0.16, 0.02, 2.6) if vertical else Vector3(2.6, 0.02, 0.16)
				dashes.append(Transform3D(Basis.from_scale(size),
					Vector3(point.x, 0.05, point.y)))
			p += 8.0
	if not dashes.is_empty():
		var mm := _kit.make_multimesh(_kit.unit_box(), _kit.marking_white, dashes.size())
		mm.name = "Markings"
		for i in dashes.size():
			mm.multimesh.set_instance_transform(i, dashes[i])
		add_child(mm)

	var crossings: Array[Transform3D] = []
	for node in _data.intersections:
		var pos: Vector2 = node["pos"]
		if not _rect.has_point(pos):
			continue
		var base := Vector3(pos.x, 0.06, pos.y)
		for i in 5:
			var offset := (float(i) - 2.0) * 0.9
			crossings.append(Transform3D(Basis.from_scale(Vector3(0.5, 0.02, 3.0)),
				base + Vector3(offset, 0.0, 6.0)))
			crossings.append(Transform3D(Basis.from_scale(Vector3(0.5, 0.02, 3.0)),
				base + Vector3(offset, 0.0, -6.0)))
	if not crossings.is_empty():
		var cm := _kit.make_multimesh(_kit.unit_box(), _kit.crosswalk, crossings.size())
		cm.name = "Crosswalks"
		for i in crossings.size():
			cm.multimesh.set_instance_transform(i, crossings[i])
		add_child(cm)


# -------------------------------------------------- Mobiliário urbano ----

func _build_street_furniture() -> void:
	var poles: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	for road in _data.roads:
		if int(road["class"]) != CityTypes.RoadClass.AVENUE \
				and int(road["class"]) != CityTypes.RoadClass.COMMERCIAL:
			continue
		if bool(road.get("bridge", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var vertical := absf(b.x - a.x) < 0.01
		var half_w := float(road["width"]) * 0.5 + 1.2
		var start := minf(a.y, b.y) if vertical else minf(a.x, b.x)
		var end := maxf(a.y, b.y) if vertical else maxf(a.x, b.x)
		var p := start
		while p < end:
			var point := Vector2(a.x + half_w, p) if vertical else Vector2(p, a.y + half_w)
			if _rect.has_point(point) and not _data.is_water(point):
				poles.append(Transform3D(Basis.from_scale(Vector3(0.16, 7.0, 0.16)),
					Vector3(point.x, 3.5, point.y)))
				lamps.append(Transform3D(Basis.from_scale(Vector3(0.55, 0.22, 0.55)),
					Vector3(point.x, 7.05, point.y)))
			p += 34.0
	if not poles.is_empty():
		var pm := _kit.make_multimesh(_kit.unit_box(), _kit.metal_dark, poles.size())
		pm.name = "LampPoles"
		for i in poles.size():
			pm.multimesh.set_instance_transform(i, poles[i])
		add_child(pm)
		var lm := _kit.make_multimesh(_kit.unit_box(), _kit.poi_glow, lamps.size())
		lm.name = "LampHeads"
		for i in lamps.size():
			lm.multimesh.set_instance_transform(i, lamps[i])
		add_child(lm)
	_build_trees()


func _build_trees() -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for idx in _data.blocks_in_chunk(chunk_index):
		var block: Dictionary = _data.blocks[int(idx)]
		var r: Rect2 = block["rect"]
		if not block.get("park", false) or not _rect.intersects(r):
			continue
		var step := 11.0
		var x := r.position.x + 4.0
		while x < r.end.x - 4.0:
			var z := r.position.y + 4.0
			while z < r.end.y - 4.0:
				if _rect.has_point(Vector2(x, z)):
					var jitter := Vector2(sin(x * 1.7 + z) * 1.5, cos(z * 1.3 + x) * 1.5)
					var base := Vector3(x + jitter.x, 0.0, z + jitter.y)
					trunks.append(Transform3D(Basis.from_scale(Vector3(0.28, 2.4, 0.28)),
						base + Vector3(0, 1.2, 0)))
					crowns.append(Transform3D(Basis.from_scale(Vector3(3.0, 3.4, 3.0)),
						base + Vector3(0, 3.6, 0)))
				z += step
			x += step
	if trunks.is_empty():
		return
	var tm := _kit.make_multimesh(_kit.unit_box(), _kit.trunk, trunks.size())
	tm.name = "Trunks"
	for i in trunks.size():
		tm.multimesh.set_instance_transform(i, trunks[i])
	add_child(tm)
	var cm := _kit.make_multimesh(_kit.unit_box(), _kit.foliage, crowns.size())
	cm.name = "Crowns"
	for i in crowns.size():
		cm.multimesh.set_instance_transform(i, crowns[i])
	add_child(cm)


# ----------------------------------------------------------- POIs --------

func _build_poi_markers() -> void:
	var markers: Array[Transform3D] = []
	for poi in _data.pois_near(Vector3(_rect.get_center().x, 0.0, _rect.get_center().y),
			_rect.size.x, ""):
		var pos: Vector3 = poi["pos"]
		if not _rect.has_point(Vector2(pos.x, pos.z)):
			continue
		markers.append(Transform3D(Basis.from_scale(Vector3(0.9, 0.35, 0.12)),
			Vector3(pos.x, 4.0, pos.z)))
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
		_add_collision_box(Vector3(center.x, h * 0.5, center.y),
			Vector3(r.size.x, h, r.size.y))

	var sw := CityTypes.SIDEWALK_WIDTH
	for road in _data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var half_w := float(road["width"]) * 0.5
		var vertical := absf(b.x - a.x) < 0.01
		var edges: Array[Rect2] = []
		if vertical:
			var y0 := minf(a.y, b.y)
			var y1 := maxf(a.y, b.y)
			edges.append(Rect2(Vector2(a.x - half_w - sw, y0), Vector2(sw, y1 - y0)))
			edges.append(Rect2(Vector2(a.x + half_w, y0), Vector2(sw, y1 - y0)))
		else:
			var x0 := minf(a.x, b.x)
			var x1 := maxf(a.x, b.x)
			edges.append(Rect2(Vector2(x0, a.y - half_w - sw), Vector2(x1 - x0, sw)))
			edges.append(Rect2(Vector2(x0, a.y + half_w), Vector2(x1 - x0, sw)))
		for edge in edges:
			var patch := edge.intersection(_rect)
			if patch.size.x <= 0.05 or patch.size.y <= 0.05:
				continue
			if _data.is_water(patch.get_center()):
				continue
			_add_collision_box(
				Vector3(patch.get_center().x, CityTypes.CURB_HEIGHT * 0.5, patch.get_center().y),
				Vector3(patch.size.x, CityTypes.CURB_HEIGHT, patch.size.y))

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

	# Leitos de água: colisão rasa. O jogador entra na água (afunda até o
	# leito) e consegue sair caminhando, sem cair no vazio. Natação real fica
	# para um módulo futuro; por ora a água é rasa e transitável.
	for rect in _seabed_rects:
		_add_collision_box(
			Vector3(rect.get_center().x, WATER_BED_DEPTH - 0.2, rect.get_center().y),
			Vector3(rect.size.x, 0.4, rect.size.y))
	for rect in _riverbed_rects:
		_add_collision_box(
			Vector3(rect.get_center().x, -RIVER_BED_DEPTH - 0.2, rect.get_center().y),
			Vector3(rect.size.x, 0.4, rect.size.y))
	# Fundo do mar profundo (rede de segurança contra queda infinita).
	# Caixa ESPESSA (4 m): uma caixa fina é atravessada por tunneling quando o
	# jogador cai rápido (teleporte para o mar). O topo fica em y = -3,3.
	for rect in _deep_sea_rects:
		_add_collision_box(
			Vector3(rect.get_center().x, -5.3, rect.get_center().y),
			Vector3(rect.size.x, 4.0, rect.size.y))
	# Barreira no limite da faixa rasa do mar (evita atravessar o oceano a pé).
	for rect in _sea_barriers:
		_add_collision_box(
			Vector3(rect.get_center().x, WADE_BARRIER_HEIGHT * 0.5, rect.get_center().y),
			Vector3(maxf(rect.size.x, 0.6), WADE_BARRIER_HEIGHT, maxf(rect.size.y, 0.6)))

	# Pontes: tabuleiro caminhável sobre o rio.
	for bridge in _data.river.get("bridges", []):
		var z := float(bridge.get("z", 0.0))
		var span := _river_span_at(z)
		var patch := span.intersection(_rect)
		if patch.size.x <= 0.1:
			continue
		_add_collision_box(Vector3(patch.get_center().x, 0.22, z),
			Vector3(patch.size.x, 0.45, float(bridge.get("width", 12.0))))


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