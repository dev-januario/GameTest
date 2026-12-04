extends Node3D
class_name TerrainFeatures
## Relevo e vegetação: morros, florestas e praças arborizadas.
##
## Os morros são gerados nas bordas da cidade (fora do tecido urbano) para
## dar silhueta e horizonte. As florestas ocupam as quadras marcadas como
## parque e as áreas de expansão. Tudo em MultiMesh — custo baixo.
##
## Importante: os morros NÃO recebem colisão de parede. São relevo suave,
## caminhável; a colisão vem de um HeightMap aproximado por caixas baixas.

const TREE_PER_PARK: int = 14
const FOREST_TREE_COUNT: int = 160

var data: CityMapData
var kit: CityKit

var _rng := RandomNumberGenerator.new()
var _hill_count: int = 0
var _tree_count: int = 0


func setup(city_data: CityMapData, city_kit: CityKit) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_rng.seed = data.city_seed + 5150
	# O relevo agora é real (TerrainHeightfield): as antigas esferas de "morros"
	# foram removidas para não duplicar a elevação. Só a vegetação permanece.
	_build_forests()


## Árvores de um chunk (vegetação densa só onde o jogador está).
func build_for_rect(city_data: CityMapData, city_kit: CityKit, rect: Rect2) -> void:
	data = city_data
	kit = city_kit
	kit.ensure_built()
	_rng.seed = data.city_seed + 5150 + int(rect.position.x) * 31 + int(rect.position.y)
	_build_trees_in(rect)


# ------------------------------------------------------------- Morros -----

## Morros: elevações suaves colocadas onde NÃO há tecido urbano.
##
## Com a grade de 120 m, nenhum morro grande caberia dentro da malha. Então
## eles vão para as franjas: nas quadras de expansão, nos parques grandes e
## numa faixa além do anel viário. Ficam como horizonte visível da cidade.
func _build_hills() -> void:
	var b := data.bounds()
	var hill_mesh := SphereMesh.new()
	hill_mesh.radius = 1.0
	hill_mesh.height = 2.0
	hill_mesh.radial_segments = 16
	hill_mesh.rings = 8
	var hill_mat := StandardMaterial3D.new()
	hill_mat.albedo_color = Color(0.26, 0.33, 0.23)
	hill_mat.roughness = 0.98

	var hills: Array[Transform3D] = []
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []

	# 1) Quadras de expansão/subúrbio (pouco ocupadas) recebem morros.
	for block in data.blocks:
		var kind := int(block.get("district", 0))
		var is_outskirt: bool = kind == CityTypes.DistrictKind.EXPANSION or kind == CityTypes.DistrictKind.SUBURBAN
		if not is_outskirt or not bool(block.get("park", false)):
			continue
		if _rng.randf() > 0.30:
			continue
		var rect: Rect2 = block["rect"]
		var c := rect.get_center()
		var radius := minf(rect.size.x, rect.size.y) * 0.45
		if radius < 8.0:
			continue
		var height := _rng.randf_range(3.0, 9.0)
		hills.append(Transform3D(
			Basis.from_scale(Vector3(radius, height, radius)),
			Vector3(c.x, height * 0.30, c.y)))
		_hill_count += 1
		for t in 6:
			var ang := _rng.randf() * TAU
			var rr := _rng.randf_range(0.25, 0.8) * radius
			_add_tree(c + Vector2(cos(ang) * rr, sin(ang) * rr),
				height * (1.0 - rr / radius) * 0.30, trunks, crowns)

	# 2) Faixa externa ao anel viário: serra de horizonte, longe de tudo.
	for k in 14:
		var ang2 := TAU * float(k) / 14.0 + 0.2
		var dist := _rng.randf_range(60.0, 140.0)
		var p := Vector2(b.get_center().x + cos(ang2) * (b.size.x * 0.5 + dist),
			b.get_center().y + sin(ang2) * (b.size.y * 0.5 + dist))
		if data.is_water(p) or data.is_beach(p):
			continue
		var radius2 := _rng.randf_range(24.0, 58.0)
		var height2 := _rng.randf_range(12.0, 34.0)
		hills.append(Transform3D(
			Basis.from_scale(Vector3(radius2, height2, radius2)),
			Vector3(p.x, height2 * 0.30, p.y)))
		_hill_count += 1
		for t in 8:
			var a3 := _rng.randf() * TAU
			var r3 := _rng.randf_range(0.2, 0.85) * radius2
			_add_tree(p + Vector2(cos(a3) * r3, sin(a3) * r3),
				height2 * (1.0 - r3 / radius2) * 0.30, trunks, crowns)

	if not hills.is_empty():
		var mm := kit.make_multimesh(hill_mesh, hill_mat, hills.size())
		mm.name = "Hills"
		for i in hills.size():
			mm.multimesh.set_instance_transform(i, hills[i])
		add_child(mm)
	_commit_trees(trunks, crowns)


func _near_road(point: Vector2, radius: float) -> bool:
	for road in data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		# Descarte rápido por AABB antes de calcular a distância ao segmento.
		if point.x < minf(a.x, b.x) - radius or point.x > maxf(a.x, b.x) + radius:
			continue
		if point.y < minf(a.y, b.y) - radius or point.y > maxf(a.y, b.y) + radius:
			continue
		var ab := b - a
		var t := clampf((point - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
		if a.lerp(b, t).distance_to(point) < radius + float(road["width"]) * 0.5:
			return true
	return false


# ------------------------------------------------------------ Florestas ---

## Árvores dentro de um retângulo (chamado pelo chunk).
func _build_trees_in(rect: Rect2) -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for block in data.blocks:
		if not (block["rect"] as Rect2).intersects(rect):
			continue
		var is_park := bool(block.get("park", false))
		var kind := int(block.get("district", 0))
		var is_green: bool = is_park or kind == CityTypes.DistrictKind.EXPANSION or kind == CityTypes.DistrictKind.SUBURBAN
		if not is_green:
			continue
		var br: Rect2 = block["rect"]
		var count := TREE_PER_PARK if is_park else 5
		for i in count:
			var p: Vector2 = Vector2(
				_rng.randf_range(br.position.x + 2.0, br.end.x - 2.0),
				_rng.randf_range(br.position.y + 2.0, br.end.y - 2.0))
			if not rect.has_point(p):
				continue
			_add_tree(p, 0.0, trunks, crowns)
	_commit_trees(trunks, crowns)


## (legado) florestas de mapa inteiro — mantido para uso em testes.
func _build_forests() -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var planted := 0
	for block in data.blocks:
		var is_park := bool(block.get("park", false))
		var kind := int(block.get("district", 0))
		var is_green := is_park or kind == CityTypes.DistrictKind.EXPANSION or kind == CityTypes.DistrictKind.SUBURBAN
		if not is_green:
			continue
		var rect: Rect2 = block["rect"]
		var count := TREE_PER_PARK if is_park else 6
		for i in count:
			if planted >= FOREST_TREE_COUNT:
				break
			var p := Vector2(
				_rng.randf_range(rect.position.x + 2.0, rect.end.x - 2.0),
				_rng.randf_range(rect.position.y + 2.0, rect.end.y - 2.0))
			_add_tree(p, 0.0, trunks, crowns)
			planted += 1
	_commit_trees(trunks, crowns)


## Árvores alinhadas nas calçadas das praças (ruas de caminhada arborizadas).
func _build_park_trees() -> void:
	pass


func _add_tree(pos: Vector2, ground_y: float, trunks: Array[Transform3D],
		crowns: Array[Transform3D]) -> void:
	var h := _rng.randf_range(2.0, 3.4)
	var cw := _rng.randf_range(2.6, 4.6)
	var base := data.height_at(pos) + ground_y
	trunks.append(Transform3D(
		Basis.from_scale(Vector3(0.26, h, 0.26)),
		Vector3(pos.x, base + h * 0.5, pos.y)))
	crowns.append(Transform3D(
		Basis.from_scale(Vector3(cw, cw * 1.15, cw)),
		Vector3(pos.x, base + h + cw * 0.45, pos.y)))
	_tree_count += 1


func _commit_trees(trunks: Array[Transform3D], crowns: Array[Transform3D]) -> void:
	if trunks.is_empty():
		return
	var tm := kit.make_multimesh(_tree_trunk_mesh(), kit.trunk, trunks.size())
	tm.name = "ForestTrunks"
	for i in trunks.size():
		tm.multimesh.set_instance_transform(i, trunks[i])
	add_child(tm)
	var crown_mat := kit.foliage.duplicate() as StandardMaterial3D
	crown_mat.vertex_color_use_as_albedo = true
	var cm := kit.make_multimesh(_tree_crown_mesh(), crown_mat, crowns.size(),
		false, true)
	cm.name = "ForestCrowns"
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in crowns.size():
		cm.multimesh.set_instance_transform(i, crowns[i])
		# Variação sutil de tom entre árvores (verde mais claro/escuro).
		var t := _rng.randf()
		cm.multimesh.set_instance_color(i, Color(1, 1, 1).lerp(Color(0.78, 0.92, 0.66), t))
	add_child(cm)


## Tronco: cilindro cônico (mais grosso na base) — uma malha para todas as
## árvores, escalada por instância.
func _tree_trunk_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.loft([
		{"y": -0.5, "rx": 0.62, "rz": 0.62},
		{"y": -0.05, "rx": 0.42, "rz": 0.42},
		{"y": 0.5, "rx": 0.34, "rz": 0.34},
	], 7)
	return b.commit()


## Copa: três esferas sobrepostas em low poly (silhueta de árvore, não de cubo).
func _tree_crown_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.sphere_scaled(0.56, Vector3(0, 0.10, 0), Vector3(1.0, 0.92, 1.0), 9, 5)
	b.sphere_scaled(0.44, Vector3(-0.34, -0.16, 0.20), Vector3(1.0, 0.90, 1.0), 8, 4)
	b.sphere_scaled(0.42, Vector3(0.30, -0.12, -0.22), Vector3(1.0, 0.92, 1.0), 8, 4)
	b.sphere_scaled(0.34, Vector3(0.05, 0.36, -0.10), Vector3(1.0, 0.90, 1.0), 8, 4)
	return b.commit()


func hill_count() -> int:
	return _hill_count

func tree_count() -> int:
	return _tree_count