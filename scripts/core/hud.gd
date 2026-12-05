extends CanvasLayer
## Interface do jogo — e ÚNICO responsável pelo estado de entrada da UI.
##
## Camadas:
##  1. Cabeçalho com nome/versão (sempre visível).
##  2. Minimapa circular no canto inferior esquerdo, com GPS.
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
var _full_map: FullMap = null
var _state: int = UiState.GAMEPLAY


func _ready() -> void:
	_title.text = GameInfo.DISPLAY_NAME
	_subtitle.text = "protótipo %s · %s" % [GameInfo.VERSION, GameInfo.STAGE]
	_hint.text = "WASD mover · Shift correr · Ctrl agachar/afundar · Alt furtivo · Espaço pular/nadar · N dia/noite · T clima · L lua · G gráficos · M mapa/GPS · F1 debug"
	_debug_panel.visible = _debug_visible
	_gps_label.text = ""
	_build_full_map()
	_attach_world()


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
		_cycle_moon_phase()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("graphics_cycle"):
		_cycle_graphics()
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


## Avança a fase lunar entre as QUATRO fases principais
## (nova → crescente → cheia → minguante).
func _cycle_moon_phase() -> void:
	if _world == null or _world.atmosphere == null:
		return
	var atmo: AtmosphereController = _world.atmosphere
	atmo.set_manual(true)
	var next := fposmod(atmo.moon_phase() + 0.25, 1.0)
	atmo.set_moon_phase(next)
	_flash_time_notice("Lua: " + CelestialSystem.phase_name(next),
		_world.day_night.current_hour() if _world.day_night else 0.0)


## Cicla a qualidade gráfica (Econômico → Equilibrado → Alto).
func _cycle_graphics() -> void:
	if _world == null or _world.graphics == null:
		return
	var gs: GraphicsSettings = _world.graphics
	gs.cycle_preset()
	_flash_time_notice("Gráficos: " + gs.current_preset_name(),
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
	if not _gps.is_active():
		_gps_label.text = "M — abrir mapa e definir destino"
		return
	var remaining := _gps.remaining_distance(_player.global_position)
	var instruction := _gps.next_instruction(_player.global_position)
	_gps_label.text = "%s\n%s · %.0f m" % [
		String(_gps.route.get("target_name", "")), instruction, remaining]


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
		lines.append("Lua: %s (%.0f%% iluminada)" % [
			atmo.moon_phase_name(),
			atmo.moon_phase_illumination() * 100.0])
		lines.append("Sol %.2f · Lua %.2f · Chuva %.2f" % [
			atmo.sun_energy(), atmo.moon_energy(), atmo.rain_intensity()])
	if _world != null and _world.graphics != null:
		var gs: GraphicsSettings = _world.graphics
		var fps := Engine.get_frames_per_second()
		var cap := "sem limite" if gs.fps_cap <= 0 else "%d" % gs.fps_cap
		lines.append("Gráficos: %s · %d FPS (cap %s)" % [
			gs.current_preset_name(), int(fps), cap])
	_debug_info.text = "\n".join(lines)
