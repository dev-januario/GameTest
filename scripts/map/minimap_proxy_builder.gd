extends RefCounted
class_name MinimapProxyBuilder
## Constrói a "maquete" 3D simplificada usada pelo minimapa.
##
## O minimapa é um SubViewport com `own_world_3d = true`: ele tem o próprio
## mundo, só com as peças que importam para se localizar (terra, quadras,
## praças, água, vias com os traços de faixa, pegadas PLANAS dos prédios).
## Nada de calçada, faixa de pedestre, árvore, poste ou prédio em volume, e
## nada de luz, sombra ou névoa — custo baixíssimo em PC básico.
##
## Estilo: cartografia escura do MapStyle (a mesma do mapa completo). As vias
## são faixas grafite com borda mais clara: cada via entra duas vezes, numa
## camada de contorno (mais larga) e numa de preenchimento por cima. Como TODOS
## os contornos ficam abaixo de TODOS os preenchimentos, os cruzamentos saem
## limpos, sem linhas cortando a pista.
##
## A ordem das camadas vem do `render_priority` (shader sem teste de
## profundidade): é um mapa em camadas, não geometria 3D.
##
## Em cidades grandes há milhares de vias e quadras: cada camada vira UM
## MultiMesh (1 draw call por camada), então o número de nós é fixo.

const GROUND_SHADER := preload("res://shaders/map_ground.gdshader")

## Ordem de desenho (maior = por cima). A rota e o halo ficam acima das vias.
const PRIORITY := {
	"Sea": -100,
	"Beach": -95,
	"River": -90,
	"IslandLand": -85,
	"Blocks": -70,
	"Parks": -65,
	"BuildingEdge": -63,
	"Buildings": -62,
	"SeaWall": -60,
	"Railways": -50,
	"RoadOutline": -40,
	"RoadFill": -30,
	"MedianOutline": -25,
	"MedianFill": -24,
	"LaneDash": -5,
	"LaneCentre": -4,
	"RouteGlow": 5,
	"RouteOutline": 10,
	"RouteFill": 20,
	"Halo": 30,
}

## Cores por camada (todas do MapStyle).
const LAYER_COLOR := {
	"Sea": MapStyle.WATER,
	"Beach": MapStyle.SAND,
	"River": MapStyle.WATER,
	"IslandLand": MapStyle.LAND,
	"Blocks": MapStyle.BLOCK,
	"Parks": MapStyle.PARK,
	"BuildingEdge": MapStyle.BUILDING_EDGE,
	"Buildings": MapStyle.BUILDING,
	"SeaWall": MapStyle.COAST_LINE,
	"Railways": MapStyle.RAILWAY,
	"RoadOutline": MapStyle.ROAD_OUTLINE,
	"RoadFill": MapStyle.ROAD_FILL,
	"MedianOutline": MapStyle.ROAD_OUTLINE,
	"MedianFill": MapStyle.MEDIAN_FILL,
	"LaneDash": MapStyle.LANE_DASH_OPAQUE,
	"LaneCentre": MapStyle.LANE_CENTRE_OPAQUE,
	"RouteGlow": MapStyle.ROUTE_GLOW_OPAQUE,
	"RouteOutline": MapStyle.ROUTE_OUTLINE,
	"RouteFill": MapStyle.ROUTE,
	"Halo": MapStyle.HALO,
}

## Meta da raiz com a lista de materiais (para o minimapa ajustar o
## esmaecimento conforme o zoom).
const META_MATERIALS := "map_materials"
## Largura dos traços de faixa no minimapa (m): mais largos que a pintura real
## para não sumirem na distância da câmera.
const LANE_MARK_W := 0.35
## Borda sutil das pegadas dos prédios (m, de cada lado).
const BUILDING_EDGE_M := 0.6


## Material de uma camada do mapa (sem luz, sem profundidade, com esmaecimento).
static func make_material(layer: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	m.set_shader_parameter("albedo", LAYER_COLOR.get(layer, MapStyle.LAND))
	m.set_shader_parameter("fade_color", MapStyle.LAND)
	m.set_shader_parameter("fade_start", 100000.0)
	m.set_shader_parameter("fade_end", 200000.0)
	m.render_priority = int(PRIORITY.get(layer, 0))
	return m


## Cria a raiz do mundo do minimapa dentro de um SubViewport.
static func build(data: CityMapData, viewport: SubViewport) -> Node3D:
	var root := Node3D.new()
	root.name = "MinimapWorld"
	viewport.add_child(root)
	var mats: Array[ShaderMaterial] = []
	root.set_meta(META_MATERIALS, mats)

	_build_water(data, root, mats)
	_build_island_land(data, root, mats)
	_build_blocks(data, root, mats)
	var marks := MapMarkings.new()
	marks.setup(data)
	_build_buildings(marks, root, mats)
	_build_sea_wall(data, root, mats)
	_build_railways(data, root, mats)
	_build_roads(data, root, mats)
	if MapStyle.LANE_MARKS_ON:
		_build_lane_marks(marks, root, mats)
	return root


## Pegadas planas dos prédios: borda (retângulo cheio) e preenchimento um pouco
## menor por cima — 2 MultiMeshes no total.
static func _build_buildings(marks: MapMarkings, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	if marks.buildings.is_empty():
		return
	var fills: Array[Rect2] = []
	for r in marks.buildings:
		fills.append(r.grow(-minf(BUILDING_EDGE_M, minf(r.size.x, r.size.y) * 0.2)))
	_mm_rects(root, marks.buildings, -0.036, "BuildingEdge", mats)
	_mm_rects(root, fills, -0.035, "Buildings", mats)


## Traços de faixa e linhas centrais (MapMarkings): 2 MultiMeshes.
static func _build_lane_marks(marks: MapMarkings, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	var dash_quads: Array[PackedVector2Array] = []
	for seg in marks.dashes:
		dash_quads.append(segment_quad(seg[0], seg[1], LANE_MARK_W, 0.0))
	var centre_quads: Array[PackedVector2Array] = []
	for seg in marks.centre_lines:
		centre_quads.append(segment_quad(seg[0], seg[1], LANE_MARK_W, 0.0))
	_mm_quads(root, dash_quads, -0.004, "LaneDash", mats)
	_mm_quads(root, centre_quads, -0.003, "LaneCentre", mats)


static func _build_water(data: CityMapData, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	if not data.island.is_empty():
		# Cidade insular: todo o mapa é mar; a terra é a laje irregular acima.
		_mm_rects(root, [data.bounds().grow(2000.0)], -0.40, "Sea", mats)
		if not data.coast.is_empty():
			_mm_rects(root, [data.coast.get("beach_rect", Rect2())], -0.13, "Beach", mats)
		if not data.river.is_empty() and bool(data.river.get("enabled", false)):
			_mm_rects(root, data.river.get("water_rects", []), -0.11, "River", mats)
		return
	if not data.coast.is_empty():
		_mm_rects(root, [data.coast.get("sea_rect", Rect2())], -0.10, "Sea", mats)
		_mm_rects(root, [data.coast.get("beach_rect", Rect2())], -0.12, "Beach", mats)
	if not data.river.is_empty() and bool(data.river.get("enabled", false)):
		_mm_rects(root, data.river.get("water_rects", []), -0.08, "River", mats)


## Corpo da ilha: preenche a terra a partir da grade da ilha, fundindo células
## em faixas horizontais (cada faixa vira uma instância do MultiMesh).
static func _build_island_land(data: CityMapData, root: Node3D,
		mats: Array[ShaderMaterial]) -> void:
	if data.island.is_empty():
		return
	var origin: Vector2 = data.island.get("grid_origin", Vector2.ZERO)
	var cell: float = float(data.island.get("grid_cell", 12.5))
	var gw: int = int(data.island.get("grid_w", 0))
	var gh: int = int(data.island.get("grid_h", 0))
	if gw <= 0 or gh <= 0:
		return
	var grid: PackedByteArray = data.island["grid"]
	var runs: Array[Rect2] = []
	for cz in gh:
		var base := cz * gw
		var cx := 0
		while cx < gw:
			if grid[base + cx] == 0:
				cx += 1
				continue
			var start := cx
			while cx < gw and grid[base + cx] == 1:
				cx += 1
			var x0 := origin.x + start * cell
			var x1 := origin.x + cx * cell
			var z0 := origin.y + cz * cell
			runs.append(Rect2(Vector2(x0, z0), Vector2(x1 - x0, cell)))
	_mm_rects(root, runs, -0.09, "IslandLand", mats)


static func _build_blocks(data: CityMapData, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	var blocks: Array[Rect2] = []
	var parks: Array[Rect2] = []
	for block in data.blocks:
		var r: Rect2 = block["rect"]
		if block.get("park", false):
			parks.append(r)
		else:
			blocks.append(r)
	_mm_rects(root, blocks, -0.04, "Blocks", mats)
	_mm_rects(root, parks, -0.038, "Parks", mats)


static func _build_sea_wall(data: CityMapData, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	if data.coast.is_empty():
		return
	_mm_rects(root, [data.coast.get("wall_rect", Rect2())], -0.02, "SeaWall", mats)


## Ferrovia: linha fina cinza ao longo dos trilhos.
static func _build_railways(data: CityMapData, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	if data.railways.is_empty():
		return
	var quads: Array[PackedVector2Array] = []
	for railway in data.railways:
		var pts: PackedVector2Array = railway["points"]
		for k in range(1, pts.size()):
			quads.append(segment_quad(pts[k - 1], pts[k], 2.0, 0.0))
	_mm_quads(root, quads, -0.03, "Railways", mats)


## Vias: contorno (mais largo, por baixo) e preenchimento.
static func _build_roads(data: CityMapData, root: Node3D, mats: Array[ShaderMaterial]) -> void:
	var quads := road_quads(data)
	_mm_quads(root, quads["outline"], -0.02, "RoadOutline", mats)
	_mm_quads(root, quads["fill"], -0.01, "RoadFill", mats)
	var med := median_quads(data)
	_mm_quads(root, med["outline"], -0.008, "MedianOutline", mats)
	_mm_quads(root, med["fill"], -0.006, "MedianFill", mats)


## Trechos do canteiro central (vias com "median" > 0): faixas no eixo da via,
## interrompidas onde outra via cruza (meia largura de desenho da que cruza,
## que é onde a guia da rua corta o canteiro). [{"a", "b", "width"}]
static func median_segments(data: CityMapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for road in data.roads:
		var mw := float(road.get("median", 0.0))
		if mw <= 0.0:
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var d := (b - a) / length
		var cuts: Array[Vector2] = []
		for other in data.roads:
			if other == road:
				continue
			var oa: Vector2 = other["a"]
			var ob: Vector2 = other["b"]
			var hit = Geometry2D.segment_intersects_segment(a, b, oa, ob)
			if hit == null:
				continue
			var od := (ob - oa).normalized()
			var sin_a := maxf(0.2, absf(d.cross(od)))
			var gap := MapStyle.map_road_width(other) * 0.5 / sin_a
			var t := ((hit as Vector2) - a).dot(d)
			cuts.append(Vector2(t - gap, t + gap))
		cuts.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
		var cursor := 0.0
		for c in cuts:
			if c.x > cursor + 0.5:
				out.append({"a": a + d * cursor, "b": a + d * minf(c.x, length), "width": mw})
			cursor = maxf(cursor, c.y)
		if cursor < length - 0.5:
			out.append({"a": a + d * cursor, "b": b, "width": mw})
	return out


## Quadriláteros do canteiro: contorno (largura total) e miolo verde.
static func median_quads(data: CityMapData) -> Dictionary:
	var outline: Array[PackedVector2Array] = []
	var fill: Array[PackedVector2Array] = []
	for seg in median_segments(data):
		var w := float(seg["width"])
		outline.append(segment_quad(seg["a"], seg["b"], w, 0.0))
		var inner := maxf(0.2, w - MapStyle.MEDIAN_OUTLINE_M * 2.0)
		fill.append(segment_quad(seg["a"], seg["b"], inner, -MapStyle.MEDIAN_OUTLINE_M))
	return {"outline": outline, "fill": fill}


## Quadriláteros das vias com a largura de desenho do MapStyle (real, com o
## mínimo da classe e, opcionalmente, um mínimo `min_width` em metros):
## {"outline": [...], "fill": [...]} (mesma ordem de `data.roads`).
## Uma ponta só se estende (meia largura, para encher o cruzamento) quando
## encontra outra via; em ponta sem saída a via termina onde termina de fato.
static func road_quads(data: CityMapData, min_width: float = 0.0) -> Dictionary:
	var outline: Array[PackedVector2Array] = []
	var fill: Array[PackedVector2Array] = []
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var w := maxf(MapStyle.map_road_width(road), min_width)
		var o := MapStyle.road_outline(w)
		var ja := _meets_other_road(data, road, a)
		var jb := _meets_other_road(data, road, b)
		var ea := w * 0.5 if ja else 0.0
		var eb := w * 0.5 if jb else 0.0
		outline.append(segment_quad(a, b, w + o * 2.0, ea + (o if ja else 0.0),
			eb + (o if jb else 0.0)))
		fill.append(segment_quad(a, b, w, ea, eb))
	return {"outline": outline, "fill": fill}


## A ponta `p` da via encosta em outra via (dentro da largura dela)?
static func _meets_other_road(data: CityMapData, road: Dictionary, p: Vector2) -> bool:
	for other in data.roads:
		if other == road:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, other["a"], other["b"])
		if q.distance_to(p) <= MapStyle.map_road_width(other) * 0.5 + 0.5:
			return true
	return false


## Quadrilátero XZ de um segmento com largura `width`, estendido `extend` na
## ponta `a` e `extend_b` na ponta `b` (igual a `extend` se omitido).
## Convenção: q0→q1 = comprimento, q0→q3 = largura.
static func segment_quad(a: Vector2, b: Vector2, width: float, extend: float,
		extend_b: float = NAN) -> PackedVector2Array:
	var d := b - a
	if d.length() < 0.001:
		d = Vector2.RIGHT
	d = d.normalized()
	var n := Vector2(-d.y, d.x) * (width * 0.5)
	var ea := d * extend
	var eb := d * (extend if is_nan(extend_b) else extend_b)
	return PackedVector2Array([a - n - ea, b - n + eb, b + n + eb, a + n - ea])


static func _register(node: GeometryInstance3D, layer: String,
		mats: Array[ShaderMaterial]) -> void:
	var mat := make_material(layer)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mats.append(mat)


## Um único MultiMesh de planos unitários (1 draw call) escalados por instância.
static func _mm_rects(root: Node3D, rects: Array, y: float, layer: String,
		mats: Array[ShaderMaterial]) -> void:
	var valid: Array[Rect2] = []
	for r in rects:
		var rect: Rect2 = r
		if rect.size.x > 0.01 and rect.size.y > 0.01:
			valid.append(rect)
	if valid.is_empty():
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = valid.size()
	var node := MultiMeshInstance3D.new()
	node.name = layer
	node.multimesh = mm
	for i in valid.size():
		var rect: Rect2 = valid[i]
		mm.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3(rect.size.x, 1.0, rect.size.y)),
			Vector3(rect.get_center().x, y, rect.get_center().y)))
	_register(node, layer, mats)
	root.add_child(node)


## Um MultiMesh de planos unitários ORIENTADOS (diagonais e curvas). Cada
## quadrilátero XZ vira centro + ângulo + comprimento × largura.
static func _mm_quads(root: Node3D, quads: Array, y: float, layer: String,
		mats: Array[ShaderMaterial]) -> void:
	if quads.is_empty():
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = quads.size()
	var node := MultiMeshInstance3D.new()
	node.name = layer
	node.multimesh = mm
	for i in quads.size():
		var q: PackedVector2Array = quads[i]
		if q.size() < 4:
			continue
		var axis := q[1] - q[0]
		var width_vec := q[3] - q[0]
		var length := axis.length()
		var width := width_vec.length()
		if length < 0.01 or width < 0.01:
			continue
		var center := (q[0] + q[1] + q[2] + q[3]) * 0.25
		var angle := atan2(axis.y, axis.x)
		var basis := Basis(Vector3.UP, -angle) * Basis.from_scale(
			Vector3(length, 1.0, width))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(center.x, y, center.y)))
	_register(node, layer, mats)
	root.add_child(node)
