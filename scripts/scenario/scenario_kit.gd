extends RefCounted
class_name ScenarioKit
## Materiais compartilhados do cenário experimental v0.7.0.
##
## Reaproveita a `TextureFactory` (texturas procedurais em cache) e o shader de
## fachada já existentes no projeto. Nenhum material novo é "pesado": tudo é
## StandardMaterial3D com mapeamento TRIPLANAR de mundo, então a mesma textura
## serve para qualquer geometria sem UV esticado.
##
## Identidade visual: mantém a paleta da versão anterior (asfalto escuro,
## calçada clara, concreto, grama), agora com pavimentação vermelha de ciclovia
## e cores de fachada residencial variadas.

const FACADE_SHADER := "res://shaders/facade.gdshader"

var asphalt: StandardMaterial3D
var asphalt_avenue: StandardMaterial3D
var sidewalk: StandardMaterial3D
var curb: StandardMaterial3D
var median_grass: StandardMaterial3D
var grass: StandardMaterial3D
var dirt: StandardMaterial3D
var bike_lane: StandardMaterial3D
## Tinta de sinalização horizontal (ciclovia, faixas de pedestre, área de
## conflito). Mesma textura de concreto da ciclovia: lê como tinta sobre piso.
var road_paint_white: StandardMaterial3D
var road_paint_yellow: StandardMaterial3D
var concrete: StandardMaterial3D
var concrete_dark: StandardMaterial3D
## Interior (fundo/paredes) das bocas de lobo: bem escuro, lê como vazio.
var drain_void: StandardMaterial3D
var wall: StandardMaterial3D
var metal: StandardMaterial3D
var metal_dark: StandardMaterial3D
var trunk: StandardMaterial3D
var foliage: StandardMaterial3D
## Árvores (`improve-urban-trees`, D3): casca/estipe e quatro malhas de copa
## (três verdes, com cachos e frondes, e uma de flores rosa e amarelas), todos com o vento de `tree_wind.gdshaderinc`.
## O vento é escrito pelo construtor (`ScenarioBuilder.set_tree_wind`).
var tree_bark: ShaderMaterial
var tree_leaves: Array[ShaderMaterial] = []
const TREE_LEAF_TINTS: Array[Color] = [
	Color(0.360, 0.560, 0.250),   # verde claro
	Color(0.275, 0.465, 0.205),   # verde médio
	Color(0.205, 0.370, 0.170),   # verde escuro
	Color(0.960, 0.760, 0.160),   # malha das flores (o tom vem de UV2: amarelo/rosa)
]
var roof_tile: StandardMaterial3D
var roof_dark: StandardMaterial3D
var glass: StandardMaterial3D
var wood: StandardMaterial3D
var door: StandardMaterial3D
var garage: StandardMaterial3D
var lamp_led: StandardMaterial3D
## Poste padronizado: metal claro (cinza-prata), como no modelo de referência.
var lamp_pole: StandardMaterial3D
## Difusor da luminária: amarelo-âmbar quente (cara de poste de rua real).
var lamp_lens: StandardMaterial3D

## Fachadas das casas: um material por tom (o shader usa INSTANCE_CUSTOM para a
## cor; aqui, como as casas são geometria mesclada, cada tom é um material).
var facade_material: ShaderMaterial
var facade_tints: Array[Color] = []

var _built: bool = false


func ensure_built() -> void:
	if _built:
		return
	_built = true

	# uv1_scale = repeticoes por metro. AUMENTAR reduz o texel no mundo.
	# Asfalto 0.16 -> 0.40 (texel 12,2 -> 4,9 mm) e calcada 0.34 -> 0.60
	# (5,7 -> 3,3 mm): com o grao ja reduzido na fonte (5.1), o texel menor
	# faz a variacao de desgaste aparecer em escala de PAVIMENTO, nao de grao.
	# Concreto 0.55 -> 0.72 (7,1 -> 5,4 mm) pelo mesmo motivo.
	asphalt = _tex(Color(0.235, 0.240, 0.250), 0.96, TextureFactory.asphalt(), 0.40, 0.0, "asphalt")
	asphalt_avenue = _tex(Color(0.255, 0.260, 0.270), 0.95, TextureFactory.asphalt(), 0.40, 0.0, "asphalt")
	sidewalk = _tex(Color(0.655, 0.650, 0.625), 0.92, TextureFactory.sidewalk(), 0.60, 0.0, "sidewalk")
	curb = _tex(Color(0.760, 0.755, 0.730), 0.90, TextureFactory.concrete(), 0.72, 0.0, "concrete")
	median_grass = _tex(Color(0.320, 0.470, 0.240), 0.97, TextureFactory.grass(), 0.24, 0.0, "grass")
	grass = _tex(Color(0.335, 0.490, 0.255), 0.98, TextureFactory.grass(), 0.22, 0.0, "grass")
	dirt = _tex(Color(0.400, 0.330, 0.240), 0.99, TextureFactory.sand(), 0.20, 0.0, "sand")
	# Ciclovia: vermelho-tijolo, claramente distinto do asfalto e da calçada.
	bike_lane = _tex(Color(0.470, 0.150, 0.115), 0.94, TextureFactory.concrete(), 0.30, 0.0, "concrete")
	road_paint_white = _tex(Color(0.860, 0.860, 0.840), 0.90, TextureFactory.concrete(), 0.30, 0.0, "concrete")
	road_paint_yellow = _tex(Color(0.880, 0.680, 0.100), 0.90, TextureFactory.concrete(), 0.30, 0.0, "concrete")
	concrete = _tex(Color(0.620, 0.610, 0.585), 0.94, TextureFactory.concrete(), 0.34, 0.0, "concrete")
	concrete_dark = _tex(Color(0.480, 0.475, 0.460), 0.94, TextureFactory.concrete(), 0.34, 0.0, "concrete")
	# Fundo das bocas de lobo: quase preto e áspero (lê como profundidade).
	drain_void = _mat(Color(0.085, 0.085, 0.090), 0.98)
	wall = _tex(Color(0.585, 0.575, 0.550), 0.95, TextureFactory.concrete(), 0.28, 0.0, "concrete")

	metal = _tex(Color(0.620, 0.640, 0.670), 0.55, TextureFactory.metal(), 0.7, 0.7, "metal")
	metal_dark = _tex(Color(0.280, 0.290, 0.310), 0.60, TextureFactory.metal(), 0.7, 0.5, "metal")
	trunk = _tex(Color(0.400, 0.300, 0.210), 0.96, TextureFactory.wood(), 1.6, 0.0, "wood")
	foliage = _foliage_mat(Color(0.300, 0.490, 0.235))
	# Árvores: casca e copas com shader de vento (mesma textura, quatro tons).
	tree_bark = ShaderMaterial.new()
	tree_bark.shader = load("res://shaders/tree_bark.gdshader")
	tree_bark.set_shader_parameter("bark_tex", TextureFactory.bark())
	tree_bark.set_shader_parameter("palm_tex", TextureFactory.palm_trunk())
	tree_bark.set_shader_parameter("phoenix_tex", TextureFactory.phoenix_trunk())
	tree_leaves.clear()
	var leaf_shader := load("res://shaders/tree_leaves.gdshader") as Shader
	for tint in TREE_LEAF_TINTS:
		var lm := ShaderMaterial.new()
		lm.shader = leaf_shader
		lm.set_shader_parameter("leaf_tex", TextureFactory.leaf_cluster())
		lm.set_shader_parameter("frond_tex", TextureFactory.palm_frond())
		lm.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		tree_leaves.append(lm)

	roof_tile = _tex(Color(0.520, 0.290, 0.220), 0.92, TextureFactory.roof_tile(), 0.5, 0.0, "roof_tile")
	roof_dark = _tex(Color(0.300, 0.300, 0.315), 0.90, TextureFactory.roof_tile(), 0.5, 0.0, "roof_tile")

	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.130, 0.180, 0.230)
	glass.roughness = 0.12
	glass.metallic = 0.55
	wood = _tex(Color(0.520, 0.380, 0.250), 0.92, TextureFactory.wood(), 1.2, 0.0, "wood")
	door = _mat(Color(0.230, 0.270, 0.320), 0.72)
	garage = _mat(Color(0.830, 0.825, 0.800), 0.70)

	lamp_led = _emissive(Color(0.930, 0.960, 1.0), 2.4)
	# Poste de iluminação padrão: metal claro + difusor LED BRANCO (~5000 K).
	lamp_pole = _tex(Color(0.640, 0.650, 0.670), 0.52, TextureFactory.metal(), 0.7, 0.55, "metal")
	# Bulbo branco levemente frio — mesma cor da luz dinâmica e da poça no chão
	# (`ScenarioLights.LIGHT_COLOR`), para perto e longe lerem igual.
	lamp_lens = _emissive(Color(0.93, 0.96, 1.0), 4.0)
	lamp_lens.roughness = 0.35

	# Fachadas: o shader já desenha janelas/porta/telhado por matemática.
	facade_material = ShaderMaterial.new()
	facade_material.shader = load(FACADE_SHADER)
	# Residencial: janelas menores e sem vitrine comercial no térreo.
	facade_material.set_shader_parameter("window_width", 1.05)
	facade_material.set_shader_parameter("floor_height", 3.0)
	facade_material.set_shader_parameter("ground_floor_height", 3.0)
	facade_material.set_shader_parameter("default_glass_ratio", 0.16)
	facade_material.set_shader_parameter("lit_ratio", 0.22)
	facade_material.set_shader_parameter("grime_strength", 0.20)
	facade_material.set_shader_parameter("pilaster_ratio", 0.04)
	facade_material.set_shader_parameter("band_ratio", 0.05)
	facade_material.set_shader_parameter("shop_strength", 0.0)

	facade_tints = [
		Color(0.86, 0.82, 0.74), Color(0.78, 0.84, 0.86), Color(0.90, 0.86, 0.78),
		Color(0.72, 0.80, 0.72), Color(0.84, 0.72, 0.66), Color(0.70, 0.74, 0.82),
		Color(0.88, 0.80, 0.62), Color(0.76, 0.72, 0.68), Color(0.82, 0.74, 0.80),
	]


## Cópia do material de fachada com um tom de tinta próprio. O shader usa
## INSTANCE_CUSTOM, mas como aqui as casas são geometria mesclada (não
## MultiMesh), a cor precisa vir de um parâmetro de shader por material.
func facade_variant(tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = facade_material.shader
	for key in FACADE_PARAMS:
		m.set_shader_parameter(key, facade_material.get_shader_parameter(key))
	m.set_shader_parameter("albedo_tint", tint)
	return m


## Parâmetros explícitos (ShaderMaterial não expõe uma lista portátil).
const FACADE_PARAMS := [
	"window_width", "floor_height", "ground_floor_height", "default_glass_ratio",
	"lit_ratio", "grime_strength", "pilaster_ratio", "band_ratio", "shop_strength",
]


func _mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


## Material de folhagem: textura de folhas + leve "translucência" (rim light)
## para a copa não virar uma massa preta nas partes em sombra. Sem custo extra
## de luz — só o sombreamento difuso do material.
func _foliage_mat(color: Color) -> StandardMaterial3D:
	var m := _tex(color, 0.88, TextureFactory.foliage(), 0.7)
	# Backface culling desligado: copas vistas por dentro (câmera no meio da
	# árvore) não abrem "buracos".
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Rim light sutil realça a silhueta da copa contra o céu.
	m.rim_enabled = true
	m.rim = 0.28
	m.rim_tint = 0.55
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	return m


func _tex(color: Color, roughness: float, tex: Texture2D, world_scale: float,
		metallic: float = 0.0, normal_key: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex
	m.roughness = roughness
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(world_scale, world_scale, world_scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# PBR: normal map derivada da própria textura de albedo (mesmo tile).
	if normal_key != "":
		var ntex := TextureFactory.normal_for(normal_key, tex.get_width())
		if ntex != null:
			m.normal_enabled = true
			m.normal_texture = ntex
			m.normal_scale = 1.0
	return m