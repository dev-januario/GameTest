extends CanvasLayer
## Interface do jogo.
##
## Camadas:
##  1. Cabeçalho com nome/versão (sempre visível).
##  2. Minimapa circular no canto inferior esquerdo, com GPS.
##  3. Painel de depuração (F1), alternável.
##  4. Mapa completo (tecla M), popup interativo com seleção de destino GPS.

const GameInfo := preload("res://scripts/core/game_info.gd")
const FullMapScript := preload("res://scripts/map/full_map.gd")

@onready var _title: Label = $Root/TopLeft/VBox/Title
@onready var _subtitle: Label = $Root/TopLeft/VBox/Subtitle
@onready var _hint: Label = $Root/Hint
@onready var _debug_panel: PanelContainer = $Root/Debug
@onready var _debug_info: Label = $Root/Debug/VBox/Info
@onready var _minimap: Minimap = $Root/Minimap
@onready var _gps_label: Label = $Root/GpsInfo
@onready var _clock_label: Label = $Root/Clock

var _player: Node = null
var _world: CityWorld = null
var _gps: GpsRouter = null
var _registry: PoiRegistry = null
var _debug_visible: bool = true
var _refresh_accum: float = 0.0
var _map_ready: bool = false
var _full_map: FullMap = null


func _ready() -> void:
	_title.text = GameInfo.DISPLAY_NAME
	_subtitle.text = "protótipo %s · %s" % [GameInfo.VERSION, GameInfo.STAGE]
	_hint.text = "WASD mover · Shift correr · Ctrl agachar/afundar · Alt furtivo · Espaço pular/nadar · M mapa/GPS · F1 debug"
	_debug_panel.visible = _debug_visible
	_gps_label.text = ""
	_build_full_map()
	_attach_world()


## Cria o mapa completo como camada própria, oculta até a tecla M.
func _build_full_map() -> void:
	_full_map = FullMapScript.new()
	_full_map.name = "FullMap"
	add_child(_full_map)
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
	# Mapa completo tem prioridade: enquanto aberto, ele captura o mouse.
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
	if event.is_action_pressed("map_toggle"):
		if _full_map != null:
			_full_map.toggle()
			_set_player_frozen(_full_map.is_open())
		get_viewport().set_input_as_handled()
		return


## Congela a simulação do jogador enquanto o mapa está aberto.
func _set_player_frozen(frozen: bool) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("set_gameplay_frozen"):
		player.call("set_gameplay_frozen", frozen)


## Relógio no topo: mesma fonte de tempo do resto do jogo (DayNightCycle).
func _update_clock() -> void:
	if _clock_label == null:
		return
	if _world != null and _world.day_night != null:
		_clock_label.text = _world.time_of_day_label()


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
	_debug_info.text = "\n".join(lines)
