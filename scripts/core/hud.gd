extends CanvasLayer
## Interface do jogo — e ÚNICO responsável pelo estado de entrada da UI.
##
## Camadas:
##  1. Cabeçalho com nome/versão (sempre visível).
##  2. Minimapa retangular e inclinado no canto inferior esquerdo, com GPS.
##  3. Painel de depuração (F1), alternável.
##  4. Mapa completo (tecla M), painel centralizado com seleção de destino GPS.
##
## CONTROLE DE ENTRADA (ponto único):
## A HUD observa os sinais `opened`/`closed` do mapa e aplica o estado de
## entrada correspondente (mouse, congelamento do jogador). O mapa e o jogador
## NÃO alteram o mouse por conta própria — assim nunca há dois scripts
## disputando Input.mouse_mode, e o jogador volta a responder ao fechar.

const GameInfo := preload("res://scripts/core/game_info.gd")
const FullMapScript := preload("res://scripts/map/full_map.gd")

enum UiState { GAMEPLAY, MAP_OPEN }

@onready var _title: Label = $Root/TopLeft/VBox/Title
@onready var _subtitle: Label = $Root/TopLeft/VBox/Subtitle
@onready var _hint: Label = $Root/Hint
@onready var _debug_panel: PanelContainer = $Root/Debug
@onready var _debug_info: Label = $Root/Debug/VBox/Info
@onready var _minimap: Minimap = $Root/Minimap
@onready var _gps_label: Label = $Root/GpsInfo
@onready var _clock_label: Label = $Root/Clock
@onready var _time_notice: Label = $Root/TimeNotice
## Raiz dos widgets de gameplay (escondida enquanto o mapa está aberto).
@onready var _hud_root: Control = $Root

var _player: Node = null
var _world: CityWorld = null
var _gps: GpsRouter = null
var _registry: PoiRegistry = null
var _debug_visible: bool = true
var _refresh_accum: float = 0.0
var _map_ready: bool = false
## Aviso de chegada ao destino ("Você chegou ao seu destino!"), escondido após ARRIVAL_NOTICE_S.
const ARRIVAL_NOTICE_S := 3.0
var _arrival_notice: PanelContainer = null
var _arrival_timer: Timer = null
var _full_map: FullMap = null
var _state: int = UiState.GAMEPLAY


func _ready() -> void:
	_apply_theme()
	_title.text = GameInfo.DISPLAY_NAME
	_subtitle.text = "protótipo %s · %s" % [GameInfo.VERSION, GameInfo.STAGE]
	_hint.text = "WASD mover · Shift correr · Ctrl agachar/afundar · Alt furtivo · Espaço pular/nadar · N dia/noite · T clima · L lua · G gráficos · M mapa/GPS · F1 debug"
	_debug_panel.visible = _debug_visible
	_gps_label.text = ""
	_build_arrival_notice()
	_build_full_map()
	_attach_world()


## Aplica o tema único (`UiTheme`): preto com roxo (navegação), laranja (aviso)
## e azul claro (informação). Nenhuma cor de interface fica na cena.
func _apply_theme() -> void:
	_hud_root.theme = UiTheme.make_theme()
	var top_left := $Root/TopLeft as PanelContainer
	top_left.add_theme_stylebox_override("panel",
		UiTheme.accent_panel(UiTheme.PURPLE, "left", UiTheme.PANEL_OVERLAY))
	_debug_panel.add_theme_stylebox_override("panel",
		UiTheme.accent_panel(UiTheme.SKY, "left", UiTheme.PANEL_OVERLAY))
	_title.add_theme_color_override("font_color", UiTheme.TEXT)
	_subtitle.add_theme_color_override("font_color", UiTheme.SKY)
	($Root/Debug/VBox/Header as Label).add_theme_color_override("font_color", UiTheme.SKY)
	_debug_info.add_theme_color_override("font_color", UiTheme.TEXT)
	_clock_label.add_theme_color_override("font_color", UiTheme.SKY)
	_time_notice.add_theme_color_override("font_color", UiTheme.ORANGE)
	_gps_label.add_theme_color_override("font_color", UiTheme.PURPLE)
	_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	# Textos soltos sobre a cena: contorno preto para ler em qualquer fundo.
	for l in [_gps_label, _clock_label, _hint]:
		l.add_theme_color_override("font_outline_color", UiTheme.BLACK)
		l.add_theme_constant_override("outline_size", 4)


## Aviso "Você chegou ao seu destino!": painel preto com faixa azul, no alto e no centro.
func _build_arrival_notice() -> void:
	_arrival_notice = PanelContainer.new()
	_arrival_notice.name = "ArrivalNotice"
	_arrival_notice.visible = false
	_arrival_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrival_notice.add_theme_stylebox_override("panel",
		UiTheme.accent_panel(UiTheme.SKY, "left", UiTheme.PANEL_OVERLAY, 18.0, 10.0, 4))
	var l := Label.new()
	l.name = "Text"
	l.text = "Você chegou ao seu destino!"
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", UiTheme.TEXT)
	_arrival_notice.add_child(l)
	_arrival_notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_arrival_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_arrival_notice.position.y = 72.0
	_hud_root.add_child(_arrival_notice)
	_arrival_timer = Timer.new()
	_arrival_timer.name = "ArrivalTimer"
	_arrival_timer.one_shot = true
	_arrival_timer.wait_time = ARRIVAL_NOTICE_S
	_arrival_timer.timeout.connect(func() -> void: _arrival_notice.visible = false)
	add_child(_arrival_timer)


## Chegou ao destino: limpa a rota (some dos dois mapas) e mostra o aviso.
## Só com o mapa completo FECHADO — um ponto marcado colado no jogador não some
## na frente dele enquanto o mapa está aberto.
func _check_arrival() -> bool:
	if _gps == null or _player == null or not _gps.is_active():
		return false
	if _full_map != null and _full_map.is_open():
		return false
	if not _gps.has_arrived(_player.global_position):
		return false
	_gps.clear()
	if _minimap != null:
		_minimap.refresh_now()
	if _arrival_notice != null:
		_arrival_notice.visible = true
		_arrival_timer.start(ARRIVAL_NOTICE_S)
	return true


## Cria o mapa completo como camada própria, oculto até a tecla M.
func _build_full_map() -> void:
	_full_map = FullMapScript.new()
	_full_map.name = "FullMap"
	add_child(_full_map)
	_full_map.opened.connect(_on_map_opened)
	_full_map.closed.connect(_on_map_closed)
	_full_map.destination_requested.connect(_on_map_destination)
	_full_map.route_cleared.connect(_on_map_clear_route)


## Conecta o minimapa e o mapa completo ao mundo assim que a cidade estiver pronta.
func _attach_world() -> void:
	_world = get_tree().get_first_node_in_group("city_world") as CityWorld
	if _world == null:
		await get_tree().process_frame
		_world = get_tree().get_first_node_in_group("city_world") as CityWorld
	if _world == null:
		return
	if _world.data == null:
		await _world.city_ready
	_gps = GpsRouter.new()
	_gps.setup(_world.road_graph)
	_registry = _world.poi_registry
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		await get_tree().process_frame
		player = get_tree().get_first_node_in_group("player") as Node3D
	_minimap.setup(_world.data, _registry, _gps, player)
	if _full_map != null:
		_full_map.setup(_world.data, _registry, _gps, player)
	_map_ready = true


func _process(delta: float) -> void:
	_update_clock()
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	_refresh_accum += delta
	if _refresh_accum < 0.1:
		return
	_refresh_accum = 0.0
	_update_debug()
	_update_gps_label()


func _unhandled_input(event: InputEvent) -> void:
	# Mapa completo tem prioridade: enquanto aberto, M/ESC fecham o mapa.
	if _full_map != null and _full_map.is_open():
		if event.is_action_pressed("ui_cancel") and _full_map.handle_cancel():
			# Esc fechou só o cartão do lugar; o mapa continua aberto.
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("map_toggle") or event.is_action_pressed("ui_cancel"):
			_full_map.close()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_debug"):
		_debug_visible = not _debug_visible
		_debug_panel.visible = _debug_visible
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("time_skip"):
		_cycle_time_of_day()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("weather_cycle"):
		_cycle_weather()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("moon_phase_cycle"):
		# SHIFT+L cicla a ESCALA aparente (modo debug da Lua); L cicla a fase.
		if event is InputEventKey and (event as InputEventKey).shift_pressed:
			_cycle_moon_scale()
		else:
			_cycle_moon_phase()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_K:
		# K = mede numericamente a fração iluminada da fase atual.
		_measure_moon_phase()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_J:
		# J = cicla a inclinação do eixo dos chifres.
		_cycle_moon_tilt()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_O:
		# O = simula 10.000 sorteios de escala e loga as frequências.
		_simulate_moon_scales()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_F2:
		# F2 = modo debug de iluminação (toggles + medições no painel F1).
		_toggle_lighting_debug()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_F3:
		# F3 = modo debug do CÉU (força clima/horário/cobertura/vento/camadas).
		var sd := _sky_debug_node()
		if sd != null:
			sd.toggle()
			_flash_time_notice("Céu debug " + ("ON" if sd.enabled else "OFF"),
				_world.day_night.current_hour() if _world != null else 12.0)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and _sky_debug_enabled() and _sky_debug_node().handle_key(
				(event as InputEventKey).keycode):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and _lighting_debug_enabled() \
			and (event as InputEventKey).keycode >= KEY_0 \
			and (event as InputEventKey).keycode <= KEY_9:
		# Dentro do modo debug, 1..9 alternam fontes; 0 restaura tudo.
		var idx := int((event as InputEventKey).keycode) - int(KEY_0)
		var ld := _lighting_debug_node()
		if ld != null:
			ld.toggle_index(idx)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map_toggle"):
		if _full_map != null:
			_full_map.toggle()
		get_viewport().set_input_as_handled()
		return


# ------------------------------------------------ Ciclo de hora (tecla N) ---

## Horários do atalho da tecla N: cada toque avança para o próximo. Serve para
## testar rapidamente as diferentes fases sem esperar o relógio real.
const TIME_SKIP_STOPS := [
	{"hour": 21.0, "label": "Noite"},
	{"hour": 18.4, "label": "Anoitecer"},
	{"hour": 12.0, "label": "Dia"},
	{"hour": 6.6, "label": "Amanhecer"},
]
var _time_skip_index: int = -1


## Salta o relógio para a próxima parada do ciclo. O ciclo dia/noite é a única
## autoridade sobre a iluminação; aqui só chamamos `set_hour`.
func _cycle_time_of_day() -> void:
	if _world == null or _world.day_night == null:
		return
	_time_skip_index = (_time_skip_index + 1) % TIME_SKIP_STOPS.size()
	var stop: Dictionary = TIME_SKIP_STOPS[_time_skip_index]
	_world.day_night.set_hour(float(stop["hour"]))
	_flash_time_notice(String(stop["label"]), float(stop["hour"]))


## Mostra um aviso breve do horário (fade in/out) sob o relógio.
func _flash_time_notice(label: String, hour: float) -> void:
	if _time_notice == null:
		return
	_time_notice.text = "%s  ·  %02d:%02d" % [label, int(hour), int(fmod(hour * 60.0, 60.0))]
	_time_notice.modulate = Color(1, 1, 1, 1)
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(1.1)
	_notice_tween.tween_property(_time_notice, "modulate:a", 0.0, 0.7)

var _notice_tween: Tween


# --------------------------------------------- Clima / fase lunar (T / L) ---

## Avança para o próximo clima da lista do período atual (dia ou noite). Entra
## em modo manual e fixa uma hora coerente com o período para a condição fazer
## sentido (ex.: tempestade noturna fica de noite).
func _cycle_weather() -> void:
	if _world == null or _world.atmosphere == null:
		return
	var atmo: AtmosphereController = _world.atmosphere
	atmo.set_manual(true)
	var night := _world.day_night != null and _world.day_night.current_hour() >= 19.0 \
		or (_world.day_night != null and _world.day_night.current_hour() < 6.0)
	var list := WeatherTypes.night_conditions() if night else WeatherTypes.day_conditions()
	var cur := atmo.current_weather_id()
	var idx := list.find(cur)
	var next := list[(idx + 1) % list.size()] if not list.is_empty() else WeatherTypes.CLEAR
	# Ajusta a hora para o período correto da condição escolhida.
	var is_night_cond := bool(WeatherTypes.get_preset(next)["night_only"])
	if _world.day_night != null:
		if is_night_cond and not night:
			_world.day_night.set_hour(21.5)
		elif not is_night_cond and night:
			_world.day_night.set_hour(12.0)
	atmo.set_weather(next, true)
	_flash_time_notice("Clima: " + WeatherTypes.label_for(next),
		_world.day_night.current_hour() if _world.day_night else 12.0)


## Cicla entre as QUATRO fases principais da Lua
## (nova → crescente → cheia → minguante).
##
## Importante: percorre `CelestialSystem.main_phases()`, NÃO `phase + 0.25`.
## Somar 0,25 gera 0 · 0,25 · 0,50 · 0,75 — e 0,25 NÃO é a crescente de 18%,
## é exatamente meio disco (f = (1−cos(π/2))/2 = 0,50). Era essa a origem do
## "meio disco" observado no modo debug.
func _cycle_moon_phase() -> void:
	if _world == null or _world.atmosphere == null:
		return
	var atmo: AtmosphereController = _world.atmosphere
	atmo.set_manual(true)
	var phases := CelestialSystem.main_phases()
	var cur := atmo.moon_phase()
	# Acha a fase principal mais próxima e avança uma.
	var idx := 0
	var best := 99.0
	for i in phases.size():
		var d := absf(phases[i] - cur)
		d = minf(d, absf(phases[i] - cur + 1.0))
		d = minf(d, absf(phases[i] - cur - 1.0))
		if d < best:
			best = d
			idx = i
	var next := float(phases[(idx + 1) % phases.size()])
	atmo.set_moon_phase(next)
	_flash_time_notice("Lua: " + CelestialSystem.phase_name(next),
		_world.day_night.current_hour() if _world.day_night else 0.0)


## Cicla a escala APARENTE da Lua entre 0,75x · 1,00x · 1,35x (modo debug).
## Shift+L. Volta ao sorteio por noite depois do último valor.
func _cycle_moon_scale() -> void:
	if _world == null or _world.atmosphere == null:
		return
	var atmo: AtmosphereController = _world.atmosphere
	# Percorre a faixa normal e TODAS as escalas grandes, depois volta ao
	# sorteio automático (0).
	#
	# IMPORTANTE: usamos um ÍNDICE próprio, não `moon_scale()`. No estado
	# automático `moon_scale()` devolve a escala SORTEADA da noite (ex.: 2,35),
	# então procurar "a mais próxima" fazia o ciclo pular 0,75 / 1,00 / 1,35
	# e saltar direto para 3,35. Com o índice, o ciclo percorre TODAS as
	# escalas em ordem, uma por vez.
	var options := [0.75, 1.0, 1.35, 2.35, 3.35, 4.35, 5.35, 0.0]
	_moon_scale_cycle_idx = (_moon_scale_cycle_idx + 1) % options.size()
	var next := float(options[_moon_scale_cycle_idx])
	atmo.set_moon_scale(next)
	var label := "automática" if next <= 0.0 else "%.2fx" % next
	_flash_time_notice("Escala da Lua: " + label,
		_world.day_night.current_hour() if _world.day_night else 0.0)


## Índice atual do ciclo Shift+L (próprio, independente da escala sorteada).
var _moon_scale_cycle_idx: int = -1


## Cicla a INCLINAÇÃO do eixo dos chifres: 0° → 15° → ... → 60° → sorteio.
## Tecla J.
func _cycle_moon_tilt() -> void:
	if _world == null or _world.atmosphere == null:
		return
	var atmo: AtmosphereController = _world.atmosphere
	var options := [0.0, 15.0, 30.0, 40.0, 50.0, 60.0, -1.0]
	var cur := atmo.moon_tilt()
	var idx := 0
	var best := 999.0
	for i in options.size():
		var o := float(options[i])
		var d := absf(o - cur) if o >= 0.0 else absf(cur - 40.0)
		if d < best:
			best = d
			idx = i
	var next := float(options[(idx + 1) % options.size()])
	atmo.set_moon_tilt(next)
	var label := "sorteio (30°–50°)" if next < 0.0 else "%.0f°" % next
	_flash_time_notice("Inclinação da Lua: " + label,
		_world.day_night.current_hour() if _world.day_night else 0.0)


## Modo debug (tecla K): mede NUMERICAMENTE a fase inclinada.
##
## Reproduz a geometria do shader em CPU (esfera reconstruída + L com
## inclinação) e mede:
##   • fração iluminada  → ~18% na crescente/minguante, com QUALQUER theta;
##   • ângulo do eixo dos chifres → deve bater com theta.
func _measure_moon_phase() -> void:
	if _world == null or _world.atmosphere == null:
		return
	var atmo: AtmosphereController = _world.atmosphere
	var phase := atmo.moon_phase()
	var side: float = atmo.config.moon_lit_side
	var tilt := atmo.moon_tilt()
	var phi := TAU * phase
	# L idêntico ao shader: L = (lado·sinφ·cosθ, −sinA·sinθ, −cosφ).
	var cosA := -cos(phi)
	var sinA := sqrt(maxf(0.0, 1.0 - cosA * cosA))
	var th := deg_to_rad(tilt)
	var light := Vector3(side * sin(phi) * cos(th), -sinA * sin(th), cosA).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var samples := 10000
	var inside := 0
	var lit := 0
	var sx := 0.0
	var sy := 0.0
	for i in samples:
		var px := rng.randf_range(-1.0, 1.0)
		var py := rng.randf_range(-1.0, 1.0)
		var r2 := px * px + py * py
		if r2 > 1.0:
			continue
		inside += 1
		var n := Vector3(px, py, sqrt(maxf(0.0, 1.0 - r2)))
		var ndl := n.dot(light)
		var t := clampf((ndl + 0.08) / 0.20, 0.0, 1.0)
		var s := t * t * (3.0 - 2.0 * t)
		if s > 0.35:
			lit += 1
			sx += px
			sy += py
	var frac := float(lit) / float(maxi(inside, 1))
	var expected := (1.0 - cos(phi)) * 0.5
	# Ângulo do eixo dos chifres: o eixo é PERPENDICULAR à direção da luz
	# projetada na tela. Medimos o ângulo do eixo em relação à vertical.
	var lxy := Vector2(light.x, light.y)
	var horn_axis_deg := 0.0
	if lxy.length() > 1e-5:
		var perp := Vector2(-lxy.y, lxy.x).normalized()
		horn_axis_deg = rad_to_deg(atan2(perp.x, perp.y))
		horn_axis_deg = absf(horn_axis_deg)
		if horn_axis_deg > 90.0:
			horn_axis_deg = 180.0 - horn_axis_deg
	var light_down := light.y < 0.0
	print("[LUA] fase=%.6f (%s) theta=%.0f° · amostras=%d" % [
		phase, CelestialSystem.phase_name(phase), tilt, inside])
	print("[LUA] iluminado=%.2f%% (esperado %.1f%%) · eixo_chifres=%.1f° (theta=%.0f°) · luz_para_baixo=%s" % [
		frac * 100.0, expected * 100.0, horn_axis_deg, tilt,
		"SIM" if light_down else "NAO"])
	var ok := true
	if expected < 0.05:
		ok = frac < 0.03
	elif expected < 0.35:
		# A fração tem de ficar ~18% em QUALQUER theta. O "luz para baixo" só
		# se aplica quando há inclinação (theta=0 é o eixo vertical legado).
		ok = frac >= 0.15 and frac <= 0.21
		if tilt > 5.0:
			ok = ok and light_down
	else:
		ok = frac > 0.97
	print("[LUA] %s" % ("OK" if ok else "FALHOU — fora da faixa esperada"))
	_flash_time_notice("Lua: %.1f%% iluminada" % (frac * 100.0),
		_world.day_night.current_hour() if _world.day_night else 0.0)


## Simula 10.000 sorteios de escala e compara com a tabela alvo (tecla O).
##
## Serve para provar que a distribuição ponderada está correta: a faixa
## 0,75–1,35 deve ficar em ~55% e cada escala grande no seu peso.
func _simulate_moon_scales() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261206
	var n := 10000
	var normal := 0
	var big := {}
	for entry in CelestialSystem.MOON_BIG_SCALES:
		big[float(entry[0])] = 0
	for i in n:
		var s := CelestialSystem.scale_from_unit(rng.randf())
		if s < 2.0:
			normal += 1
		else:
			if big.has(s):
				big[s] += 1
	print("[LUA-ESCALA] %d sorteios · faixa normal 0.75-1.35 = %.1f%% (alvo 55%%)" % [
		n, 100.0 * float(normal) / float(n)])
	var ok := true
	if absf(100.0 * float(normal) / float(n) - 55.0) > 3.0:
		ok = false
	for entry in CelestialSystem.MOON_BIG_SCALES:
		var s := float(entry[0])
		var want := float(entry[1])
		var got := 100.0 * float(big[s]) / float(n)
		if absf(got - want) > 1.5:
			ok = false
		print("[LUA-ESCALA] %5.2fx = %4.1f%% (alvo %4.1f%%)" % [s, got, want])
	print("[LUA-ESCALA] %s" % ("OK" if ok else "FALHOU — distribuição fora da tabela"))
	_flash_time_notice("Sorteio de escalas: %s" % ("OK" if ok else "FALHOU"),
		_world.day_night.current_hour() if _world.day_night else 0.0)


# ------------------------------------------------ Estado de entrada (único) --

## Aplica um estado de UI de forma centralizada: mouse, congelamento do jogador
## e sincronização de input. Toda transição de mapa passa por aqui.
func _apply_state(state: int) -> void:
	_state = state
	var in_gameplay := state == UiState.GAMEPLAY
	# 0) Widgets de gameplay (minimapa, título, relógio, debug, dica) ficam
	#    OCULTOS enquanto o mapa está aberto: nenhum painel pode sobrepor a
	#    representação geográfica. O mapa completo é um nó IRMÃO (fora de Root),
	#    então continua visível. O minimapa segue processando (só não desenha).
	if _hud_root != null:
		_hud_root.visible = in_gameplay
	# 1) Mouse: capturado no gameplay, visível com UI aberta.
	Input.mouse_mode = (Input.MOUSE_MODE_CAPTURED if in_gameplay
		else Input.MOUSE_MODE_VISIBLE)
	# 2) Jogador: congelado quando a UI está aberta; ao descongelar ele limpa
	#    estados de entrada presos e re-sincroniza a captura do mouse.
	var p := get_tree().get_first_node_in_group("player")
	if p != null and p.has_method("set_gameplay_frozen"):
		p.call("set_gameplay_frozen", not in_gameplay)


func _on_map_opened() -> void:
	_apply_state(UiState.MAP_OPEN)


func _on_map_closed() -> void:
	_apply_state(UiState.GAMEPLAY)


## Compat: mantido para chamadas externas; delega ao estado central.
func _set_player_frozen(frozen: bool) -> void:
	_apply_state(UiState.MAP_OPEN if frozen else UiState.GAMEPLAY)


## Relógio no topo: mesma fonte de tempo do resto do jogo (DayNightCycle).
func _update_clock() -> void:
	if _clock_label == null:
		return
	if _world != null and _world.day_night != null:
		var text := _world.time_of_day_label()
		if _world.atmosphere != null:
			text += "  ·  " + _world.atmosphere.weather_label()
		_clock_label.text = text


## Define a rota até o POI escolhido no mapa completo.
func _on_map_destination(poi: Dictionary) -> void:
	if not _map_ready or _gps == null or _player == null:
		return
	_gps.set_destination(_player.global_position, poi)


func _on_map_clear_route() -> void:
	if _gps != null:
		_gps.clear()


func _update_gps_label() -> void:
	if not _map_ready or _gps == null:
		return
	_check_arrival()
	if not _gps.is_active():
		_gps_label.text = "M — abrir mapa e definir destino"
		return
	# Afastou-se demais da rota: recalcula a partir de onde o jogador está.
	_gps.reroute_if_needed(_player.global_position)
	var remaining := _gps.remaining_distance(_player.global_position)
	var instruction := _gps.next_instruction(_player.global_position)
	var target_line := String(_gps.route.get("target_name", ""))
	var target_sub := String(_gps.route.get("target_subtitle", ""))
	if target_sub != "":
		target_line += " — " + target_sub
	_gps_label.text = "%s\n%s · %.0f m" % [target_line, instruction, remaining]


func _update_debug() -> void:
	if not _debug_visible or _player == null:
		return
	if not _player.has_method("get_debug_info"):
		return
	var d: Dictionary = _player.get_debug_info()
	var posture := "Em pé"
	if float(d.get("crouch", 0.0)) > 0.5:
		posture = "Agachado"
	elif float(d.get("crouch", 0.0)) > 0.01:
		posture = "Transição"
	var traversal := "-"
	if bool(d.get("hanging", false)):
		traversal = "Pendurado — Espaço transpõe · Ctrl/S solta"
	elif bool(d.get("traversing", false)):
		traversal = "Executando (%s)" % str(d.get("traversal_phase", ""))
	elif bool(d.get("traversal_available", false)):
		traversal = "Disponível (%s)" % str(d.get("traversal_kind", ""))
	var chunks := 0
	if _world != null and _world.region_manager != null:
		chunks = _world.region_manager.active_count()
	var lines := PackedStringArray([
		"Velocidade:   %.2f m/s" % float(d.get("speed", 0.0)),
		"Modo:         %s" % str(d.get("mode", "")),
		"Estado:       %s" % str(d.get("state", "")),
		"Resistência:  %.1f / %.1f  (%.0f%%)" % [float(d.get("stamina", 0.0)), float(d.get("stamina_max", 100.0)), float(d.get("stamina_ratio", 0.0)) * 100.0],
		"Condicionamento: %.1f" % float(d.get("conditioning", 0.0)),
		"Postura:      %s" % posture,
		"Furtivo:      %s" % ("Sim" if bool(d.get("stealth", false)) else "Não"),
		"Correndo:     %s" % ("Sim" if bool(d.get("running", false)) else "Não"),
		"Exausto:      %s" % ("Sim" if bool(d.get("exhausted", false)) else "Não"),
		"No chão:      %s" % ("Sim" if bool(d.get("on_floor", false)) else "Não"),
		"Ruído:        %d" % int(d.get("noise", 0)),
		"Transposição: %s" % traversal,
		"Nadando:      %s (água %.2f m)" % [
			"Sim" if bool(d.get("swimming", false)) else "Não",
			float(d.get("water_depth", 0.0))],
		"Chunks ativos: %d" % chunks,
		"Veículos: %d · Pedestres: %d" % [_world.vehicle_count() if _world else 0,
			_world.pedestrian_count() if _world else 0],
		"Horário: %s" % (_world.time_of_day_label() if _world else ""),
	])
	if _world != null and _world.atmosphere != null:
		var atmo: AtmosphereController = _world.atmosphere
		lines.append("Clima: %s" % atmo.weather_label())
		lines.append("Lua: %s (%.0f%% iluminada · %.2fx)" % [
			atmo.moon_phase_name(),
			atmo.moon_phase_illumination() * 100.0,
			atmo.moon_scale()])
		lines.append("Sol %.2f · Lua %.2f · Chuva %.2f" % [
			atmo.sun_energy(), atmo.moon_energy(), atmo.rain_intensity()])
	if _world != null and _world.graphics != null:
		var gs: GraphicsSettings = _world.graphics
		var fps := Engine.get_frames_per_second()
		var cap := "sem limite" if gs.fps_cap <= 0 else "%d" % gs.fps_cap
		lines.append("Gráficos: %s · %d FPS (cap %s)" % [
			gs.current_preset_name(), int(fps), cap])
	# Modo debug de iluminação (F2): fontes, sombras e luminância do chão.
	var ld := _lighting_debug_node()
	if ld != null and ld.enabled:
		for line in ld.hud_lines():
			lines.append(line)
	# Modo debug do céu (F3): clima/horário/cobertura/vento/camadas forçados.
	var sd := _sky_debug_node()
	if sd != null and sd.enabled:
		for line in sd.hud_lines():
			lines.append(line)
	_debug_info.text = "\n".join(lines)


## Nó de debug do céu do mundo atual (ou null).
func _sky_debug_node() -> SkyDebug:
	if _world is ScenarioWorld:
		return (_world as ScenarioWorld).sky_debug
	return null


func _sky_debug_enabled() -> bool:
	var sd := _sky_debug_node()
	return sd != null and sd.enabled


## Nó de debug de iluminação do mundo atual (ou null).
func _lighting_debug_node() -> LightingDebug:
	if _world is ScenarioWorld:
		return (_world as ScenarioWorld).lighting_debug
	return null


func _lighting_debug_enabled() -> bool:
	var ld := _lighting_debug_node()
	return ld != null and ld.enabled


## Liga/desliga o modo debug de iluminação (F2) e o mostra no painel F1.
func _toggle_lighting_debug() -> void:
	var ld := _lighting_debug_node()
	if ld == null:
		return
	ld.enabled = not ld.enabled
	if ld.enabled:
		ld.restore_all()
		_debug_visible = true
		_debug_panel.visible = true
