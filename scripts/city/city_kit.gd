extends RefCounted
class_name CityKit
## Kit visual modular: materiais e malhas compartilhados.
##
## Todos os prédios usam UM único ShaderMaterial (facade.gdshader) com variação
## por INSTANCE_CUSTOM. Calçadas, asfalto, faixas, postes, árvores e placas
## também compartilham materiais. Isso mantém o número de draw calls baixo no
## renderer Compatibility, que é o objetivo de desempenho do módulo.

const FACADE_SHADER := "res://shaders/facade.gdshader"

var facade_material: ShaderMaterial
var asphalt: StandardMaterial3D
var asphalt_light: StandardMaterial3D
var sidewalk: StandardMaterial3D
var curb: StandardMaterial3D
var marking_white: StandardMaterial3D
var marking_yellow: StandardMaterial3D
var crosswalk: StandardMaterial3D
var grass: StandardMaterial3D
var concrete: StandardMaterial3D
var metal: StandardMaterial3D
var metal_dark: StandardMaterial3D
var foliage: StandardMaterial3D
var foliage_dark: StandardMaterial3D
var trunk: StandardMaterial3D
var poi_glow: StandardMaterial3D
var parking: StandardMaterial3D
var roof_tile: StandardMaterial3D
var awning: StandardMaterial3D
var sand: StandardMaterial3D
var foam: StandardMaterial3D
var seabed: StandardMaterial3D
var riverbed: StandardMaterial3D
var asphalt_avenue: StandardMaterial3D
var asphalt_highway: StandardMaterial3D
var asphalt_commercial: StandardMaterial3D
var median_grass: StandardMaterial3D
var bump_yellow: StandardMaterial3D
var sign_pole: StandardMaterial3D
var sign_red: StandardMaterial3D
var sign_white: StandardMaterial3D
var sign_blue: StandardMaterial3D
var lamp_led: StandardMaterial3D

var _built: bool = false
var _unit_gable: ArrayMesh


func ensure_built() -> void:
	if _built:
		return
	_built = true

	facade_material = ShaderMaterial.new()
	facade_material.shader = load(FACADE_SHADER)

	asphalt = _tex_mat(Color(0.285, 0.29, 0.30), 0.96, TextureFactory.asphalt(), 0.16)
	asphalt_light = _tex_mat(Color(0.33, 0.335, 0.345), 0.94, TextureFactory.asphalt(), 0.16)
	sidewalk = _tex_mat(Color(0.66, 0.655, 0.63), 0.92, TextureFactory.sidewalk(), 0.30)
	curb = _tex_mat(Color(0.74, 0.74, 0.71), 0.90, TextureFactory.concrete(), 0.55)
	marking_white = _mat(Color(0.86, 0.86, 0.82), 0.85)
	marking_yellow = _mat(Color(0.82, 0.68, 0.22), 0.85)
	crosswalk = _mat(Color(0.88, 0.88, 0.85), 0.85)
	grass = _tex_mat(Color(0.34, 0.50, 0.26), 0.98, TextureFactory.grass(), 0.22)
	concrete = _tex_mat(Color(0.62, 0.61, 0.585), 0.94, TextureFactory.concrete(), 0.34)
	metal = _tex_mat(Color(0.62, 0.64, 0.67), 0.55, TextureFactory.metal(), 0.7, 0.7)
	metal_dark = _tex_mat(Color(0.30, 0.31, 0.33), 0.6, TextureFactory.metal(), 0.7, 0.5)
	foliage = _tex_mat(Color(0.28, 0.46, 0.23), 0.95, TextureFactory.foliage(), 0.7)
	foliage_dark = _tex_mat(Color(0.25, 0.42, 0.22), 0.95, TextureFactory.foliage(), 0.7)
	trunk = _tex_mat(Color(0.40, 0.30, 0.21), 0.96, TextureFactory.wood(), 1.6)
	parking = _tex_mat(Color(0.27, 0.27, 0.28), 0.95, TextureFactory.asphalt(), 0.16)
	# Areia: albedo baixo de propósito. O sol + ambiente somam ~1,3 e, em LDR
	# (Compatibility), um albedo alto estoura para branco puro.
	# Telha cerâmica e toldo de loja (dão a "cara" de cidade brasileira).
	roof_tile = _tex_mat(Color(0.62, 0.33, 0.25), 0.92, TextureFactory.roof_tile(), 0.5)
	awning = _tex_mat(Color(0.78, 0.36, 0.31), 0.88, TextureFactory.fabric(), 1.4)
	sand = _tex_mat(Color(0.62, 0.575, 0.46), 0.98, TextureFactory.sand(), 0.22)
	foam = _mat(Color(0.82, 0.85, 0.87), 0.88)
	seabed = _tex_mat(Color(0.20, 0.34, 0.38), 0.98, TextureFactory.sand(), 0.18)
	riverbed = _tex_mat(Color(0.30, 0.34, 0.31), 0.98, TextureFactory.sand(), 0.18)
	# Asfalto por hierarquia: avenidas/rodovias mais claras (mais tráfego,
	# desgaste), ruas mais escuras. Dá identidade visual sem mudar geometria.
	asphalt_avenue = _tex_mat(Color(0.315, 0.318, 0.328), 0.95, TextureFactory.asphalt(), 0.16)
	asphalt_highway = _tex_mat(Color(0.34, 0.343, 0.353), 0.94, TextureFactory.asphalt(), 0.16)
	asphalt_commercial = _tex_mat(Color(0.295, 0.298, 0.308), 0.96, TextureFactory.asphalt(), 0.16)
	median_grass = _tex_mat(Color(0.33, 0.48, 0.25), 0.97, TextureFactory.grass(), 0.22)
	bump_yellow = _mat(Color(0.80, 0.66, 0.18), 0.86)
	sign_pole = _mat(Color(0.42, 0.43, 0.46), 0.6, 0.4)
	sign_red = _mat(Color(0.72, 0.10, 0.10), 0.7)
	sign_white = _mat(Color(0.92, 0.92, 0.90), 0.75)
	sign_blue = _mat(Color(0.12, 0.28, 0.62), 0.72)
	# Luminária LED branca (≈4000–5000 K): leve toque frio, emissiva.
	lamp_led = StandardMaterial3D.new()
	lamp_led.albedo_color = Color(0.93, 0.96, 1.0)
	lamp_led.emission_enabled = true
	lamp_led.emission = Color(0.90, 0.94, 1.0)
	lamp_led.emission_energy_multiplier = 2.4
	lamp_led.roughness = 0.4
	# Material emissivo para marcar os POIs no mundo (azul-claro, igual ao mapa).
	poi_glow = StandardMaterial3D.new()
	poi_glow.albedo_color = Color(0.62, 0.86, 1.0)
	poi_glow.emission_enabled = true
	poi_glow.emission = Color(0.42, 0.72, 1.0)
	poi_glow.emission_energy_multiplier = 1.6
	poi_glow.roughness = 0.4


## Material de asfalto conforme a categoria (identidade visual da hierarquia).
func asphalt_for_class(road_class: int) -> StandardMaterial3D:
	match road_class:
		CityTypes.RoadClass.HIGHWAY:
			return asphalt_highway
		CityTypes.RoadClass.ARTERIAL, CityTypes.RoadClass.AVENUE:
			return asphalt_avenue
		CityTypes.RoadClass.COMMERCIAL:
			return asphalt_commercial
		_:
			return asphalt


func _mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


## Material com textura procedural em mapeamento TRIPLANAR de MUNDO.
##
## Por que triplanar de mundo: as pistas/calçadas vêm de ArrayMesh sem UV e
## os prédios/mobiliário são MultiMesh de um box unitário escalado — em ambos
## os casos um UV comum esticaria a textura. O triplanar projeta a textura a
## partir das coordenadas de mundo, então a granulação fica sempre na mesma
## escala, em qualquer geometria. Custo: 3 amostras por pixel (aceitável no
## renderer Compatibility para materiais de superfície).
##
## `world_scale` = repetições por metro (1/6 ≈ textura a cada 6 m).
func _tex_mat(color: Color, roughness: float, tex: Texture2D,
		world_scale: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex
	m.roughness = roughness
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(world_scale, world_scale, world_scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Malha unitária de caixa (1x1x1) usada por MultiMesh: a escala vem da
## transformação de cada instância, então uma única malha serve para todos os
## prédios.
func unit_box() -> BoxMesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	return box


## Malha de telhado de duas águas UNITÁRIA (1×1×1), escalada por instância.
## Substitui a "caixa achatada" que fazia os telhados parecerem blocos.
func unit_gable() -> ArrayMesh:
	if _unit_gable != null:
		return _unit_gable
	var b := MeshBuilder.new()
	b.gable_roof(Vector3.ONE, Vector3.ZERO, 0.0)
	_unit_gable = b.commit()
	return _unit_gable


## Malha de cilindro unitário (poste/árvore).
func unit_cylinder(top_radius: float = 0.5, height: float = 1.0) -> CylinderMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_radius
	cyl.bottom_radius = top_radius
	cyl.height = height
	cyl.radial_segments = 8
	cyl.rings = 1
	return cyl


## Cria um MultiMeshInstance3D configurado para transformações por instância.
func make_multimesh(mesh: Mesh, material: Material, count: int,
		instance_custom: bool = false, instance_colors: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = instance_custom
	mm.use_colors = instance_colors
	mm.mesh = mesh
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	return node