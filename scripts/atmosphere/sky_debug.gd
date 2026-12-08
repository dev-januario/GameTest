extends Node
class_name SkyDebug
## MODO DEBUG DO CÉU — força clima, horário, cobertura, vento e camadas.
##
## Requisito de validação: poder forçar cada variável do céu e ligar/desligar
## cada camada de nuvem, para inspecionar o resultado sem depender do clima
## automático.
##
## Teclas (F3 abre/fecha; dentro do modo):
##   F3   liga/desliga o modo
##   [ ]  horário −0.5 h / +0.5 h
##   , .  cobertura −0.05 / +0.05  (sobrepõe o clima)
##   ; '  vento −0.25 / +0.25
##   /    alterna camadas: 2 → 1 → 0 → 2
##   \    alterna amostras de luz: 0 → 1 → 2 → 0
##   0    limpa os overrides (volta ao clima normal)
##
## O painel mostra o estado atual. Todas as ações escrevem via
## `AtmosphereController` — nada aqui desenha no céu diretamente.

var enabled: bool = false

var _atmo: AtmosphereController
var _dn: DayNightCycle

## Overrides (usados só enquanto o modo está ligado).
var _hour_override: float = -1.0
var _cov_override: float = -1.0
var _wind_override: float = -1.0
var _layers: float = 2.0
var _light_samples: float = 1.0


func setup(atmo: AtmosphereController, dn: DayNightCycle) -> void:
	_atmo = atmo
	_dn = dn
	set_process(false)


func toggle() -> void:
	enabled = not enabled
	set_process(enabled)
	if not enabled:
		clear_overrides()


## Volta ao comportamento normal do clima (sem overrides).
func clear_overrides() -> void:
	_hour_override = -1.0
	_cov_override = -1.0
	_wind_override = -1.0
	if _atmo != null:
		_atmo.clear_cloud_override()
		_atmo.set_wind_override(-1.0)
		if _atmo.config != null:
			_atmo.set_cloud_quality(_layers, _light_samples)


## Trata uma tecla. Devolve `true` se consumiu o evento.
func handle_key(keycode: int) -> bool:
	if not enabled:
		return false
	match keycode:
		KEY_BRACKETLEFT:
			_step_hour(-0.5)
		KEY_BRACKETRIGHT:
			_step_hour(0.5)
		KEY_COMMA:
			_step_cov(-0.05)
		KEY_PERIOD:
			_step_cov(0.05)
		KEY_SEMICOLON:
			_step_wind(-0.25)
		KEY_APOSTROPHE:
			_step_wind(0.25)
		KEY_SLASH:
			_layers = 0.0 if _layers < 0.5 else (_layers - 1.0)
			_atmo.set_cloud_quality(_layers, _light_samples)
		KEY_BACKSLASH:
			_light_samples = fmod(_light_samples + 1.0, 3.0)
			_atmo.set_cloud_quality(_layers, _light_samples)
		KEY_0:
			clear_overrides()
		_:
			return false
	return true


func _step_hour(d: float) -> void:
	var base: float = _hour_override if _hour_override >= 0.0 else _dn.current_hour()
	_hour_override = fmod(base + d + 24.0, 24.0)
	_dn.set_hour(_hour_override)


func _step_cov(d: float) -> void:
	var base := _cov_override if _cov_override >= 0.0 else 0.5
	_cov_override = clampf(base + d, 0.0, 1.0)
	# Reaproveita o override de calibração já existente no controlador: ele
	# sobrescreve cobertura/densidade/morfologia sem criar climas novos.
	_atmo.set_cloud_override(_cov_override, 0.7, 2.0)


func _step_wind(d: float) -> void:
	var base := _wind_override if _wind_override >= 0.0 else 1.0
	_wind_override = clampf(base + d, 0.0, 6.0)
	_atmo.set_wind_override(_wind_override)


## Linhas para o HUD de debug.
func hud_lines() -> Array:
	if not enabled:
		return []
	var hour: float = _dn.current_hour() if _dn != null else 0.0
	var cov_txt := ("%.2f" % _cov_override) if _cov_override >= 0.0 else "clima"
	var wind_txt := ("%.2fx" % _wind_override) if _wind_override >= 0.0 else "clima"
	return [
		"CÉU DEBUG (F3)",
		"hora: %.2f   cobertura: %s" % [hour, cov_txt],
		"vento: %s   camadas: %d   luz: %d" % [
			wind_txt, int(_layers), int(_light_samples)],
		"oclusão Sol: %.2f" % (_atmo.sun_occlusion() if _atmo != null else 0.0),
		"[/]hora  [,.]cov  [;']vento  [/]cam  [\\]luz  0=limpar",
	]