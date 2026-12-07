extends CanvasLayer
class_name ColorGrade
## Pós-processamento de color grading cinematográfico (fullscreen).
##
## Aplica o shader `color_grade.gdshader` sobre o frame já tonemapeado. Os
## parâmetros mudam com o HORÁRIO e o CLIMA para dar identidade própria:
##
##   Manhã   → leve calor, contraste equilibrado, saturação natural.
##   Meio-dia→ neutro, boa visibilidade.
##   Tarde   → dourado/quente, transição cinematográfica.
##   Noite   → azulado discreto, luzes urbanas quentes preservadas.
##   Chuva   → dessaturação suave + contraste atmosférico.
##
## Não interfere em HUD/mapa (CanvasLayer com layer baixo e mouse_filter
## ignorado); o HUD desenha por cima. Compatível com o renderer Compatibility.

## Camada ABAIXO da HUD (HUD usa layer padrão 1) para não tingir a interface.
const GRADE_LAYER := -10

var _rect: ColorRect
var _mat: ShaderMaterial
var _time: float = 0.0

## Estado-alvo (interpolado suavemente para evitar "pulos" ao trocar horário).
var _target := {
	"exposure": 1.0, "contrast": 1.05, "saturation_master": 0.92,
	"sat_red": 1.0, "sat_green": 1.0, "sat_blue": 1.0,
	"temperature": 0.0, "tint": 0.0, "split_amount": 0.35, "vignette": 0.18,
}
var _current := {}
var _shadow_tint := Color(1, 1, 1)
var _highlight_tint := Color(1, 1, 1)
var _target_shadow := Color(1, 1, 1)
var _target_highlight := Color(1, 1, 1)
var enabled: bool = true


func _ready() -> void:
	layer = GRADE_LAYER
	_rect = ColorRect.new()
	_rect.name = "GradeRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/color_grade.gdshader")
	_rect.material = _mat
	add_child(_rect)
	_current = _target.duplicate()
	_apply_uniforms()
	set_process(true)


func _process(delta: float) -> void:
	if not enabled:
		return
	_time += delta
	# Interpola em direção ao alvo (transições suaves entre horários/climas).
	var k := clampf(delta * 2.5, 0.0, 1.0)
	for key in _target.keys():
		_current[key] = lerpf(float(_current.get(key, 0.0)), float(_target[key]), k)
	_shadow_tint = _shadow_tint.lerp(_target_shadow, k)
	_highlight_tint = _highlight_tint.lerp(_target_highlight, k)
	_apply_uniforms()


func _apply_uniforms() -> void:
	if _mat == null:
		return
	for key in _current.keys():
		_mat.set_shader_parameter(key, float(_current[key]))
	_mat.set_shader_parameter("shadow_tint", _shadow_tint)
	_mat.set_shader_parameter("highlight_tint", _highlight_tint)


## Define o grade-alvo a partir do horário (h 0..24), fator dia e clima.
## `weather` traz rain/fog/storminess (0..1). Os valores são escolhidos para
## dessaturar o excesso atual e dar coerência cinematográfica sem lavar a cor.
func update_grade(hour: float, day_factor: float, weather: Dictionary) -> void:
	var rain := clampf(float(weather.get("rain", 0.0)), 0.0, 1.0)
	var fog := clampf(float(weather.get("fog", 0.0)), 0.0, 1.0)
	var storm := clampf(float(weather.get("storminess", 0.0)), 0.0, 1.0)

	# Base neutra (dia) — saturação global reduzida para combater o exagero.
	var exposure := 1.0
	var contrast := 1.04
	var sat_master := 0.90
	var sat_r := 0.94
	var sat_g := 0.88   # verde era o mais artificialmente vibrante
	var sat_b := 0.90
	var temperature := 0.0
	var tint := 0.0
	var split := 0.30
	var vignette := 0.16
	var shadow_t := Color(0.94, 0.97, 1.04)   # sombras levemente frias
	var high_t := Color(1.03, 1.0, 0.96)       # luzes levemente quentes

	# Curvas por período do dia.
	var tw := 0.0
	if hour >= 5.0 and hour < 8.5:
		# Manhã: calor leve, contraste equilibrado.
		var t := smoothstep(5.0, 8.5, hour)
		temperature = lerpf(0.12, 0.02, t)
		sat_master = lerpf(0.90, 0.92, t)
		contrast = 1.05
	elif hour >= 8.5 and hour < 16.0:
		# Meio-dia/tarde-clara: neutro.
		temperature = 0.0
		sat_master = 0.90
		contrast = 1.04
	elif hour >= 16.0 and hour < 19.5:
		# Fim de tarde: dourado/quente cinematográfico.
		var t := smoothstep(16.0, 19.5, hour)
		temperature = lerpf(0.05, 0.22, t)
		contrast = lerpf(1.05, 1.10, t)
		sat_master = lerpf(0.92, 0.95, t)
		sat_b = 0.86
		shadow_t = Color(0.95, 0.93, 1.02)
		high_t = Color(1.08, 1.0, 0.92)
		split = lerpf(0.30, 0.45, t)
	else:
		# Noite: azulado discreto, preserva detalhes e luzes quentes urbanas.
		temperature = -0.06
		contrast = 1.06
		sat_master = 0.90
		sat_b = 0.96
		split = 0.32
		shadow_t = Color(0.90, 0.95, 1.10)
		high_t = Color(1.04, 1.0, 0.95)
		vignette = 0.12

	# Noite: exposição NÃO é elevada. Elevar a exposição clareava a cena
	# inteira (inclusive o asfalto longe de postes, dando o tom "marrom/quente"
	# e faixas de pedestre quase brancas). A legibilidade vem do piso de
	# ambiente + luz da Lua, não de exposição.
	if day_factor < 0.35:
		exposure = 1.0

	# Chuva/neblina: dessatura suave + contraste atmosférico, sombras frias.
	var wet := clampf(rain * 0.6 + fog * 0.5 + storm * 0.7, 0.0, 1.0)
	sat_master = lerpf(sat_master, 0.80, wet)
	contrast = lerpf(contrast, 1.10, wet * 0.7)
	temperature = lerpf(temperature, -0.05, wet * 0.6)
	split = lerpf(split, 0.42, wet * 0.5)
	shadow_t = shadow_t.lerp(Color(0.92, 0.96, 1.08), wet * 0.5)

	_target = {
		"exposure": exposure, "contrast": contrast, "saturation_master": sat_master,
		"sat_red": sat_r, "sat_green": sat_g, "sat_blue": sat_b,
		"temperature": temperature, "tint": tint, "split_amount": split,
		"vignette": vignette,
	}
	_target_shadow = shadow_t
	_target_highlight = high_t


func set_enabled(v: bool) -> void:
	enabled = v
	if _rect != null:
		_rect.visible = v


## Estado atual (para testes/HUD).
func current_state() -> Dictionary:
	return _current.duplicate()