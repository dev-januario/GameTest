extends Node
class_name WeatherSystem
## Máquina de estados do clima com TRANSIÇÕES GRADUAIS.
##
## O clima nunca troca de forma abrupta: cada mudança interpola suavemente todos
## os parâmetros (cobertura, densidade, chuva, neblina, tempestade, vento,
## molhagem) entre a condição atual e a nova, ao longo de
## `AtmosphereConfig.weather_transition_seconds`.
##
## No modo AUTOMÁTICO escolhe a próxima condição respeitando o período (dia/noite)
## e favorecendo sequências naturais (limpo → parcialmente nublado → nublado →
## chuva → tempestade → chuva → limpo). No modo MANUAL o controlador chama
## `set_weather()` diretamente.

signal weather_changed(id: String, label: String)

var config: AtmosphereConfig

var current_id: String = WeatherTypes.CLEAR
var target_id: String = WeatherTypes.CLEAR

## Parâmetros interpolados atuais (o que o controlador consome a cada frame).
var params: Dictionary = {}

var _from: Dictionary = {}
var _to: Dictionary = {}
var _transition: float = 1.0   # 0..1 (1 = transição concluída)
var _transition_len: float = 24.0
var _hold_timer: float = 0.0
var _auto: bool = true
var _rng := RandomNumberGenerator.new()


func setup(cfg: AtmosphereConfig, start_id: String = "") -> void:
	config = cfg if cfg != null else AtmosphereConfig.default()
	_transition_len = maxf(0.1, config.weather_transition_seconds)
	_rng.randomize()
	_auto = config.weather_auto
	var start := start_id if start_id != "" else WeatherTypes.CLEAR
	current_id = start
	target_id = start
	params = WeatherTypes.get_preset(start).duplicate()
	_from = params.duplicate()
	_to = params.duplicate()
	_transition = 1.0
	_hold_timer = _rng.randf_range(config.weather_auto_min_seconds,
		config.weather_auto_max_seconds)
	set_process(true)


## Define o clima-alvo. `immediate` salta a transição (usado em testes/manual).
func set_weather(id: String, immediate: bool = false) -> void:
	if not WeatherTypes.presets().has(id):
		return
	var preset := WeatherTypes.get_preset(id)
	if immediate or _transition >= 1.0 and target_id == id:
		current_id = id
		target_id = id
		params = preset.duplicate()
		_from = params.duplicate()
		_to = params.duplicate()
		_transition = 1.0
		weather_changed.emit(id, String(preset["label"]))
		return
	# Inicia transição a partir do estado ATUAL interpolado (sem saltos).
	_from = params.duplicate()
	_to = preset.duplicate()
	target_id = id
	_transition = 0.0
	weather_changed.emit(id, String(preset["label"]))


func set_auto(enabled: bool) -> void:
	_auto = enabled


func is_auto() -> bool:
	return _auto


## Avança a máquina. `night` indica o período atual (para o seletor automático).
## Retorna os parâmetros interpolados atuais.
func tick(delta: float, night: bool) -> Dictionary:
	# 1) Progresso da transição corrente.
	if _transition < 1.0:
		_transition = minf(1.0, _transition + delta / _transition_len)
		params = _lerp_params(_from, _to, smoothstep(0.0, 1.0, _transition))
		if _transition >= 1.0:
			current_id = target_id
			params = _to.duplicate()
	# 2) Temporizador de permanência + escolha automática.
	if _transition >= 1.0:
		_hold_timer -= delta
		if _auto and _hold_timer <= 0.0:
			_hold_timer = _rng.randf_range(config.weather_auto_min_seconds,
				config.weather_auto_max_seconds)
			set_weather(_pick_next(night), false)
	return params


func _lerp_params(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key in b.keys():
		var vb = b[key]
		if vb is String or vb is bool:
			out[key] = vb
		else:
			out[key] = lerpf(float(a.get(key, vb)), float(vb), t)
	return out


## Escolhe uma próxima condição plausível, respeitando dia/noite.
##
## Distribuição inspirada em GTA San Andreas / GTA IV: a maior parte do tempo é
## CÉU ABERTO (sol/estrelas), nublado é ocasional e tempestade é rara. Isso
## evita a sensação de "muitos cenários de clima" e de céu sempre carregado.
func _pick_next(night: bool) -> String:
	var pool: Array[String] = WeatherTypes.night_conditions() if night \
		else WeatherTypes.day_conditions()
	# Peso base por condição (probabilidade relativa de ser escolhida).
	var base_weight := {}
	if night:
		base_weight = {
			WeatherTypes.NIGHT_CLEAR: 5.0,
			WeatherTypes.NIGHT_PARTLY_CLOUDY: 3.0,
			WeatherTypes.NIGHT_OVERCAST: 1.2,
			WeatherTypes.NIGHT_FOG: 0.8,
			WeatherTypes.NIGHT_RAIN: 1.0,
			WeatherTypes.NIGHT_STORM: 0.35,
		}
	else:
		base_weight = {
			WeatherTypes.CLEAR: 5.0,
			WeatherTypes.PARTLY_CLOUDY: 3.0,
			WeatherTypes.OVERCAST: 1.2,
			WeatherTypes.FOG: 0.5,
			WeatherTypes.RAIN: 1.0,
			WeatherTypes.STORM: 0.3,
		}
	var weights: Dictionary = {}
	for id in pool:
		var w := float(base_weight.get(id, 1.0))
		var cov := float(WeatherTypes.get_preset(id)["cloud_coverage"])
		var cur_cov := float(params.get("cloud_coverage", 0.1))
		# Favorece condições com cobertura próxima da atual (transições naturais,
		# sem saltos de céu limpo para tempestade de um frame para outro).
		w *= 1.0 / (0.55 + absf(cov - cur_cov) * 2.5)
		weights[id] = w
	# Sorteio ponderado.
	var total := 0.0
	for id in weights.keys():
		total += float(weights[id])
	var r := _rng.randf() * total
	for id in weights.keys():
		r -= float(weights[id])
		if r <= 0.0:
			return String(id)
	return pool[0] if not pool.is_empty() else WeatherTypes.CLEAR


func current_label() -> String:
	return String(params.get("label", WeatherTypes.label_for(target_id)))


func target_label() -> String:
	return WeatherTypes.label_for(target_id)


## Utilidades para o HUD/testes.
func rain_intensity() -> float:
	return float(params.get("rain", 0.0))


func fog_intensity() -> float:
	return float(params.get("fog", 0.0))