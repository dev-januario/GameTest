extends Node
class_name DayNightCycle
## Ciclo dia/noite controlado por um único relógio contínuo.
##
## A velocidade do tempo vem exclusivamente de `TimeConfig`
## (`resources/time_config.tres`): 2 s reais = 1 minuto de jogo, portanto um
## dia completo leva 48 min reais. Nenhum outro módulo mantém relógio próprio.
##
## O avanço usa `delta` real do `_process`, então é independente de FPS. O nó
## herda o modo de processo padrão: quando a árvore é pausada (`paused`), o
## `_process` deixa de rodar e o relógio congela naturalmente.
##
## Iluminação econômica: não usa luzes pontuais. Ajusta cor/energia do sol,
## do céu, do ambiente e do nevoeiro, além da emissão das janelas pelo
## parâmetro `lit_ratio` do shader de fachada compartilhado.

signal phase_changed(phase: String)
## Emitido quando o relógio cruza a meia-noite (um novo dia de jogo começa).
signal day_changed(day_number: int)

const PHASE_LABELS := {
	"dawn": "Amanhecer", "day": "Dia", "dusk": "Entardecer", "night": "Noite",
}

@export var config: TimeConfig
@export var sun_path: NodePath
@export var environment_path: NodePath
## Alterna o avanço automático (tecla N). Estado de execução, não escala.
@export var auto_advance: bool = true

var _sun: DirectionalLight3D
var _env: Environment
var _hour: float = 9.0
var _day: int = 0
var _phase: String = "day"
var _facade_material: ShaderMaterial
var _pending_day_change: int = 0
## Controlador atmosférico opcional (céu/Sol/Lua/clima). Quando presente, é
## ele quem aplica a parte visual; este nó permanece como dono do relógio.
var _atmosphere: AtmosphereController


func _ready() -> void:
	initialize()


## Resolve referências de cena, aplica a configuração e o horário inicial.
## Idempotente.
func initialize() -> void:
	if config == null:
		config = TimeConfig.default()
	_sun = _resolve(sun_path) as DirectionalLight3D
	var we := _resolve(environment_path) as WorldEnvironment
	if we != null:
		_env = we.environment
	auto_advance = config.auto_advance
	_hour = fposmod(config.start_hour, 24.0)
	_apply()


func _resolve(path: NodePath) -> Node:
	if path.is_empty():
		return null
	return get_node_or_null(path)


## Referências externas (atribuídas pelo CityWorld, que é irmão do Sol).
func bind(sun: DirectionalLight3D, environment: Environment) -> void:
	_sun = sun
	_env = environment
	_apply()


## Liga o controlador atmosférico (céu procedural + clima). A partir daqui a
## aplicação visual do Sol/ambiente é delegada a ele; o relógio continua aqui.
func bind_atmosphere(controller: AtmosphereController) -> void:
	_atmosphere = controller
	_apply()


func _process(delta: float) -> void:
	if not auto_advance:
		return
	if get_tree() != null and get_tree().paused:
		return
	# Limita o passo por frame para não "pular" horas após uma travada ou ao
	# recuperar o foco da janela. Em 60 FPS o passo é ~0,016 s (sem efeito).
	var step := delta
	if config != null:
		step = minf(delta, config.max_frame_step_seconds)
	advance_real_seconds(step)


# ------------------------------------------------------------ Relógio ----

## Avança o relógio por um intervalo real em segundos (sem o limite de frame).
## Determinístico — usado por testes e por restauração de save.
func advance_real_seconds(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_set_hour_internal(_hour + _hours_per_real_second() * seconds)


## Define a hora do dia (0..24) imediatamente.
func set_hour(h: float) -> void:
	_set_hour_internal(h)


func _set_hour_internal(h: float) -> void:
	if h >= 24.0:
		# Cruzou uma ou mais meia-noites: acumula o dia de jogo.
		var crossed := int(floor(h / 24.0))
		_day += crossed
		_pending_day_change += crossed
	_hour = fposmod(h, 24.0)
	_apply()
	# Emite após aplicar, para quem escuta ver o estado já atualizado.
	if _pending_day_change > 0:
		var total := _day
		_pending_day_change = 0
		day_changed.emit(total)


func current_hour() -> float:
	return _hour


func current_day() -> int:
	return _day


## Hora formatada "HH:MM".
func clock_text() -> String:
	return "%02d:%02d" % [int(_hour), int(fmod(_hour * 60.0, 60.0))]


func phase_name() -> String:
	return String(PHASE_LABELS.get(_phase, _phase))


## Horas de jogo que passam por segundo real.
func hours_per_real_second() -> float:
	return _hours_per_real_second()


func day_length_seconds() -> float:
	return config.day_length_real_seconds() if config != null else 2880.0


func _hours_per_real_second() -> float:
	if config == null:
		return 24.0 / 2880.0
	return config.hours_per_real_second()


# ------------------------------------------------------- Persistência ----

## Estado serializável do relógio para um futuro sistema de save.
func to_dict() -> Dictionary:
	return {"hour": _hour, "day": _day}


## Restaura um estado salvo. Ignora entradas ausentes.
func from_dict(state: Dictionary) -> void:
	if state.has("hour"):
		_hour = fposmod(float(state["hour"]), 24.0)
	if state.has("day"):
		_day = int(state["day"])
	_apply()


# -------------------------------------------------------- Iluminação ----

func _apply() -> void:
	# Quando um AtmosphereController está ligado, ELE é o dono da aplicação
	# visual (céu procedural, Sol, Lua, ambiente, nevoeiro, clima). O relógio
	# continua aqui; só delegamos a parte visual para evitar dois sistemas
	# escrevendo no mesmo Sol/Environment.
	if _atmosphere != null:
		_atmosphere.apply_now()
		_set_facade_lit(lerpf(0.85, 0.08, _atmosphere.day_factor()))
		_update_phase()
		return

	# --- Caminho legado (sem controlador): mantido para compatibilidade ---
	# 6h nasce no leste, 12h no zênite, 18h se põe no oeste. Contínuo na
	# virada da meia-noite (a fase da senoide tem período de 24 h).
	var sun_angle := (_hour - 6.0) / 12.0 * PI
	var elevation := sin(sun_angle)
	# `day` 0..1 com transição suave ao amanhecer/entardecer.
	var day := smoothstep(-0.12, 0.32, elevation)
	# Brilho do crepúsculo: pico quando o sol cruza o horizonte.
	var twilight := (1.0 - smoothstep(0.0, 0.30, absf(elevation))) * (1.0 - day * 0.35)

	if _sun != null:
		_sun.rotation = Vector3(-sun_angle, deg_to_rad(-35.0), 0.0)
		_sun.light_energy = lerpf(0.06, 1.05, day)
		var warm := Color(1.0, 0.55, 0.30)
		var noon := Color(1.0, 0.97, 0.92)
		var night := Color(0.38, 0.46, 0.68)
		var color := night.lerp(noon, day)
		color = color.lerp(warm, twilight * 0.65)
		_sun.light_color = color
		# Sombras mais fracas e difusas à noite; nítidas ao meio-dia.
		_sun.shadow_opacity = lerpf(0.35, 0.85, day)
		_sun.shadow_blur = lerpf(1.6, 1.0, day)

	if _env != null:
		var amb_day := Color(0.62, 0.70, 0.82)
		# PISO NOTURNO: a noite precisa ser jogável (referência GTA San Andreas).
		# Um azul-acinzentado "luar" mais claro garante leitura de calçadas,
		# fachadas e do personagem mesmo longe dos postes. O céu NÃO é clareado
		# (é controlado à parte, abaixo) — só o ambiente urbano sobe.
		var amb_night := Color(0.34, 0.40, 0.54)
		var amb_dusk := Color(0.55, 0.42, 0.42)
		var amb := amb_night.lerp(amb_day, day)
		amb = amb.lerp(amb_dusk, twilight * 0.4)
		_env.ambient_light_color = amb
		# Energia: piso noturno alto (0,62) para iluminar o tecido urbano sem
		# depender dos postes; de dia mantém 0,34 (alinhado ao World.tscn).
		_env.ambient_light_energy = lerpf(0.62, 0.34, day)
		# Nevoeiro acompanha a luz do céu (evita "cinza" fixo à noite).
		_env.fog_light_color = amb.lerp(Color(0.70, 0.76, 0.86), day * 0.8)
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			var sky := _env.sky.sky_material as ProceduralSkyMaterial
			var top := Color(0.04, 0.06, 0.16).lerp(Color(0.24, 0.42, 0.68), day)
			var horizon := Color(0.08, 0.11, 0.20).lerp(Color(0.70, 0.76, 0.83), day)
			# Céu alaranjado no crepúsculo.
			var dusk_horizon := Color(0.86, 0.48, 0.30)
			sky.sky_top_color = top
			sky.sky_horizon_color = horizon.lerp(dusk_horizon, twilight * 0.7)
			sky.ground_horizon_color = sky.sky_horizon_color

	# Janelas: apagadas de dia, acesas à noite (iluminação artificial).
	_set_facade_lit(lerpf(0.85, 0.08, day))

	_update_phase()


## Atualiza o rótulo de fase e emite `phase_changed` quando muda.
func _update_phase() -> void:
	var new_phase := "night"
	if _hour >= 5.0 and _hour < 8.0:
		new_phase = "dawn"
	elif _hour >= 8.0 and _hour < 17.0:
		new_phase = "day"
	elif _hour >= 17.0 and _hour < 20.0:
		new_phase = "dusk"
	if new_phase != _phase:
		_phase = new_phase
		phase_changed.emit(_phase)


## Ajusta a emissão das janelas em TODOS os materiais de fachada.
##
## O cenário experimental usa um material de fachada por tom de tinta (as casas
## são geometria mesclada), então percorremos a árvore uma vez e atualizamos
## todos. No mundo antigo havia um único material compartilhado; o resultado é
## o mesmo e continua compatível.
func _set_facade_lit(value: float) -> void:
	if _facade_materials.is_empty():
		_collect_facade_materials()
	for sm in _facade_materials:
		sm.set_shader_parameter("lit_ratio", value)


var _facade_materials: Array[ShaderMaterial] = []


func _collect_facade_materials() -> void:
	_facade_materials.clear()
	if get_tree() == null:
		return
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				if sm.shader != null and String(sm.shader.resource_path).ends_with("facade.gdshader"):
					_facade_materials.append(sm)
		for child in node.get_children():
			stack.append(child)
	if not _facade_materials.is_empty():
		_facade_material = _facade_materials[0]


func _find_facade_material() -> ShaderMaterial:
	_collect_facade_materials()
	return _facade_materials[0] if not _facade_materials.is_empty() else null
