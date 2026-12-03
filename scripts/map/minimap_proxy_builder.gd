extends RefCounted
class_name MinimapProxyBuilder
## Constrói a "maquete" 3D usada pelo minimapa e pelo mapa completo.
##
## O minimapa é um SubViewport com `own_world_3d = true`: ele tem o próprio
## mundo, com apenas as peças simplificadas que importam para leitura do mapa
## (lajes de asfalto, quarteirões, água, parques). Assim o minimapa não paga
## sombra, névoa nem iluminação do mundo real — custo baixíssimo em PC básico.
##
## Em 25 km² há milhares de vias e quadras: usar um MeshInstance3D por peça
## geraria milhares de draw calls. Por isso cada camada vira UM MultiMesh
## (1 draw call por camada) com instâncias unitárias escaladas.

const MINIMAP_MATERIALS := {
	"asphalt": Color(0.42, 0.43, 0.45),
	"block": Color(0.72, 0.71, 0.68),
	"water": Color(0.42, 0.60, 0.72),
	"sand": Color(0.86, 0.80, 0.62),
	"park": Color(0.46, 0.62, 0.40),
	"highway": Color(0.55, 0.56, 0.58),
	"river": Color(0.40, 0.58, 0.70),
}


## Cria a raiz do mundo do minimapa dentro de um SubViewport.
static func build(data: CityMapData, viewport: SubViewport) -> Node3D:
	var root := Node3D.new()
	root.name = "MinimapWorld"
	viewport.add_child(root)

	var mats := {}
	for key in MINIMAP_MATERIALS:
		var m := StandardMaterial3D.new()
		m.albedo_color = MINIMAP_MATERIALS[key]
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_receive_shadows = true
		mats[key] = m

	# Fundo cinza-claro (terra) — requisito visual do minimapa.
	var bg := MeshInstance3D.new()
	var bg_plane := PlaneMesh.new()
	var b := data.bounds()
	bg_plane.size = b.size
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.78, 0.78, 0.76)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_plane.material = bg_mat
	bg.mesh = bg_plane
	bg.position = Vector3(b.get_center().x, -0.30, b.get_center().y)
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bg)

	_build_water(data, root, mats)
	_build_island_land(data, root, mats)
	_build_roads(data, root, mats)
	_build_blocks(data, root, mats)
	_build_sea_wall(data, root)
	return root


static func _build_water(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
	if not data.island.is_empty():
		# Cidade insular: TODO o mapa é mar; a terra é a laje irregular abaixo.
		# A praia (areia) fica só na faixa leste, dentro da ilha.
		var b := data.bounds()
		_mm_rects(root, [b], -0.40, mats["water"], "Sea")
		if not data.coast.is_empty():
			var beach: Rect2 = data.coast.get("beach_rect", Rect2())
			_mm_rects(root, [beach], -0.13, mats["sand"], "Beach")
		if not data.river.is_empty() and bool(data.river.get("enabled", false)):
			_mm_rects(root, data.river.get("water_rects", []), -0.11, mats["river"], "River")
		return
	# Legado retangular (sem ilha).
	if not data.coast.is_empty():
		var sea: Rect2 = data.coast.get("sea_rect", Rect2())
		var beach: Rect2 = data.coast.get("beach_rect", Rect2())
		_mm_rects(root, [sea], -0.10, mats["water"], "Sea")
		_mm_rects(root, [beach], -0.12, mats["sand"], "Beach")
	if not data.river.is_empty() and bool(data.river.get("enabled", false)):
		_mm_rects(root, data.river.get("water_rects", []), -0.08, mats["river"], "River")


## Corpo da ilha no minimapa: preenche a terra a partir da grade da ilha,
## fundindo células em faixas horizontais (mesmo caminho MultiMesh das
## quadras, que comprovadamente renderiza). Cada faixa vira uma instância.
static func _build_island_land(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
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
	_mm_rects(root, runs, -0.09, mats["block"], "IslandLand")


static func _build_roads(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
	var asphalt: Array[Rect2] = []
	var highway: Array[Rect2] = []
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var half := float(road["width"]) * 0.5
		var rect: Rect2
		if absf(b.x - a.x) < 0.01:
			rect = Rect2(Vector2(a.x - half, minf(a.y, b.y)),
				Vector2(half * 2.0, absf(b.y - a.y)))
		else:
			rect = Rect2(Vector2(minf(a.x, b.x), a.y - half),
				Vector2(absf(b.x - a.x), half * 2.0))
		if int(road["class"]) == CityTypes.RoadClass.HIGHWAY:
			highway.append(rect)
		else:
			asphalt.append(rect)
	_mm_rects(root, asphalt, -0.06, mats["asphalt"], "Roads")
	_mm_rects(root, highway, -0.055, mats["highway"], "Highways")


static func _build_blocks(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
	var blocks: Array[Rect2] = []
	var parks: Array[Rect2] = []
	for block in data.blocks:
		var r: Rect2 = block["rect"]
		if block.get("park", false):
			parks.append(r)
		else:
			blocks.append(r)
	_mm_rects(root, blocks, -0.04, mats["block"], "Blocks")
	_mm_rects(root, parks, -0.038, mats["park"], "Parks")


static func _build_sea_wall(data: CityMapData, root: Node3D) -> void:
	if data.coast.is_empty():
		return
	var wall: Rect2 = data.coast.get("wall_rect", Rect2())
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.28, 0.30, 0.32)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mm_rects(root, [wall], -0.02, m, "SeaWall")


## Um único MultiMesh de planos unitários (1 draw call) escalados por instância.
static func _mm_rects(root: Node3D, rects: Array, y: float, mat: Material,
		node_name: String) -> void:
	var valid: Array[Rect2] = []
	for r in rects:
		var rect: Rect2 = r
		if rect.size.x > 0.01 and rect.size.y > 0.01:
			valid.append(rect)
	if valid.is_empty():
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = valid.size()
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in valid.size():
		var rect: Rect2 = valid[i]
		mm.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3(rect.size.x, 1.0, rect.size.y)),
			Vector3(rect.get_center().x, y, rect.get_center().y)))
	root.add_child(node)
