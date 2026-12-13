extends RefCounted
class_name MinimapProxyBuilder
## Constrói a "maquete" 3D simplificada usada pelo minimapa.
##
## O minimapa é um SubViewport com `own_world_3d = true`: ele tem o próprio
## mundo, só com as peças que importam para se localizar (terra, quadras,
## praças, água, vias). Nada de calçada, faixa, árvore, poste ou prédio, e
## nada de luz, sombra ou névoa — custo baixíssimo em PC básico.
##
## Estilo: paleta clara do MapStyle (a mesma do mapa completo). As vias são
## faixas brancas com contorno cinza-azulado: cada via entra duas vezes, numa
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
	"SeaWall": -60,
	"Railways": -50,
	"RoadOutline": -40,
	"RoadFill": -30,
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
	"SeaWall": MapStyle.COAST_LINE,
	"Railways": MapStyle.RAILWAY,
	"RoadOutline": MapStyle.ROAD_OUTLINE,
	"RoadFill": MapStyle.ROAD_FILL,
	"RouteOutline": MapStyle.ROUTE_OUTLINE,
	"RouteFill": MapStyle.ROUTE,
	"Halo": MapStyle.HALO,
}

## Meta da raiz com a lista de materiais (para o minimapa ajustar o
## esmaecimento conforme o zoom).
const META_MATERIALS := "map_materials"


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
	_build_sea_wall(data, root, mats)
	_build_railways(data, root, mats)
	_build_roads(data, root, mats)
	return root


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


## Quadriláteros das vias com a largura de desenho do MapStyle (real, com o
## mínimo da classe):
## {"outline": [...], "fill": [...]} (mesma ordem de `data.roads`). As pontas
## se estendem meia largura para os cruzamentos ficarem cheios.
static func road_quads(data: CityMapData) -> Dictionary:
	var outline: Array[PackedVector2Array] = []
	var fill: Array[PackedVector2Array] = []
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var w := MapStyle.map_road_width(road)
		var o := MapStyle.road_outline(w)
		outline.append(segment_quad(a, b, w + o * 2.0, w * 0.5 + o))
		fill.append(segment_quad(a, b, w, w * 0.5))
	return {"outline": outline, "fill": fill}


## Quadrilátero XZ de um segmento com largura `width`, estendido `extend` nas
## duas pontas. Convenção: q0→q1 = comprimento, q0→q3 = largura.
static func segment_quad(a: Vector2, b: Vector2, width: float, extend: float) -> PackedVector2Array:
	var d := b - a
	if d.length() < 0.001:
		d = Vector2.RIGHT
	d = d.normalized()
	var n := Vector2(-d.y, d.x) * (width * 0.5)
	var e := d * extend
	return PackedVector2Array([a - n - e, b - n + e, b + n + e, a + n - e])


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
