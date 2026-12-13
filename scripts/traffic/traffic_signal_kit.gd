extends RefCounted
class_name TrafficSignalKit
## Materiais e malhas COMPARTILHADOS dos semáforos (D7).
##
## Tudo é criado uma vez e reaproveitado por todas as cabeças: seis materiais de
## lente ({vermelho, amarelo, verde} × {aceso, apagado}), a carcaça escura, o
## metal dos suportes, a malha da lente e a textura de pontos de LED. A cabeça
## só troca o `material_override` das lentes quando o aspecto muda — nada de
## material único por lente, para os semáforos poderem se multiplicar pela
## cidade sem quebrar o batching.

const COUNTDOWN_SHADER := "res://shaders/signal_countdown.gdshader"

## Raio e espessura da lente (escala da cabeça em TrafficSignalGeometry).
const LENS_RADIUS := TrafficSignalGeometry.LENS_RADIUS
const LENS_DEPTH := 0.02
const LENS_SEGMENTS := 24
## Passo dos pontos de LED na lente (m). A textura tem 8×8 pontos por tile.
const LED_PITCH := 0.012
const LED_DOTS_PER_TILE := 8
const LED_TEX_SIZE := 64

## Baixo o bastante para a cor não "estourar" em branco no tonemap; o glow do
## ambiente cuida do halo.
const LIT_ENERGY := 3.0

## Cor da luz acesa (emissão) por aspecto.
const LIT_COLORS := {
	TrafficSignalPlan.Aspect.RED: Color(1.0, 0.05, 0.03),
	TrafficSignalPlan.Aspect.AMBER: Color(1.0, 0.50, 0.02),
	TrafficSignalPlan.Aspect.GREEN: Color(0.05, 1.0, 0.40),
}
## Vidro apagado: escuro, mas ainda com a cor da lente (como na foto real).
const OFF_COLORS := {
	TrafficSignalPlan.Aspect.RED: Color(0.22, 0.03, 0.02),
	TrafficSignalPlan.Aspect.AMBER: Color(0.24, 0.135, 0.015),
	TrafficSignalPlan.Aspect.GREEN: Color(0.02, 0.20, 0.09),
}
## Cor dos dígitos do temporizador por aspecto.
const DIGIT_COLORS := {
	TrafficSignalPlan.Aspect.RED: Color(1.0, 0.15, 0.08),
	TrafficSignalPlan.Aspect.AMBER: Color(1.0, 0.62, 0.05),
	TrafficSignalPlan.Aspect.GREEN: Color(0.20, 1.0, 0.40),
}

static var _lens_materials: Dictionary = {}
static var _housing: StandardMaterial3D
static var _metal: StandardMaterial3D
static var _led_texture: ImageTexture
static var _lens_mesh: ArrayMesh
static var _countdown_shader: Shader


## Material da lente do `aspect`, aceso ou apagado (sempre a mesma instância).
static func lens_material(aspect: int, lit: bool) -> StandardMaterial3D:
	var key := aspect * 2 + (1 if lit else 0)
	if _lens_materials.has(key):
		return _lens_materials[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.15
	if lit:
		var c: Color = LIT_COLORS[aspect]
		m.albedo_color = Color(c.r * 0.6, c.g * 0.6, c.b * 0.6)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = LIT_ENERGY
		m.emission_texture = led_texture()
		# MULTIPLY: a textura de pontos MODULA a cor. O padrão (ADD) somaria o
		# branco da textura à cor e a lente ficaria rosada/branca.
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		# Triplanar LOCAL: os pontos ficam presos à lente, em qualquer rotação.
		m.uv1_triplanar = true
		m.uv1_world_triplanar = false
		var s := 1.0 / (LED_PITCH * LED_DOTS_PER_TILE)
		m.uv1_scale = Vector3(s, s, s)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		m.albedo_color = OFF_COLORS[aspect]
		m.metallic_specular = 0.7
	_lens_materials[key] = m
	return m


## Carcaça, palas e caixa do temporizador: quase preto azulado (desenho).
static func housing_material() -> StandardMaterial3D:
	if _housing == null:
		_housing = StandardMaterial3D.new()
		_housing.albedo_color = Color(0.070, 0.080, 0.105)
		_housing.roughness = 0.6
		# Palas são cascas finas: precisam das duas faces.
		_housing.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _housing


## Suporte, braço e postes provisórios: cinza metálico claro (desenho).
static func metal_material() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color(0.62, 0.64, 0.68)
		_metal.roughness = 0.5
		_metal.metallic = 0.5
	return _metal


static func digit_color(aspect: int) -> Color:
	return DIGIT_COLORS.get(aspect, Color.WHITE)


## Novo material do mostrador (um por GRUPO, criado pelo controlador).
static func new_countdown_material() -> ShaderMaterial:
	if _countdown_shader == null:
		_countdown_shader = load(COUNTDOWN_SHADER)
	var m := ShaderMaterial.new()
	m.shader = _countdown_shader
	m.set_shader_parameter("value", 0)
	m.set_shader_parameter("lit", true)
	m.set_shader_parameter("digit_color", digit_color(TrafficSignalPlan.Aspect.RED))
	return m


## Disco da lente (centrado na origem, face frontal em +Z), compartilhado.
static func lens_mesh() -> ArrayMesh:
	if _lens_mesh == null:
		var sm := ScenarioMesh.new()
		# O cilindro do ScenarioMesh é vertical (+Y): gira 90° em X para o eixo
		# virar +Z (a tampa superior vira a face da lente).
		sm.push_transform(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		sm.cylinder(Vector3(0.0, -LENS_DEPTH * 0.5, 0.0), LENS_RADIUS, LENS_DEPTH, LENS_SEGMENTS)
		sm.pop_transform()
		_lens_mesh = sm.commit()
	return _lens_mesh


## Textura de pontos de LED (branco sobre cinza), gerada uma vez.
static func led_texture() -> ImageTexture:
	if _led_texture == null:
		var img := Image.create(LED_TEX_SIZE, LED_TEX_SIZE, false, Image.FORMAT_RGB8)
		var cell := float(LED_TEX_SIZE) / float(LED_DOTS_PER_TILE)
		var radius := cell * 0.40
		for y in LED_TEX_SIZE:
			for x in LED_TEX_SIZE:
				var cx := fposmod(float(x) + 0.5, cell) - cell * 0.5
				var cy := fposmod(float(y) + 0.5, cell) - cell * 0.5
				var d := sqrt(cx * cx + cy * cy)
				# Ponto aceso com borda suave; entre pontos fica um fundo baixo
				# para a lente não "sumir" quando vista de longe (mipmaps).
				var v := lerpf(0.30, 1.0, clampf((radius - d) / 1.2 + 0.5, 0.0, 1.0))
				img.set_pixel(x, y, Color(v, v, v))
		img.generate_mipmaps()
		_led_texture = ImageTexture.create_from_image(img)
	return _led_texture
