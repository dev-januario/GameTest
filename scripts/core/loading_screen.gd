extends CanvasLayer
class_name LoadingScreen
## Tela de carregamento com progresso REAL.
##
## A geração da cidade leva ~800 ms. Em vez de congelar, mostramos uma tela
## com progresso medido por etapas reais da geração (não uma animação falsa):
## o CityWorld emite `generation_progress` a cada etapa concluída.

signal finished

@export var minimum_seconds: float = 0.6

var _root: Control
var _bar: ProgressBar
var _label: Label
var _status: Label
var _t: float = 0.0
var _progress: float = 0.0
var _done: bool = false


func _ready() -> void:
	layer = 100
	_build_ui()
	_connect_world()
	set_process(true)


func _build_ui() -> void:
	var bg := ColorRect.new()
	_root = bg
	bg.color = UiTheme.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(420, 0)
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "MyGameMyLife"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", UiTheme.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	_status = Label.new()
	_status.text = "Preparando a cidade…"
	_status.add_theme_font_size_override("font_size", 14)
	_status.add_theme_color_override("font_color", UiTheme.SKY)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_status)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(420, 10)
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.value = 0.0
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", UiTheme.panel_style(UiTheme.ELEVATED, 0.0, 0.0, 3))
	_bar.add_theme_stylebox_override("fill", UiTheme.panel_style(UiTheme.PURPLE, 0.0, 0.0, 3))
	vbox.add_child(_bar)

	_label = Label.new()
	_label.text = "0%"
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", UiTheme.ORANGE)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_label)


## Conecta ao progresso real de geração do CityWorld.
func _connect_world() -> void:
	var city := get_tree().get_first_node_in_group("city_world") as CityWorld
	if city == null:
		await get_tree().process_frame
		city = get_tree().get_first_node_in_group("city_world") as CityWorld
	if city == null:
		set_progress(1.0, "")
		return
	city.generation_progress.connect(_on_progress)
	if city.data != null:
		set_progress(1.0, "Pronto")


func _on_progress(value: float, status: String) -> void:
	set_progress(value, status)


## Atualiza o progresso (0..1) e o texto da etapa.
func set_progress(value: float, status: String = "") -> void:
	_progress = clampf(value, 0.0, 1.0)
	if _bar != null:
		_bar.value = _progress * 100.0
	if _label != null:
		_label.text = "%d%%" % roundi(_progress * 100.0)
	if status != "" and _status != null:
		_status.text = status


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _progress >= 1.0 and _t >= minimum_seconds:
		_done = true
		# CanvasLayer não tem `modulate`: animamos o Control raiz.
		if _root != null:
			var tw := create_tween()
			tw.tween_property(_root, "modulate:a", 0.0, 0.25)
			tw.tween_callback(_finish)
		else:
			_finish()
		set_process(false)


func _finish() -> void:
	finished.emit()
	queue_free()


## Encerra imediatamente a tela de carregamento (usado por ferramentas de
## captura que precisam do framebuffer do jogo, não do overlay).
func force_finish() -> void:
	_done = true
	set_process(false)
	_finish()