extends Node
class_name DayNightCycle
## Ciclo dia/noite com iluminação econômica.
##
## Não usa luzes pontuais: muda a cor/energia do sol, do céu e do ambiente. A
## emissão das janelas é controlada pelo parâmetro `lit_ratio` do shader de
## fachada compartilhado. Custo praticamente zero no renderer Compatibility.
##
## Duração padrão: 8 minutos para um dia completo. Tecla N pausa/acelera.

signal phase_changed(phase: String)

const PHASE_LABELS := {
	"dawn": "Amanhecer", "day": "Dia", "dusk": "Entardecer", "night": "Noite",
}

@export var sun_path: NodePath
@export var environment_path: NodePath
## Segundos reais para um dia completo (24 h de jogo).
@export var day_length_seconds: float = 480.0
@export var start_hour: float = 9.0
@export var auto_advance: bool = true

var _sun: DirectionalLight3D
var _env: Environment
var _hour: float = 9.0
var _phase: String = "day"
var _facade_material: ShaderMaterial


func _ready() -> void:
	initialize()


## Resolve as referências de cena e aplica a hora atual. Idempotente.
func initialize() -> void:
	# Aceita tanto caminho absoluto (a partir da raiz da cena) quanto relativo
	# ao pai — o Sol é IRMÃO do CityWorld, não filho.
	_sun = _resolve(sun_path) as DirectionalLight3D
	var we := _resolve(environment_path) as WorldEnvironment
	if we != null:
		_env = we.environment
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


func _process(delta: float) -> void:
	if not auto_advance:
		return
	var hours_per_second := 24.0 / maxf(1.0, day_length_seconds)
	_hour = fmod(_hour + hours_per_second * delta, 24.0)
	_apply()


## Define a hora do dia (0..24) imediatamente.
func set_hour(h: float) -> void:
	_hour = fmod(h, 24.0)
	_apply()


func current_hour() -> float:
	return _hour


func phase_name() -> String:
	return String(PHASE_LABELS.get(_phase, _phase))


func _apply() -> void:
	# 6h nasce no leste, 12h no zênite, 18h se põe no oeste.
	var sun_angle := (_hour - 6.0) / 12.0 * PI
	var elevation := sin(sun_angle)
	var day := clampf(elevation * 1.6 + 0.15, 0.0, 1.0)
	var dusk := clampf(1.0 - absf(elevation) * 4.0, 0.0, 1.0) * day

	if _sun != null:
		_sun.rotation = Vector3(-sun_angle, deg_to_rad(-35.0), 0.0)
		_sun.light_energy = lerpf(0.10, 1.05, day)
		var warm := Color(1.0, 0.62, 0.36)
		var noon := Color(1.0, 0.97, 0.92)
		var night := Color(0.42, 0.50, 0.72)
		_sun.light_color = noon.lerp(warm, dusk).lerp(night, 1.0 - day)

	if _env != null:
		var amb_day := Color(0.62, 0.70, 0.82)
		var amb_night := Color(0.16, 0.20, 0.34)
		_env.ambient_light_color = amb_night.lerp(amb_day, day)
		_env.ambient_light_energy = lerpf(0.22, 0.46, day)
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			var sky := _env.sky.sky_material as ProceduralSkyMaterial
			sky.sky_top_color = Color(0.05, 0.08, 0.18).lerp(
				Color(0.24, 0.42, 0.68), day)
			sky.sky_horizon_color = Color(0.10, 0.13, 0.22).lerp(
				Color(0.70, 0.76, 0.83), day)

	# Janelas: quase apagadas de dia, acesas à noite.
	_set_facade_lit(lerpf(0.85, 0.10, day))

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


## Ajusta a emissão das janelas no material de fachada compartilhado.
func _set_facade_lit(value: float) -> void:
	if _facade_material == null:
		_facade_material = _find_facade_material()
	if _facade_material != null:
		_facade_material.set_shader_parameter("lit_ratio", value)


func _find_facade_material() -> ShaderMaterial:
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				if sm.shader != null and String(sm.shader.resource_path).ends_with("facade.gdshader"):
					return sm
		for child in node.get_children():
			stack.append(child)
	return null