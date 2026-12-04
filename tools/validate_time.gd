extends SceneTree
## Validação da escala de tempo e do ciclo dia/noite.
##
## Uso:
##   godot --headless --path . --script tools/validate_time.gd
##
## Verifica a conversão atual (2 s reais = 1 min de jogo; dia = 48 min reais),
## a continuidade sem FPS, a pausa, a iluminação e a persistência do relógio.

const MAIN_SCENE := "res://scenes/main/Main.tscn"
const EPS := 0.0005

var _failures: int = 0
var _checks: int = 0
var _city: CityWorld
var _dn: DayNightCycle


func _initialize() -> void:
	print("== Validação da escala de tempo ==")

	# --- Unidade isolada: só o relógio e a configuração -------------------
	var config := load("res://resources/time_config.tres") as TimeConfig
	_check(config != null, "TimeConfig carregado de resources/time_config.tres")
	if config == null:
		_finish()
		return
	_check(is_equal_approx(config.real_seconds_per_game_minute, 2.0),
		"Config: 2 s reais por minuto de jogo")
	_check(is_equal_approx(config.hours_per_real_second(), 1.0 / 120.0),
		"Config: %.5f h de jogo por segundo real" % config.hours_per_real_second())
	_check(is_equal_approx(config.day_length_real_seconds(), 2880.0),
		"Config: dia completo = 2.880 s reais (48 min)")

	var dn := DayNightCycle.new()
	dn.config = config
	dn.auto_advance = false
	root.add_child(dn)
	await process_frame
	dn.set_hour(0.0)

	# 1) 2 s reais => 1 minuto de jogo.
	dn.advance_real_seconds(2.0)
	_check(absf(dn.current_hour() - (1.0 / 60.0)) < EPS,
		"1. Após 2 s reais avançou 1 min (%.5f h)" % dn.current_hour())

	# 2) 12 s reais => 6 minutos de jogo.
	dn.set_hour(0.0)
	dn.advance_real_seconds(12.0)
	_check(absf(dn.current_hour() - 0.1) < EPS,
		"2. Após 12 s reais avançou 6 min (%.4f h)" % dn.current_hour())

	# 3) 120 s reais => 1 hora de jogo.
	dn.set_hour(0.0)
	dn.advance_real_seconds(120.0)
	_check(absf(dn.current_hour() - 1.0) < EPS,
		"3. Após 2 min reais avançou 1 h (%.4f h)" % dn.current_hour())

	# 4) Ciclo completo = 48 min reais (24 h de jogo).
	dn.set_hour(0.0)
	dn.advance_real_seconds(config.day_length_real_seconds())
	_check(absf(dn.current_hour()) < EPS,
		"4. Após 48 min reais o dia fechou em 24 h (hora=%.5f)" % dn.current_hour())

	# Continuidade: passos pequenos e grandes somam o mesmo.
	dn.set_hour(6.0)
	for i in 600:
		dn.advance_real_seconds(0.05)
	var small := dn.current_hour()
	dn.set_hour(6.0)
	dn.advance_real_seconds(30.0)
	_check(absf(small - dn.current_hour()) < 0.001,
		"5. Passos pequenos e um passo grande chegam ao mesmo horário")

	# 7) Independência de FPS: _process com deltas variados.
	dn.set_hour(0.0)
	for i in 120:
		dn._process(0.0166667)
	var at_60fps := dn.current_hour()
	dn.set_hour(0.0)
	for i in 30:
		dn._process(0.0666667)
	var at_15fps := dn.current_hour()
	_check(absf(at_60fps - at_15fps) < 0.001,
		"7. FPS não altera o resultado (60 FPS %.5f ≈ 15 FPS %.5f)"
		% [at_60fps, at_15fps])

	# 6) Pausa congela o relógio.
	dn.set_hour(12.0)
	dn.auto_advance = true
	paused = true
	var before := dn.current_hour()
	dn._process(1.0)
	var during := dn.current_hour()
	paused = false
	dn._process(1.0)
	var after := dn.current_hour()
	_check(is_equal_approx(before, during) and after > during,
		"6. Pausa interrompe o relógio e ele retoma depois")

	# Robustez: um frame gigante não salta horas (limite por frame).
	dn.set_hour(12.0)
	dn._process(600.0)
	_check(dn.current_hour() - 12.0 <= config.max_frame_step_seconds / 120.0 + EPS,
		"8. Frame longo é limitado (sem salto de horas)")

	# Persistência: ida e volta por dicionário.
	dn.set_hour(18.5)
	var state := dn.to_dict()
	dn.set_hour(0.0)
	dn.from_dict(state)
	_check(absf(dn.current_hour() - 18.5) < EPS,
		"9. Horário salvo e restaurado (%.2f h)" % dn.current_hour())

	dn.queue_free()
	await process_frame

	# --- Integração com o mundo (Sol, ambiente, HUD) ----------------------
	var main: Node = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	_city = main.get_node_or_null("World/CityWorld") as CityWorld
	var guard := 0
	while (_city == null or _city.data == null or _city.day_night == null) and guard < 900:
		await process_frame
		guard += 1
	_check(_city != null and _city.day_night != null, "Ciclo instanciado no mundo")
	if _city == null or _city.day_night == null:
		_finish()
		return
	_dn = _city.day_night
	_dn.auto_advance = false

	_check(_dn.config != null and is_equal_approx(
		_dn.config.real_seconds_per_game_minute, 2.0),
		"10. Mundo usa a mesma TimeConfig central")

	var sun := _city.get_node_or_null("../Sun") as DirectionalLight3D
	_check(sun != null, "11. Sol encontrado")
	_dn.set_hour(12.0)
	var noon := sun.light_energy if sun != null else 0.0
	var noon_color := sun.light_color if sun != null else Color.BLACK
	_dn.set_hour(0.0)
	var midnight := sun.light_energy if sun != null else 0.0
	var midnight_color := sun.light_color if sun != null else Color.BLACK
	_check(noon > midnight * 3.0,
		"12. Sol mais forte ao meio-dia (%.2f) que à meia-noite (%.2f)"
		% [noon, midnight])
	_check(noon_color.r >= noon_color.b and midnight_color.b >= midnight_color.r,
		"13. Cor da luz muda do dia (quente) para a noite (azulada)")

	var env := _city.get_node_or_null("../WorldEnvironment") as WorldEnvironment
	var env_ok := env != null and env.environment != null
	if env_ok:
		# A energia ambiente é um PISO noturno (noite jogável) e o sol cobre o
		# dia — então o ambiente pode ser >= de dia. O que importa é que a COR
		# do ambiente mude entre dia e noite (azul-luar à noite).
		_dn.set_hour(12.0)
		var day_amb_col := env.environment.ambient_light_color
		_dn.set_hour(0.0)
		var night_amb_col := env.environment.ambient_light_color
		_check(night_amb_col.b > night_amb_col.r and day_amb_col != night_amb_col,
			"14. Ambiente acompanha o horário (cor muda dia→noite)")

	var hud := main.get_node_or_null("HUD")
	var clock := hud.get_node_or_null("Root/Clock") as Label if hud != null else null
	_check(clock != null, "15. HUD possui relógio de horário")
	if clock != null:
		_dn.set_hour(13.25)
		await process_frame
		await process_frame
		_check(clock.text.begins_with("13:15"),
			"HUD exibe horário correto (%s)" % clock.text)

	# A hora avança sozinha no mundo real (via _process).
	_dn.auto_advance = true
	var h0 := _dn.current_hour()
	for i in 20:
		await process_frame
	_check(_dn.current_hour() > h0, "16. Hora avança automaticamente no mundo")

	_finish()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


func _finish() -> void:
	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)
