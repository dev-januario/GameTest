extends CanvasLayer
## Interface do protótipo.
##
## Duas partes:
##  1. Cabeçalho com nome/versão (sempre visível).
##  2. Painel de depuração com dados técnicos de movimentação, alternável
##     com F1. É ferramenta de teste, não a HUD definitiva do jogo.

const GameInfo := preload("res://scripts/core/game_info.gd")

@onready var _title: Label = $Root/TopLeft/VBox/Title
@onready var _subtitle: Label = $Root/TopLeft/VBox/Subtitle
@onready var _hint: Label = $Root/Hint
@onready var _debug_panel: PanelContainer = $Root/Debug
@onready var _debug_info: Label = $Root/Debug/VBox/Info

var _player: Node = null
var _debug_visible: bool = true
var _refresh_accum: float = 0.0


func _ready() -> void:
	_title.text = GameInfo.DISPLAY_NAME
	_subtitle.text = "protótipo %s · %s" % [GameInfo.VERSION, GameInfo.STAGE]
	_hint.text = "WASD mover · Shift correr · C agachar · Ctrl furtivo · Alt lento · X rápido · Space pular · E transpor · F1 debug"
	_debug_panel.visible = _debug_visible


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	_refresh_accum += delta
	if _refresh_accum < 0.1:
		return
	_refresh_accum = 0.0
	_update_debug()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		_debug_visible = not _debug_visible
		_debug_panel.visible = _debug_visible
		get_viewport().set_input_as_handled()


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
	if bool(d.get("traversing", false)):
		traversal = "Executando"
	elif bool(d.get("traversal_available", false)):
		traversal = "Disponível (%s)" % str(d.get("traversal_kind", ""))
	var run_state := "Não"
	if bool(d.get("running", false)):
		run_state = "Sim (%s)" % ["leve", "normal", "intensa"][int(d.get("run_intensity", 1))]
	var lines := PackedStringArray([
		"Velocidade:   %.2f m/s" % float(d.get("speed", 0.0)),
		"Modo:         %s" % str(d.get("mode", "")),
		"Estado:       %s" % str(d.get("state", "")),
		"Resistência:  %.1f / %.1f  (%.0f%%)" % [float(d.get("stamina", 0.0)), float(d.get("stamina_max", 100.0)), float(d.get("stamina_ratio", 0.0)) * 100.0],
		"Condicionamento: %.1f" % float(d.get("conditioning", 0.0)),
		"Postura:      %s" % posture,
		"Furtivo:      %s" % ("Sim" if bool(d.get("stealth", false)) else "Não"),
		"Correndo:     %s" % run_state,
		"Exausto:      %s" % ("Sim" if bool(d.get("exhausted", false)) else "Não"),
		"No chão:      %s" % ("Sim" if bool(d.get("on_floor", false)) else "Não"),
		"Ruído:        %d" % int(d.get("noise", 0)),
		"Transposição: %s" % traversal,
	])
	_debug_info.text = "\n".join(lines)
