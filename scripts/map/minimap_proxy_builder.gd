extends RefCounted
class_name MinimapProxyBuilder
## Constrói a "maquete" 3D usada pelo minimapa.
##
## O minimapa é um SubViewport com `own_world_3d = true`: ele tem o próprio
## mundo, com apenas as peças simplificadas que importam para leitura do mapa
## (lajes de asfalto, quarteirões, água, parques). Assim o minimapa não paga
## sombra, névoa nem iluminação do mundo real — custo baixíssimo em PC básico.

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
	root.add_child(bg)

	_build_water(data, root, mats)
	_build_roads(data, root, mats)
	_build_blocks(data, root, mats)
	_build_sea_wall(data, root)
	return root


static func _build_water(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
	if not data.coast.is_empty():
		var sea: Rect2 = data.coast.get("sea_rect", Rect2())
		var beach: Rect2 = data.coast.get("beach_rect", Rect2())
		_rect_mesh(root, sea, -0.10, mats["water"])
		_rect_mesh(root, beach, -0.12, mats["sand"])
	if not data.river.is_empty() and bool(data.river.get("enabled", false)):
		for water in data.river.get("water_rects", []):
			_rect_mesh(root, water, -0.08, mats["river"])


static func _build_roads(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var half := float(road["width"]) * 0.5
		var mat: Material = mats["highway"] \
			if int(road["class"]) == CityTypes.RoadClass.HIGHWAY else mats["asphalt"]
		var rect: Rect2
		if absf(b.x - a.x) < 0.01:
			rect = Rect2(Vector2(a.x - half, minf(a.y, b.y)),
				Vector2(half * 2.0, absf(b.y - a.y)))
		else:
			rect = Rect2(Vector2(minf(a.x, b.x), a.y - half),
				Vector2(absf(b.x - a.x), half * 2.0))
		_rect_mesh(root, rect, -0.06, mat)


static func _build_blocks(data: CityMapData, root: Node3D, mats: Dictionary) -> void:
	for block in data.blocks:
		var r: Rect2 = block["rect"]
		var mat: Material = mats["park"] if block.get("park", false) else mats["block"]
		_rect_mesh(root, r, -0.04, mat)


static func _build_sea_wall(data: CityMapData, root: Node3D) -> void:
	if data.coast.is_empty():
		return
	var wall: Rect2 = data.coast.get("wall_rect", Rect2())
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.28, 0.30, 0.32)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rect_mesh(root, wall, -0.02, m)


static func _rect_mesh(root: Node3D, rect: Rect2, y: float, mat: Material) -> void:
	if rect.size.x <= 0.01 or rect.size.y <= 0.01:
		return
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = rect.size
	plane.material = mat
	mi.mesh = plane
	mi.position = Vector3(rect.get_center().x, y, rect.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)