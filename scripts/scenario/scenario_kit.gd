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
var concrete: StandardMaterial3D
var concrete_dark: StandardMaterial3D
## Interior (fundo/paredes) das bocas de lobo: bem escuro, lê como vazio.
var drain_void: StandardMaterial3D
var wall: StandardMaterial3D
var marking_white: StandardMaterial3D
var marking_yellow: StandardMaterial3D
var metal: StandardMaterial3D
var metal_dark: StandardMaterial3D
var pole: StandardMaterial3D
var trunk: StandardMaterial3D
var foliage: StandardMaterial3D
## Variantes de folhagem (variação de tonalidade controlada, sem custo de
## materiais únicos por árvore): três verdes + um verde-amarelado.
var foliage_light: StandardMaterial3D
var foliage_mid: StandardMaterial3D
var foliage_dark: StandardMaterial3D
var foliage_olive: StandardMaterial3D
var roof_tile: StandardMaterial3D
var roof_dark: StandardMaterial3D
var glass: StandardMaterial3D
var wood: StandardMaterial3D
var door: StandardMaterial3D
var garage: StandardMaterial3D
var sign_pole: StandardMaterial3D
var sign_red: StandardMaterial3D
var sign_white: StandardMaterial3D
var sign_blue: StandardMaterial3D
var sign_green: StandardMaterial3D
var sign_yellow: StandardMaterial3D
var lamp_led: StandardMaterial3D
## Poste padronizado: metal claro (cinza-prata), como no modelo de referência.
var lamp_pole: StandardMaterial3D
## Difusor da luminária: amarelo-âmbar quente (cara de poste de rua real).
var lamp_lens: StandardMaterial3D
var signal_red: StandardMaterial3D
var signal_amber: StandardMaterial3D
var signal_green: StandardMaterial3D
var signal_body: StandardMaterial3D

## Fachadas das casas: um material por tom (o shader usa INSTANCE_CUSTOM para a
## cor; aqui, como as casas são geometria mesclada, cada tom é um material).
var facade_material: ShaderMaterial
var facade_tints: Array[Color] = []

var _built: bool = false


func ensure_built() -> void:
	if _built:
		return
	_built = true

	asphalt = _tex(Color(0.235, 0.240, 0.250), 0.96, TextureFactory.asphalt(), 0.16, 0.0, "asphalt")
	asphalt_avenue = _tex(Color(0.255, 0.260, 0.270), 0.95, TextureFactory.asphalt(), 0.16, 0.0, "asphalt")
	sidewalk = _tex(Color(0.655, 0.650, 0.625), 0.92, TextureFactory.sidewalk(), 0.34, 0.0, "sidewalk")
	curb = _tex(Color(0.760, 0.755, 0.730), 0.90, TextureFactory.concrete(), 0.55, 0.0, "concrete")
	median_grass = _tex(Color(0.320, 0.470, 0.240), 0.97, TextureFactory.grass(), 0.24, 0.0, "grass")
	grass = _tex(Color(0.335, 0.490, 0.255), 0.98, TextureFactory.grass(), 0.22, 0.0, "grass")
	dirt = _tex(Color(0.400, 0.330, 0.240), 0.99, TextureFactory.sand(), 0.20, 0.0, "sand")
	# Ciclovia: vermelho-tijolo, claramente distinto do asfalto e da calçada.
	bike_lane = _tex(Color(0.470, 0.150, 0.115), 0.94, TextureFactory.concrete(), 0.30, 0.0, "concrete")
	concrete = _tex(Color(0.620, 0.610, 0.585), 0.94, TextureFactory.concrete(), 0.34, 0.0, "concrete")
	concrete_dark = _tex(Color(0.480, 0.475, 0.460), 0.94, TextureFactory.concrete(), 0.34, 0.0, "concrete")
	# Fundo das bocas de lobo: quase preto e áspero (lê como profundidade).
	drain_void = _mat(Color(0.085, 0.085, 0.090), 0.98)
	wall = _tex(Color(0.585, 0.575, 0.550), 0.95, TextureFactory.concrete(), 0.28, 0.0, "concrete")

	# Tinta de sinalização horizontal. Continua sendo TINTA sobre asfalto (não
	# é fonte de luz), mas recebe uma leve auto-iluminação que simula a
	# retrorrefletividade real da tinta viária: à noite, mesmo com pouca luz
	# ambiente, a faixa branca continua legível e não fica preta.
	marking_white = _marking_mat(Color(0.90, 0.90, 0.87), 0.78, Color(0.42, 0.42, 0.40), 0.55)
	marking_yellow = _marking_mat(Color(0.86, 0.72, 0.20), 0.78, Color(0.30, 0.24, 0.06), 0.5)

	metal = _tex(Color(0.620, 0.640, 0.670), 0.55, TextureFactory.metal(), 0.7, 0.7, "metal")
	metal_dark = _tex(Color(0.280, 0.290, 0.310), 0.60, TextureFactory.metal(), 0.7, 0.5, "metal")
	pole = _tex(Color(0.360, 0.370, 0.390), 0.55, TextureFactory.metal(), 0.6, 0.5, "metal")
	trunk = _tex(Color(0.400, 0.300, 0.210), 0.96, TextureFactory.wood(), 1.6, 0.0, "wood")
	foliage = _foliage_mat(Color(0.300, 0.490, 0.235))
	# Variações de copa: mesma textura, tons diferentes (identidade coerente).
	foliage_light = _foliage_mat(Color(0.380, 0.575, 0.265))
	foliage_mid = _foliage_mat(Color(0.300, 0.480, 0.230))
	foliage_dark = _foliage_mat(Color(0.225, 0.385, 0.195))
	foliage_olive = _foliage_mat(Color(0.375, 0.450, 0.205))

	roof_tile = _tex(Color(0.520, 0.290, 0.220), 0.92, TextureFactory.roof_tile(), 0.5, 0.0, "roof_tile")
	roof_dark = _tex(Color(0.300, 0.300, 0.315), 0.90, TextureFactory.roof_tile(), 0.5, 0.0, "roof_tile")

	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.130, 0.180, 0.230)
	glass.roughness = 0.12
	glass.metallic = 0.55
	wood = _tex(Color(0.520, 0.380, 0.250), 0.92, TextureFactory.wood(), 1.2, 0.0, "wood")
	door = _mat(Color(0.230, 0.270, 0.320), 0.72)
	garage = _mat(Color(0.830, 0.825, 0.800), 0.70)

	sign_pole = _mat(Color(0.420, 0.430, 0.460), 0.60, 0.4)
	sign_red = _mat(Color(0.720, 0.100, 0.100), 0.70)
	sign_white = _mat(Color(0.920, 0.920, 0.900), 0.75)
	sign_blue = _mat(Color(0.120, 0.280, 0.620), 0.72)
	sign_green = _mat(Color(0.100, 0.480, 0.240), 0.72)
	sign_yellow = _mat(Color(0.900, 0.720, 0.120), 0.72)

	signal_body = _mat(Color(0.150, 0.160, 0.170), 0.65)
	signal_red = _emissive(Color(0.95, 0.12, 0.10), 2.2)
	signal_amber = _emissive(Color(0.95, 0.70, 0.10), 0.15)
	signal_green = _emissive(Color(0.10, 0.85, 0.35), 0.15)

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


## Material de sinalização horizontal: albedo claro + leve emissão (a tinta
## reflete de volta a luz dos faróis/postes). A emissão é baixa para NÃO
## transformar a faixa em objeto luminoso — só evita que ela fique preta à noite.
func _marking_mat(albedo: Color, roughness: float, emit: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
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