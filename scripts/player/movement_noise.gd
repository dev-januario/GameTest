extends Node
class_name MovementNoise
## Emite a intensidade de ruído dos passos do personagem.
##
## Não implementa IA de NPCs. Apenas expõe sinais e um nível de ruído atual
## que sistemas futuros (polícia, NPCs) podem consultar. O ruído é emitido em
## eventos discretos (cada passo) e também há um valor contínuo suavizado.

signal noise_emitted(intensity: int, position: Vector3, kind: String)
signal noise_level_changed(level: int)

## Nível contínuo atual (suavizado), útil para HUD/IA.
var level: int = 0

var _config: MovementConfig
var _distance_accumulator: float = 0.0
var _last_kind: String = "walk"
var _last_intensity: int = 0


func setup(config: MovementConfig) -> void:
	_config = config


## Atualiza a cadência dos passos conforme o deslocamento e emite ruído.
## `speed` é a velocidade horizontal atual; `kind` é o tipo de movimento.
func update_steps(delta: float, speed: float, kind: String, world_position: Vector3) -> void:
	if _config == null:
		return
	if speed < 0.05:
		level = move_toward(level, 0, 60.0 * delta)
		noise_level_changed.emit(level)
		return

	var intensity := intensity_for(kind, speed)
	_last_kind = kind
	_last_intensity = intensity

	var stride := maxf(_config.stride_length, 0.2)
	_distance_accumulator += speed * delta
	if _distance_accumulator >= stride:
		_distance_accumulator = fmod(_distance_accumulator, stride)
		noise_emitted.emit(intensity, world_position, kind)

	level = int(round(move_toward(float(level), float(intensity), 200.0 * delta)))
	noise_level_changed.emit(level)


## Emite um ruído pontual (ex.: aterrissagem forte).
func emit_burst(intensity: int, world_position: Vector3, kind: String) -> void:
	_last_intensity = intensity
	_last_kind = kind
	level = maxi(level, intensity)
	noise_emitted.emit(intensity, world_position, kind)
	noise_level_changed.emit(level)


## Intensidade de ruído para um tipo de movimento.
func intensity_for(kind: String, speed: float) -> int:
	if _config == null:
		return 0
	match kind:
		"stealth":
			return _config.noise_stealth
		"crouch":
			return _config.noise_crouch
		"walk":
			return _config.noise_walk
		"fast":
			return _config.noise_fast
		"run":
			return _config.noise_run
		_:
			return _config.noise_walk


func last_intensity() -> int:
	return _last_intensity


func last_kind() -> String:
	return _last_kind