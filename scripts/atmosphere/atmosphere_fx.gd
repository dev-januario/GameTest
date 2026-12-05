extends Node3D
class_name AtmosphereFX
## Efeitos visuais do clima: chuva em partículas, relâmpagos e trovões.
##
## • CHUVA — `CPUParticles3D` (funciona no renderer Compatibility sem compute),
##   emissor em caixa que acompanha a câmera; a quantidade visível e a velocidade
##   acompanham a intensidade interpolada do clima.
## • RELÂMPAGO — flashes com posição/intensidade/duração variáveis e intervalos
##   aleatórios; devolve um valor 0..1 (decaindo) que o controlador injeta no
##   shader do céu e na iluminação ambiente.
## • TROVÃO — estouro de ruído sintetizado com atraso coerente com a "distância"
##   do relâmpago. Silencioso em modo headless (sem dispositivo de áudio).
##
## Nada aqui depende do jogador além da posição da câmera para centralizar a
## chuva; a lógica de clima vem do `AtmosphereController`.

## Máximo de relâmpagos por segundo em tempestade plena.
var lightning_rate: float = 0.0
## Multiplicador de intensidade do clarão (do clima).
var flash_strength: float = 1.0
## Duração do clarão em segundos.
var flash_seconds: float = 0.22

## Flash atual (0..1), consumido pelo controlador a cada frame.
var flash: float = 0.0
## Cor/energia de um relâmpago no momento (para a luz de raio).
var last_strike_dir: Vector3 = Vector3.UP

var _rain: CPUParticles3D
var _rain_quad: QuadMesh
var _rain_mat: StandardMaterial3D
var _rain_intensity: float = 0.0
var _flash_decay: float = 0.0
var _next_strike: float = 2.0
var _rng := RandomNumberGenerator.new()

var _thunder_player: AudioStreamPlayer
var _thunder_playback: AudioStreamGeneratorPlayback
var _thunder_stream: AudioStreamGenerator
var _thunder_timer: float = 0.0
var _thunder_pending: bool = false
var _thunder_volume: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_build_rain()
	_build_thunder()
	set_process(true)


func _build_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.emitting = false
	_rain.amount = 700
	_rain.lifetime = 1.3
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(24.0, 12.0, 24.0)
	_rain.direction = Vector3(0.0, -1.0, 0.0)
	_rain.spread = 4.0
	_rain.gravity = Vector3(0.0, -9.8, 0.0)
	_rain.initial_velocity_min = 18.0
	_rain.initial_velocity_max = 26.0
	_rain.scale_amount_min = 0.7
	_rain.scale_amount_max = 1.2
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Gota: quad fino e alto, sempre voltado à câmera (billboard).
	_rain_quad = QuadMesh.new()
	_rain_quad.size = Vector2(0.07, 0.85)
	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_rain_mat.albedo_color = Color(0.80, 0.87, 0.98, 0.55)
	_rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rain_mat.no_depth_test = false
	_rain_quad.material = _rain_mat
	_rain.mesh = _rain_quad

	add_child(_rain)


func _build_thunder() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_thunder_stream = AudioStreamGenerator.new()
	_thunder_stream.mix_rate = 22050.0
	_thunder_stream.buffer_length = 1.5
	_thunder_player = AudioStreamPlayer.new()
	_thunder_player.name = "Thunder"
	_thunder_player.stream = _thunder_stream
	_thunder_player.volume_db = -6.0
	add_child(_thunder_player)


## Configura a chuva conforme intensidade (0..1) e posição da câmera.
func set_rain(intensity: float, cam_pos: Vector3) -> void:
	_rain_intensity = clampf(intensity, 0.0, 1.0)
	if _rain == null:
		return
	_rain.emitting = _rain_intensity > 0.02
	# Centraliza o volume de chuva sobre a câmera, com o topo ~8 m acima.
	_rain.global_position = Vector3(cam_pos.x, cam_pos.y + 8.0, cam_pos.z)
	# Intensidade → densidade (amount) e opacidade das gotas.
	_rain.amount = int(lerpf(120.0, 900.0, _rain_intensity))
	_rain.initial_velocity_min = lerpf(14.0, 22.0, _rain_intensity)
	_rain.initial_velocity_max = lerpf(20.0, 34.0, _rain_intensity)
	if _rain_mat != null:
		var a := lerpf(0.32, 0.70, _rain_intensity)
		_rain_mat.albedo_color = Color(0.80, 0.87, 0.98, a)


## Atualiza relâmpagos. Devolve o valor de flash atual (0..1).
func tick_lightning(delta: float, enabled: bool) -> float:
	# Decaimento do flash corrente.
	if _flash_decay > 0.0:
		_flash_decay -= delta
		flash = maxf(0.0, _flash_decay / maxf(0.001, flash_seconds)) * flash_strength
	else:
		flash = 0.0

	# Disparo de novos relâmpagos conforme a taxa.
	if enabled and lightning_rate > 0.0:
		_next_strike -= delta
		if _next_strike <= 0.0:
			_trigger_strike()
			# Intervalo aleatório (rajadas ocasionais, sem repetição robótica).
			var mean := 1.0 / maxf(0.001, lightning_rate)
			_next_strike = _rng.randf_range(mean * 0.5, mean * 1.8)

	# Trovão: preenche o buffer quando há um pendente.
	_tick_thunder(delta)
	return flash


func _trigger_strike() -> void:
	_flash_decay = flash_seconds * _rng.randf_range(0.7, 1.3)
	flash_strength = clampf(_rng.randf_range(0.6, 1.0), 0.0, 1.0)
	# Direção aparente do raio (usada para um leve realce direcional).
	last_strike_dir = Vector3(_rng.randf_range(-1.0, 1.0), 0.6,
		_rng.randf_range(-1.0, 1.0)).normalized()
	# Trovão com atraso proporcional à "distância" aparente.
	_thunder_pending = true
	_thunder_timer = _rng.randf_range(0.25, 2.4)
	_thunder_volume = _rng.randf_range(0.4, 1.0)


func _tick_thunder(delta: float) -> void:
	if _thunder_pending:
		_thunder_timer -= delta
		if _thunder_timer <= 0.0:
			_thunder_pending = false
			_play_thunder(_thunder_volume)
	if _thunder_player == null:
		return
	# Enquanto o player toca, reabastece o buffer com ruído decrescente.
	if _thunder_player.playing:
		var playback := _thunder_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if playback != null:
			var frames := playback.get_frames_available()
			if frames > 0:
				var buf := PackedVector2Array()
				buf.resize(frames)
				for i in frames:
					var n := _rng.randf_range(-1.0, 1.0)
					buf[i] = Vector2(n, n) * 0.18
				playback.push_buffer(buf)


func _play_thunder(volume: float) -> void:
	if _thunder_player == null:
		return
	_thunder_player.volume_db = lerpf(-18.0, -4.0, volume)
	_thunder_player.pitch_scale = _rng.randf_range(0.7, 1.1)
	_thunder_player.play()


## Estado para testes/telemetria.
func is_raining() -> bool:
	return _rain != null and _rain.emitting