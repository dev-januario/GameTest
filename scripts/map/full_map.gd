extends Control
class_name FullMap
## Mapa completo da cidade (tecla M).
##
## Não é um screenshot da câmera: é uma REPRESENTAÇÃO 2D própria, desenhada a
## partir dos dados geográficos (CityMapData) — água, quadras, vias, nomes de
## rua e POIs. Assim o mapa funciona mesmo com a cidade descarregada pelo
## streaming.
##
## Estilo: visto de cima, norte para cima, na paleta limpa do MapStyle (a mesma
## do minimapa). Sem cor por distrito.
##
## Interface (change `interactive-world-map`): o mapa ocupa a TELA INTEIRA e é
## operado direto com o mouse, como nos GTA:
##   - arrastar (esquerdo/meio) move o mapa, com inércia; scroll dá zoom no cursor;
##   - clicar num ícone abre um cartão junto a ele; clicar no cartão (ou no ícone
##     de novo) marca o destino; clicar em terra livre marca um destino ali;
##   - botão direito limpa o destino; passar o mouse destaca o ícone;
##   - chips de categoria filtram os ícones (substituem a legenda).
## Teclas: +/− zoom, Home enquadra a cidade, espaço/C centraliza no jogador.
## A HUD flutuante (título, chip do destino, zoom/fechar, filtros, dicas, escala)
## ocupa só os cantos e nunca se sobrepõe.
##
## O mapa NÃO altera o mouse nem congela o jogador: emite `opened`/`closed` e a
## HUD (única autoridade de entrada) aplica o estado. Ver scripts/core/hud.gd.

signal opened
signal closed
signal destination_requested(poi: Dictionary)
signal route_cleared

# --- Paleta do mapa (única fonte: MapStyle) ---------------------------------
const LAND_COLOR := MapStyle.LAND
const WATER_COLOR := MapStyle.WATER
const RIVER_COLOR := MapStyle.WATER
const SAND_COLOR := MapStyle.SAND
const BLOCK_COLOR := MapStyle.BLOCK
const PARK_COLOR := MapStyle.PARK
const ROAD_COLOR := MapStyle.ROAD_FILL
const ROAD_OUTLINE_COLOR := MapStyle.ROAD_OUTLINE
const ROUTE_COLOR := MapStyle.ROUTE
const PLAYER_COLOR := MapStyle.PLAYER
const SELECT_COLOR := UiTheme.ORANGE

# --- Paleta da HUD flutuante (painéis claros com acentos) ---------------------
const HUD_BG := Color(UiTheme.PAPER, 0.95)
const HUD_TEXT := UiTheme.INK
const HUD_MUTED := UiTheme.INK_MUTED
const HUD_LINE := UiTheme.PAPER_LINE
## Ação/destaque (seleção, chamada do cartão): laranja. Informação: azul.
const HUD_ACCENT := UiTheme.ORANGE
const HUD_INFO := UiTheme.SKY_STRONG

# --- Zoom / interação -------------------------------------------------------
const ZOOM_MIN := 1.0
const ZOOM_MAX := 8.0
const ZOOM_STEP := 1.35
## Velocidade da interpolação do zoom (1/s).
const ZOOM_SMOOTH := 14.0
## Deslocamento (px) a partir do qual um clique vira arrasto.
const DRAG_THRESHOLD := 5.0
## Decaimento da inércia do arrasto (1/s) e velocidade mínima (px/s).
const INERTIA_DECAY := 5.0
const INERTIA_MIN := 20.0

const POI_ICON_BASE := 11.0
const POI_HIT_RADIUS := 15.0
## Agrupa ícones a menos de CLUSTER_DIST px (em zoom baixo).
const CLUSTER_DIST := 26.0
const CLUSTER_MAX_ZOOM := 3.0     # acima disto, sempre mostra ícones individuais

const HUD_MARGIN := 16.0
const CARD_GAP := 18.0

var _data: CityMapData
var _registry: PoiRegistry
var _gps: GpsRouter
var _player: Node3D

# Nós da interface.
var _canvas: Control
var _hud: Control
var _title_panel: PanelContainer
var _title_label: Label
var _dest_chip: PanelContainer
var _chip_title: Label
var _chip_dist: Label
var _chip_time: Label
var _top_right: HBoxContainer
var _zoom_label: Label
var _close_btn: Button
var _filter_panel: VBoxContainer
var _filter_flow: HFlowContainer
var _hint_bar: PanelContainer
var _card: PanelContainer
var _card_cat: Label
var _card_title: Label
var _card_line: Label
var _card_cta: Label

# Estado da vista.
var _map_rect: Rect2 = Rect2()      # retângulo (tela) onde o mundo é desenhado
var _view_center: Vector2 = Vector2.ZERO  # centro do mundo visível (m)
var _view_span: float = 1.0         # largura do mundo visível (m)
var _zoom: float = 1.0
var _zoom_target: float = 1.0
var _zoom_focus: Vector2 = Vector2.INF
# Estado da interação.
var _selected: Dictionary = {}      # POI com o cartão aberto
var _hover: Dictionary = {}         # item (ícone/agrupamento) sob o cursor
var _hidden: Dictionary = {}        # categorias ocultas pelos filtros
var _press_active: bool = false
var _press_button: int = 0
var _press_pos: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _drag_vel: Vector2 = Vector2.ZERO
var _drag_time_ms: int = 0
var _inertia: Vector2 = Vector2.ZERO
var _draw_items: Array[Dictionary] = []   # {pos, cat, poi} ou {cluster:[...]}
var _labels: Array[Dictionary] = []
var _open: bool = false
var _redraw_accum: float = 0.0


func setup(data: CityMapData, registry: PoiRegistry, gps: GpsRouter, player: Node3D) -> void:
	_data = data
	_registry = registry
	_gps = gps
	_player = player
	_refresh_title()
	if _filter_flow != null:
		_build_filters()
	if _canvas != null:
		_canvas.queue_redraw()


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	_build_ui()
	_fit_to_viewport()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit_to_viewport):
		vp.size_changed.connect(_fit_to_viewport)


func _fit_to_viewport() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	size = vp.get_visible_rect().size
	_recompute_layout()


# --------------------------------------------------------------- Construção

func _build_ui() -> void:
	# Camada do mapa: ocupa a tela inteira e recebe a entrada.
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_exited.connect(_on_canvas_mouse_exited)
	add_child(_canvas)

	# Camada da HUD: só os elementos clicáveis capturam o mouse.
	_hud = Control.new()
	_hud.name = "Hud"
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	_build_title()
	_build_dest_chip()
	_build_top_right()
	_build_filter_panel()
	_build_hint_bar()
	_build_card()


static func _box_style(bg: Color, margin_h: float = 14.0, margin_v: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(1)
	sb.border_color = HUD_LINE
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


static func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Ancora `c` num canto/borda da HUD; cresce para dentro a partir da âncora.
func _anchor_hud(c: Control, ax: float, ay: float, off_x: float, off_y: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = off_x
	c.offset_right = off_x
	c.offset_top = off_y
	c.offset_bottom = off_y
	c.grow_horizontal = (Control.GROW_DIRECTION_END if ax < 0.25
		else (Control.GROW_DIRECTION_BEGIN if ax > 0.75 else Control.GROW_DIRECTION_BOTH))
	c.grow_vertical = (Control.GROW_DIRECTION_END if ay < 0.5 else Control.GROW_DIRECTION_BEGIN)
	_hud.add_child(c)


func _build_title() -> void:
	_title_panel = PanelContainer.new()
	_title_panel.name = "Title"
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _box_style(HUD_BG, 16.0, 8.0)
	sb.border_width_left = 4
	sb.border_color = UiTheme.PURPLE_STRONG
	_title_panel.add_theme_stylebox_override("panel", sb)
	_title_label = _make_label("MAPA", 22, HUD_TEXT)
	_title_panel.add_child(_title_label)
	_anchor_hud(_title_panel, 0.0, 0.0, HUD_MARGIN, HUD_MARGIN)


func _build_dest_chip() -> void:
	_dest_chip = PanelContainer.new()
	_dest_chip.name = "DestinationChip"
	_dest_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dest_chip.visible = false
	var sb := _box_style(HUD_BG, 16.0, 7.0)
	sb.border_width_bottom = 3
	sb.border_color = MapStyle.ROUTE
	_dest_chip.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dest_chip.add_child(col)
	_chip_title = _make_label("DESTINO GPS", 11, HUD_MUTED)
	_chip_title.clip_text = true
	_chip_title.custom_minimum_size = Vector2(310, 0)
	col.add_child(_chip_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_chip_dist = _make_label("", 22, HUD_INFO)
	row.add_child(_chip_dist)
	_chip_time = _make_label("", 13, HUD_MUTED)
	_chip_time.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	row.add_child(_chip_time)
	_anchor_hud(_dest_chip, 0.5, 0.0, 0.0, HUD_MARGIN)


func _build_top_right() -> void:
	_top_right = HBoxContainer.new()
	_top_right.name = "TopRight"
	_top_right.add_theme_constant_override("separation", 8)
	_top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var zp := PanelContainer.new()
	zp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zp.add_theme_stylebox_override("panel", _box_style(HUD_BG, 14.0, 8.0))
	_zoom_label = _make_label("1.0×", 15, HUD_TEXT)
	_zoom_label.custom_minimum_size = Vector2(40, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zp.add_child(_zoom_label)
	_top_right.add_child(zp)
	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "✕"
	_close_btn.tooltip_text = "Fechar (M)"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.custom_minimum_size = Vector2(44, 0)
	_close_btn.add_theme_font_size_override("font_size", 18)
	_close_btn.add_theme_color_override("font_color", HUD_TEXT)
	_close_btn.add_theme_color_override("font_hover_color", UiTheme.PURPLE_STRONG)
	for st in ["normal", "hover", "pressed", "focus"]:
		_close_btn.add_theme_stylebox_override(st, _box_style(
			UiTheme.PAPER_HOVER if st == "hover" else HUD_BG, 10.0, 6.0))
	_close_btn.pressed.connect(close)
	_top_right.add_child(_close_btn)
	_anchor_hud(_top_right, 1.0, 0.0, -HUD_MARGIN, HUD_MARGIN)


func _build_filter_panel() -> void:
	_filter_panel = VBoxContainer.new()
	_filter_panel.name = "Filters"
	_filter_panel.add_theme_constant_override("separation", 6)
	_filter_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_panel.add_child(_make_label("FILTRAR NO MAPA", 11, HUD_MUTED))
	_filter_flow = HFlowContainer.new()
	_filter_flow.add_theme_constant_override("h_separation", 6)
	_filter_flow.add_theme_constant_override("v_separation", 6)
	_filter_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_panel.add_child(_filter_flow)
	_anchor_hud(_filter_panel, 0.0, 1.0, HUD_MARGIN, -HUD_MARGIN)
	_build_filters()


func _build_filters() -> void:
	if _filter_flow == null:
		return
	for child in _filter_flow.get_children():
		_filter_flow.remove_child(child)
		child.queue_free()
	if _registry == null:
		return
	for cat in _registry.categories_present():
		var chip := Button.new()
		chip.name = "Chip_%s" % cat
		chip.text = EstablishmentDefs.label(cat)
		chip.tooltip_text = EstablishmentDefs.description(cat)
		chip.focus_mode = Control.FOCUS_NONE
		chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
		chip.custom_minimum_size = Vector2(0, 36)
		chip.add_theme_font_size_override("font_size", 13)
		chip.add_theme_color_override("font_color", HUD_TEXT)
		chip.add_theme_color_override("font_hover_color", HUD_TEXT)
		chip.add_theme_color_override("font_pressed_color", HUD_TEXT)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := _box_style(UiTheme.PAPER_HOVER if st == "hover" else HUD_BG, 12.0, 6.0)
			sb.content_margin_left = 38.0
			chip.add_theme_stylebox_override(st, sb)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(22, 22)
		icon.position = Vector2(8, 7)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cat_copy: String = cat
		icon.draw.connect(func() -> void:
			PoiIcons.draw_badge(icon, cat_copy, Vector2(11, 11), 9.0,
				EstablishmentDefs.icon_color(cat_copy)))
		chip.add_child(icon)
		chip.pressed.connect(toggle_category.bind(cat_copy))
		_filter_flow.add_child(chip)
	_sync_filter_chips()
	_recompute_layout.call_deferred()


func _sync_filter_chips() -> void:
	if _filter_flow == null:
		return
	for chip in _filter_flow.get_children():
		var cat := String(chip.name).trim_prefix("Chip_")
		(chip as Control).modulate = Color(1, 1, 1, 0.42 if _hidden.has(cat) else 1.0)


func _build_hint_bar() -> void:
	_hint_bar = PanelContainer.new()
	_hint_bar.name = "Hints"
	_hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_bar.add_theme_stylebox_override("panel", _box_style(HUD_BG, 10.0, 6.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_bar.add_child(row)
	for pair in [["CLIQUE", "destino"], ["DIREITO", "limpar"], ["SCROLL", "zoom"],
			["ARRASTAR", "mover"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var key := PanelContainer.new()
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Teclas em cápsula escura (o laranja fica só nas ações do cartão).
		key.add_theme_stylebox_override("panel", _box_style(UiTheme.INK, 7.0, 1.0))
		key.add_child(_make_label(pair[0], 11, UiTheme.PAPER))
		item.add_child(key)
		item.add_child(_make_label(pair[1], 12, HUD_MUTED))
		row.add_child(item)
	_anchor_hud(_hint_bar, 0.5, 1.0, 0.0, -HUD_MARGIN)


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "Card"
	_card.visible = false
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := _box_style(HUD_BG, 14.0, 10.0)
	sb.border_width_top = 3
	sb.border_color = HUD_ACCENT
	_card.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(col)
	_card_cat = _make_label("", 11, HUD_ACCENT)
	col.add_child(_card_cat)
	_card_title = _make_label("", 22, HUD_TEXT)
	col.add_child(_card_title)
	_card_line = _make_label("", 13, HUD_MUTED)
	col.add_child(_card_line)
	# Chamada para a ação: cápsula laranja com texto escuro.
	var cta_box := PanelContainer.new()
	cta_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cta_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var cta_sb := _box_style(HUD_ACCENT, 8.0, 2.0)
	cta_sb.border_color = HUD_ACCENT
	cta_sb.set_corner_radius_all(3)
	cta_box.add_theme_stylebox_override("panel", cta_sb)
	_card_cta = _make_label("CLIQUE PARA MARCAR O DESTINO", 11, UiTheme.INK)
	cta_box.add_child(_card_cta)
	col.add_child(cta_box)
	_card.gui_input.connect(_on_card_input)
	# Posicionado à mão (não por âncoras): canto superior esquerdo como origem.
	_hud.add_child(_card)


# --------------------------------------------------------------- Layout ---

func _recompute_layout() -> void:
	if _canvas == null:
		return
	if size.x <= 1.0 or size.y <= 1.0:
		return
	# O mapa ocupa a janela inteira.
	_map_rect = Rect2(Vector2.ZERO, size)
	# Filtros: ocupam o espaço à esquerda da barra de dicas.
	if _filter_flow != null and _hint_bar != null:
		var hint_w := _hint_bar.get_combined_minimum_size().x
		var avail := (size.x - hint_w) * 0.5 - HUD_MARGIN * 2.0
		var w := maxf(150.0, avail)
		if not is_equal_approx(_filter_flow.custom_minimum_size.x, w):
			_filter_flow.custom_minimum_size = Vector2(w, 0)
	# Se ainda estamos no enquadramento "base" (zoom 1×), recalculamos o span
	# agora que a área tem tamanho real: ele depende da proporção da janela.
	if _zoom <= ZOOM_MIN + 0.001:
		_view_span = _base_view_span()
		_view_center = _island_center()
	_clamp_view()
	_rebuild_draw_items()
	_canvas.queue_redraw()


## Define o enquadramento base (zoom 1.0) para caber toda a cidade na janela.
func _base_view_span() -> float:
	if _data == null:
		return 1.0
	var ms := _map_rect.size
	if ms.x <= 1.0 or ms.y <= 1.0:
		return maxf(_data.extent_x, _data.extent_z)
	# Enquadra a ILHA (não o retângulo do mundo) com uma margem de mar, para a
	# silhueta insular ficar evidente. Cai no extent se não houver ilha.
	var span_x := _data.extent_x
	var span_z := _data.extent_z
	if not _data.island.is_empty():
		var poly: PackedVector2Array = _data.island.get("polygon", PackedVector2Array())
		if poly.size() >= 3:
			var bb := Rect2(poly[0], Vector2.ZERO)
			for p in poly:
				bb = bb.expand(p)
			# Margem generosa (18%) para o mar cercar a ilha.
			var margin := maxf(bb.size.x, bb.size.y) * 0.18
			span_x = bb.size.x + margin * 2.0
			span_z = bb.size.y + margin * 2.0
	# Largura de mundo que cabe na largura da área, respeitando o aspecto.
	var span_z_needed := span_z * (ms.x / maxf(1.0, ms.y))
	return maxf(span_x, span_z_needed)


func _world_to_screen(world: Vector2) -> Vector2:
	if _data == null:
		return Vector2.ZERO
	var px_per_m := _map_rect.size.x / maxf(0.0001, _view_span)
	return _map_rect.get_center() + (world - _view_center) * px_per_m


func _screen_to_world(screen: Vector2) -> Vector2:
	var px_per_m := _map_rect.size.x / maxf(0.0001, _view_span)
	return _view_center + (screen - _map_rect.get_center()) / maxf(0.0001, px_per_m)


func _px_per_m() -> float:
	return _map_rect.size.x / maxf(0.0001, _view_span)


## Impede que a vista saia dos limites da cidade.
func _clamp_view() -> void:
	if _data == null:
		return
	var b := _data.bounds()
	var half := _view_span * 0.5
	# Se a vista é maior que a cidade, centraliza no eixo.
	if _view_span >= b.size.x:
		_view_center.x = b.get_center().x
	else:
		_view_center.x = clampf(_view_center.x, b.position.x + half, b.end.x - half)
	var span_z := _view_span * (_map_rect.size.y / maxf(1.0, _map_rect.size.x))
	var half_z := span_z * 0.5
	if span_z >= b.size.y:
		_view_center.y = b.get_center().y
	else:
		_view_center.y = clampf(_view_center.y, b.position.y + half_z, b.end.y - half_z)


func _refresh_title() -> void:
	if _title_label == null:
		return
	var city := ""
	if _data != null:
		city = String(_data.city_name)
	if city.is_empty():
		city = "MAPA DA CIDADE"
	_title_label.text = city.to_upper()


## Retângulos (tela) de cada elemento da HUD que está visível. Usado pelo cartão
## (para não cobri-los) e pelos testes de sobreposição.
func hud_rects() -> Dictionary:
	var out := {}
	var pairs := [["title", _title_panel], ["chip", _dest_chip], ["top_right", _top_right],
		["filters", _filter_panel], ["hint", _hint_bar]]
	for pair in pairs:
		var c: Control = pair[1]
		if c != null and c.visible:
			out[pair[0]] = Rect2(c.get_global_rect().position - global_position, c.size)
	out["scale"] = _scale_rect()
	return out


# -------------------------------------------------------------- Abrir/Fechar

func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_fit_to_viewport()
	_refresh_title()
	# Estado limpo: cidade inteira, sem cartão, sem filtros, sem inércia.
	_hidden.clear()
	_sync_filter_chips()
	_selected = {}
	_hover = {}
	_card.visible = false
	_press_active = false
	_dragging = false
	_inertia = Vector2.ZERO
	_zoom = ZOOM_MIN
	_zoom_target = ZOOM_MIN
	_zoom_focus = Vector2.INF
	_update_zoom_label()
	_update_chip()
	# O enquadramento depende do tamanho real da janela (o layout só existe
	# depois que roda). Recalcula no próximo frame.
	_recompute_layout.call_deferred()
	set_process(true)
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	set_process(false)
	_selected = {}
	_card.visible = false
	closed.emit()


func is_open() -> bool:
	return _open


func toggle() -> void:
	if _open:
		close()
	else:
		open()


## Esc: fecha primeiro o cartão aberto. Devolve true se consumiu o Esc (o mapa
## continua aberto); false se não havia cartão (o chamador fecha o mapa).
func handle_cancel() -> bool:
	if not _selected.is_empty() or (_card != null and _card.visible):
		_close_card()
		return true
	return false


func _process(delta: float) -> void:
	if not _open:
		return
	var animating := false
	# Zoom suave até o alvo, ancorado no cursor.
	if not is_equal_approx(_zoom, _zoom_target):
		var nz := lerpf(_zoom, _zoom_target, 1.0 - exp(-ZOOM_SMOOTH * delta))
		if absf(nz - _zoom_target) < 0.002:
			nz = _zoom_target
		_apply_zoom(nz, _zoom_focus)
		animating = true
	# Inércia do arrasto.
	if not _dragging and _inertia.length() > INERTIA_MIN:
		var before := _view_center
		_pan_screen(_inertia * delta)
		_inertia *= exp(-INERTIA_DECAY * delta)
		if before.is_equal_approx(_view_center):
			_inertia = Vector2.ZERO
		animating = true
	elif not _dragging:
		_inertia = Vector2.ZERO
	_redraw_accum += delta
	if animating or _dragging or _redraw_accum >= 0.1:
		_redraw_accum = 0.0
		_update_chip()
		_canvas.queue_redraw()


# ---------------------------------------------------------------- Vista ----

func _reset_view() -> void:
	_zoom = ZOOM_MIN
	_zoom_target = ZOOM_MIN
	_inertia = Vector2.ZERO
	_view_span = _base_view_span()
	_view_center = _island_center()
	_clamp_view()
	_update_zoom_label()
	_rebuild_draw_items()
	if _canvas != null:
		_canvas.queue_redraw()


## Centro visual da cidade: centro da ilha (bbox do polígono) ou do mundo.
func _island_center() -> Vector2:
	if _data == null:
		return Vector2.ZERO
	if not _data.island.is_empty():
		var poly: PackedVector2Array = _data.island.get("polygon", PackedVector2Array())
		if poly.size() >= 3:
			var bb := Rect2(poly[0], Vector2.ZERO)
			for p in poly:
				bb = bb.expand(p)
			return bb.get_center()
	return _data.bounds().get_center()


## Pede um zoom de `factor`× (suave). `focus` (tela) mantém o ponto sob o cursor
## fixo; Vector2.INF = zoom centralizado (teclas +/−).
func _zoom_by(factor: float, focus: Vector2 = Vector2.INF) -> void:
	if _data == null:
		return
	var nz := clampf(_zoom_target * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(nz, _zoom_target):
		return
	_zoom_target = nz
	_zoom_focus = focus
	_inertia = Vector2.ZERO


## Conclui na hora o zoom em andamento (usado pelos testes e ao abrir).
func finish_zoom() -> void:
	if not is_equal_approx(_zoom, _zoom_target):
		_apply_zoom(_zoom_target, _zoom_focus)


func _apply_zoom(new_zoom: float, focus: Vector2) -> void:
	var has_focus := focus != Vector2.INF
	var world_at_focus := _screen_to_world(focus) if has_focus else _view_center
	_zoom = new_zoom
	_view_span = _base_view_span() / _zoom
	# Mantém o ponto de foco no lugar (zoom ancorado no cursor).
	if has_focus:
		_view_center = world_at_focus - (focus - _map_rect.get_center()) / maxf(0.0001, _px_per_m())
	_clamp_view()
	_update_zoom_label()
	_rebuild_draw_items()
	_canvas.queue_redraw()


## Move o CONTEÚDO do mapa `delta_px` pixels (o ponto sob o cursor o acompanha).
func _pan_screen(delta_px: Vector2) -> void:
	if _data == null:
		return
	_view_center -= delta_px / maxf(0.0001, _px_per_m())
	_clamp_view()
	_rebuild_draw_items()
	_canvas.queue_redraw()


func _center_on_player() -> void:
	if _player == null or not is_instance_valid(_player) or _data == null:
		return
	_view_center = Vector2(_player.global_position.x, _player.global_position.z)
	_inertia = Vector2.ZERO
	_clamp_view()
	_rebuild_draw_items()
	_canvas.queue_redraw()


func _update_zoom_label() -> void:
	if _zoom_label != null:
		_zoom_label.text = "%.1f×" % _zoom


## Teclas do mapa aberto. Devolve true se tratou a tecla.
func handle_key(keycode: int) -> bool:
	if not _open:
		return false
	match keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_zoom_by(ZOOM_STEP)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_by(1.0 / ZOOM_STEP)
		KEY_HOME:
			_zoom_target = ZOOM_MIN
			_reset_view()
		KEY_SPACE, KEY_C:
			_center_on_player()
		_:
			return false
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	if not _open:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and not k.ctrl_pressed and not k.alt_pressed:
		if handle_key(k.keycode):
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------- Desenho -----

func _draw_map() -> void:
	if _data == null or _canvas == null:
		return
	if _map_rect.size.x <= 1.0:
		_recompute_layout()
		return

	# Fundo: água (mar) — a cidade é uma ilha cercada de mar.
	_canvas.draw_rect(_map_rect, WATER_COLOR, true)

	# Corpo da ilha (terra) desenhado a partir do polígono real.
	if not _data.island.is_empty():
		_draw_island()
	else:
		_canvas.draw_rect(_map_rect, LAND_COLOR, true)

	# Praia (faixa litorânea, dentro da ilha).
	if not _data.coast.is_empty():
		var beach: Rect2 = _data.coast.get("beach_rect", Rect2())
		_draw_world_rect(beach, SAND_COLOR)
	# Água interna (rio).
	if not _data.river.is_empty() and bool(_data.river.get("enabled", false)):
		for r in _data.river.get("water_rects", []):
			_draw_world_rect(r as Rect2, RIVER_COLOR)

	_draw_regions()

	for block in _data.blocks:
		var r: Rect2 = block["rect"]
		var col := PARK_COLOR if block.get("park", false) else BLOCK_COLOR
		_draw_world_rect(r, col)
	_draw_roads()
	_draw_railways()

	# Rota ativa (roxa, com contorno), por baixo dos nomes e ícones.
	var route_active := _gps != null and _gps.is_active()
	if route_active:
		# Só o trecho ainda à frente (como no minimapa): começa no jogador.
		var points: PackedVector2Array = _gps.route["points"]
		if _player != null and is_instance_valid(_player):
			points = _gps.display_path(_player.global_position)
		var screen_pts := PackedVector2Array()
		for p in points:
			screen_pts.append(_world_to_screen(p))
		if screen_pts.size() >= 2:
			_canvas.draw_polyline(screen_pts, MapStyle.ROUTE_OUTLINE, 7.0, true)
			_canvas.draw_polyline(screen_pts, ROUTE_COLOR, 4.5, true)

	_draw_street_labels()

	# POIs / agrupamentos (clustering em zoom afastado).
	for item in _draw_items:
		if item.has("cluster"):
			_draw_cluster(item)
		else:
			_draw_poi(item)

	_draw_selected_extra()

	# Pino do destino (mesmo do minimapa), por cima do ícone do lugar.
	if route_active:
		MapStyle.draw_pin(_canvas, _world_to_screen(_gps.destination_point(_player_pos3())), 11.0)

	# Marcador do jogador.
	_draw_player_marker()

	_draw_card_leader()
	_draw_hover_label()
	_draw_scale_bar()


func _is_hover(item: Dictionary) -> bool:
	return not _hover.is_empty() and is_same(item, _hover)


func _draw_poi(item: Dictionary) -> void:
	var screen: Vector2 = item["pos"]
	var cat: String = item["cat"]
	var poi: Dictionary = item["poi"]
	var selected := (not _selected.is_empty()
		and int(_selected.get("id", -1)) == int(poi.get("id", -2)))
	var hovered := _is_hover(item)
	# Ícone com tamanho constante em tela (não cresce com o zoom); sob o cursor
	# ele aumenta e ganha um halo.
	if selected:
		_canvas.draw_circle(screen, POI_ICON_BASE + 5.0, SELECT_COLOR)
	if hovered:
		_canvas.draw_circle(screen, POI_ICON_BASE + 8.0, Color(UiTheme.SKY_STRONG, 0.25))
	PoiIcons.draw_badge(_canvas, cat, screen,
		POI_ICON_BASE * (1.25 if hovered else 1.0), EstablishmentDefs.icon_color(cat))


## Nome do ícone sob o cursor, numa etiqueta escura acima dele.
func _draw_hover_label() -> void:
	if _hover.is_empty() or _hover.has("cluster"):
		return
	var poi: Dictionary = _hover["poi"]
	if not _selected.is_empty() and int(_selected.get("id", -1)) == int(poi.get("id", -2)):
		return
	var font := ThemeDB.fallback_font
	var text := String(poi.get("name", ""))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var pos: Vector2 = _hover["pos"]
	var box := Rect2(pos + Vector2(-tw * 0.5 - 8.0, -POI_ICON_BASE - 36.0), Vector2(tw + 16.0, 22.0))
	box.position = box.position.clamp(Vector2(4, 4), _map_rect.end - box.size - Vector2(4, 4))
	_canvas.draw_rect(box, HUD_BG, true)
	_canvas.draw_string(font, box.position + Vector2(8.0, 16.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HUD_TEXT)


## Lugar selecionado cuja categoria está filtrada: continua visível enquanto o
## cartão está aberto.
func _draw_selected_extra() -> void:
	if _selected.is_empty():
		return
	var cat := String(_selected.get("category", ""))
	if not _hidden.has(cat):
		return
	var pos: Vector3 = _selected["pos"]
	var screen := _world_to_screen(Vector2(pos.x, pos.z))
	_canvas.draw_circle(screen, POI_ICON_BASE + 5.0, SELECT_COLOR)
	PoiIcons.draw_badge(_canvas, cat, screen, POI_ICON_BASE, EstablishmentDefs.icon_color(cat))


## Linha-guia do ícone selecionado até o cartão.
func _draw_card_leader() -> void:
	if _selected.is_empty() or _card == null or not _card.visible:
		return
	var pos: Vector3 = _selected["pos"]
	var icon := _world_to_screen(Vector2(pos.x, pos.z))
	var r := Rect2(_card.position, _card.size)
	var edge := Vector2(clampf(icon.x, r.position.x, r.end.x), clampf(icon.y, r.position.y, r.end.y))
	var dir := (edge - icon).normalized()
	_canvas.draw_line(icon + dir * (POI_ICON_BASE + 6.0), edge, UiTheme.INK, 2.0, true)


func _draw_cluster(item: Dictionary) -> void:
	var screen: Vector2 = item["pos"]
	var count: int = int(item["count"])
	_canvas.draw_circle(screen, POI_ICON_BASE + 3.0, Color(1, 1, 1, 0.96))
	_canvas.draw_arc(screen, POI_ICON_BASE + 3.0, 0, TAU, 24, UiTheme.SKY_STRONG, 2.0, true)
	_canvas.draw_string(ThemeDB.fallback_font,
		screen + Vector2(-10, 5), str(count),
		HORIZONTAL_ALIGNMENT_CENTER, 20, 13, UiTheme.SKY_STRONG)


func _draw_player_marker() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var pp := _world_to_screen(Vector2(_player.global_position.x, _player.global_position.z))
	if not _map_rect.has_point(pp):
		return
	var heading := 0.0
	var visual := _player.get_node_or_null("Visual")
	if visual is Node3D:
		heading = (visual as Node3D).global_rotation.y
	# Mesmo marcador do minimapa: halo claro + aviãozinho roxo apontando para a
	# frente do personagem (norte para cima: frente = (−sin h, −cos h) no XZ).
	_canvas.draw_circle(pp, 20.0, MapStyle.HALO)
	MapStyle.draw_player(_canvas, pp, Vector2(0, -1).rotated(-heading), 28.0)


## Escala: metros "redondos" que cabem em ~120 px, no canto inferior direito.
func _scale_spec() -> Dictionary:
	var px_per_m := _px_per_m()
	# Passos 1-2-5 (razão máxima 2,5): a barra fica entre ~90 e ~225 px.
	var metres := 5000.0
	for m in [1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0]:
		if m * px_per_m >= 90.0:
			metres = m
			break
	return {"metres": metres, "px": metres * px_per_m}


## Retângulo (tela) ocupado pela barra de escala e seu texto.
func _scale_rect() -> Rect2:
	if _map_rect.size.x <= 1.0:
		return Rect2()
	var spec := _scale_spec()
	var w := maxf(float(spec["px"]), 44.0)
	return Rect2(Vector2(_map_rect.end.x - HUD_MARGIN - w, _map_rect.end.y - HUD_MARGIN - 26.0),
		Vector2(w, 26.0))


func _draw_scale_bar() -> void:
	var font := ThemeDB.fallback_font
	var spec := _scale_spec()
	var bar_px: float = spec["px"]
	var r := _scale_rect()
	var x0 := r.position.x + (r.size.x - bar_px) * 0.5
	var y0 := r.end.y - 2.0
	var ink := UiTheme.INK
	_canvas.draw_line(Vector2(x0, y0), Vector2(x0 + bar_px, y0), ink, 2.0)
	_canvas.draw_line(Vector2(x0, y0 - 4), Vector2(x0, y0 + 4), ink, 2.0)
	_canvas.draw_line(Vector2(x0 + bar_px, y0 - 4), Vector2(x0 + bar_px, y0 + 4), ink, 2.0)
	_canvas.draw_string(font, Vector2(r.position.x, y0 - 8), "%d m" % int(spec["metres"]),
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color(UiTheme.INK, 0.9))


func _draw_world_rect(rect: Rect2, color: Color) -> void:
	var a := _world_to_screen(rect.position)
	var sz := rect.size * _px_per_m()
	_canvas.draw_rect(Rect2(a, sz), color, true)


## Desenha o corpo da ilha a partir do polígono real (contorno irregular).
## draw_colored_polygon NÃO triangula côncavo corretamente, então triangulamos
## o contorno e desenhamos triângulo a triângulo.
func _draw_island() -> void:
	var poly: PackedVector2Array = _data.island.get("polygon", PackedVector2Array())
	if poly.size() < 3:
		_canvas.draw_rect(_map_rect, LAND_COLOR, true)
		return
	var screen := PackedVector2Array()
	for p in poly:
		screen.append(_world_to_screen(p))
	var indices := Geometry2D.triangulate_polygon(screen)
	if indices.is_empty():
		_canvas.draw_colored_polygon(screen, LAND_COLOR)
	else:
		var i := 0
		while i + 2 < indices.size():
			var tri := PackedVector2Array([
				screen[indices[i]], screen[indices[i + 1]], screen[indices[i + 2]]])
			_canvas.draw_colored_polygon(tri, LAND_COLOR)
			i += 3
	# Contorno da costa (linha azulada para destacar a silhueta da ilha).
	var outline := screen.duplicate()
	outline.append(screen[0])
	_canvas.draw_polyline(outline, MapStyle.COAST_LINE, 1.6, true)


## Vias em duas passadas: todos os contornos e depois todos os
## preenchimentos (cruzamentos limpos). Largura de desenho do MapStyle (real,
## com o mínimo da classe) escalada pelo zoom, nunca abaixo do mínimo em tela.
func _draw_roads() -> void:
	var ppm := _px_per_m()
	var quads := MinimapProxyBuilder.road_quads(_data, MapStyle.ROAD_MIN_SCREEN_PX / ppm)
	for q in quads["outline"]:
		_canvas.draw_colored_polygon(_screen_quad(q), ROAD_OUTLINE_COLOR)
	for q in quads["fill"]:
		_canvas.draw_colored_polygon(_screen_quad(q), ROAD_COLOR)
	# Canteiro central (mesmas faixas do minimapa).
	var med := MinimapProxyBuilder.median_quads(_data)
	for q in med["outline"]:
		_canvas.draw_colored_polygon(_screen_quad(q), ROAD_OUTLINE_COLOR)
	for q in med["fill"]:
		_canvas.draw_colored_polygon(_screen_quad(q), MapStyle.MEDIAN_FILL)


func _screen_quad(q: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in q:
		out.append(_world_to_screen(p))
	return out


## Ferrovia: linha tracejada escura com "dormentes" curtos, por cima das
## ruas (deixa claro que há passagens de nível).
func _draw_railways() -> void:
	if _data.railways.is_empty():
		return
	var rail_col := MapStyle.RAILWAY.darkened(0.25)
	for railway in _data.railways:
		var pts: PackedVector2Array = railway["points"]
		for k in range(1, pts.size()):
			var p0 := _world_to_screen(pts[k - 1])
			var p1 := _world_to_screen(pts[k])
			_canvas.draw_line(p0, p1, rail_col, 2.0)
			# Dormentes perpendiculares.
			var dir := (p1 - p0)
			if dir.length() < 1.0:
				continue
			var n := Vector2(-dir.y, dir.x).normalized() * 2.2
			var mid := (p0 + p1) * 0.5
			_canvas.draw_line(mid - n, mid + n, rail_col, 1.2)


## Distritos: só o nome (sem pintar a terra), em texto discreto.
func _draw_regions() -> void:
	var font := ThemeDB.fallback_font
	for region in _data.regions:
		var r: Rect2 = region["rect"]
		var c := _world_to_screen(r.get_center())
		if _map_rect.grow(-20.0).has_point(c):
			_canvas.draw_string_outline(font, c + Vector2(-60, 4), String(region.get("name", "")),
				HORIZONTAL_ALIGNMENT_CENTER, 120, 11, 3, MapStyle.LABEL_HALO)
			_canvas.draw_string(font, c + Vector2(-60, 4), String(region.get("name", "")),
				HORIZONTAL_ALIGNMENT_CENTER, 120, 11, MapStyle.LABEL_TEXT)


# ------------------------------------------------------------ Nomes de rua --

const LABEL_FONT := 12
const LABEL_PAD := 12.0


## Rótulos de rua da vista atual (calculados junto com os ícones).
func street_labels() -> Array[Dictionary]:
	return _labels


## Retângulos (tela) ocupados pelos ícones de lugar e agrupamentos.
func poi_screen_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for item in _draw_items:
		var r := POI_ICON_BASE + (5.0 if item.has("cluster") else 2.0)
		out.append(Rect2((item["pos"] as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0))
	return out


## Posiciona os nomes (abreviados: "Av.", "R.") ao longo das vias, em cinza
## claro sobre o asfalto e fora do canteiro central: só quando o trecho visível comporta o
## texto, nunca de cabeça para baixo (vertical lê de baixo para cima), sem
## sobrepor outro nome, um ícone ou a rota (o nome pode correr para o lado,
## dentro da faixa da via). Vias mais largas escolhem primeiro.
func _layout_street_labels() -> void:
	_labels.clear()
	if _data == null or _map_rect.size.x <= 1.0:
		return
	var font := ThemeDB.fallback_font
	var taken: Array[PackedVector2Array] = []
	for r in poi_screen_rects():
		taken.append(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y),
			r.end, Vector2(r.position.x, r.end.y)]))
	if _gps != null and _gps.is_active():
		var pts: PackedVector2Array = _gps.route["points"]
		for k in range(1, pts.size()):
			var a := _world_to_screen(pts[k - 1])
			var b := _world_to_screen(pts[k])
			if a.distance_to(b) > 0.5:
				taken.append(_label_poly((a + b) * 0.5, (b - a).angle(),
					Vector2(a.distance_to(b) + 8.0, 10.0)))
	# O canteiro central fica livre: o nome vai para uma das pistas.
	var medians: Dictionary = MinimapProxyBuilder.median_quads(_data)
	for quad in medians["outline"]:
		var poly := PackedVector2Array()
		for pt in quad:
			poly.append(_world_to_screen(pt))
		taken.append(poly)
	var ppm := _px_per_m()
	var roads := _data.roads.duplicate()
	roads.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return MapStyle.map_road_width(x) > MapStyle.map_road_width(y))
	var area := _map_rect.grow(-6.0)
	for road in roads:
		var text := MapStyle.abbreviate_street(String(road.get("name", "")))
		if text == "":
			continue
		var seg := _clip_segment(_world_to_screen(road["a"]), _world_to_screen(road["b"]), area)
		if seg.is_empty():
			continue
		var sa: Vector2 = seg[0]
		var sb: Vector2 = seg[1]
		var length := sa.distance_to(sb)
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT).x
		var box := Vector2(tw + 8.0, 16.0)
		if length < box.x + LABEL_PAD * 2.0:
			continue
		var d := (sb - sa).normalized()
		var angle := atan2(d.y, d.x)
		if angle >= PI * 0.5 - 0.0001:
			angle -= PI
		elif angle < -PI * 0.5:
			angle += PI
		var slack := (length - box.x) * 0.5 - LABEL_PAD
		# Deslocamento lateral máximo que ainda mantém o nome dentro da via.
		var side := maxf(0.0, (MapStyle.map_road_width(road) * ppm - box.y) * 0.5 - 3.0)
		var normal := Vector2(-d.y, d.x)
		var placed := false
		for g in [0.0, 0.55, -0.55, 0.95, -0.95]:
			for f in [0.0, 0.5, -0.5, 0.85, -0.85]:
				var center := (sa + sb) * 0.5 + d * (slack * float(f)) + normal * (side * float(g))
				var poly := _label_poly(center, angle, box)
				var clash := false
				for other in taken:
					if not Geometry2D.intersect_polygons(poly, other).is_empty():
						clash = true
						break
				if clash:
					continue
				_labels.append({"text": text, "center": center, "angle": angle,
					"poly": poly, "size": box})
				taken.append(poly)
				placed = true
				break
			if placed:
				break


static func _label_poly(center: Vector2, angle: float, box: Vector2) -> PackedVector2Array:
	var hx := Vector2(cos(angle), sin(angle)) * box.x * 0.5
	var hy := Vector2(-sin(angle), cos(angle)) * box.y * 0.5
	return PackedVector2Array([center - hx - hy, center + hx - hy,
		center + hx + hy, center - hx + hy])


## Recorta o segmento ao retângulo (Liang–Barsky). [] se ficar fora.
static func _clip_segment(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x - r.position.x, r.end.x - a.x, a.y - r.position.y, r.end.y - a.y]
	for i in 4:
		if absf(p[i]) < 0.000001:
			if q[i] < 0.0:
				return []
			continue
		var t: float = q[i] / p[i]
		if p[i] < 0.0:
			t0 = maxf(t0, t)
		else:
			t1 = minf(t1, t)
		if t0 > t1:
			return []
	return [a + d * t0, a + d * t1]


func _draw_street_labels() -> void:
	var font := ThemeDB.fallback_font
	for l in _labels:
		var box: Vector2 = l["size"]
		_canvas.draw_set_transform(l["center"], float(l["angle"]), Vector2.ONE)
		var pos := Vector2(-box.x * 0.5 + 4.0, 4.5)
		_canvas.draw_string_outline(font, pos, String(l["text"]), HORIZONTAL_ALIGNMENT_LEFT,
			-1, LABEL_FONT, 4, MapStyle.LABEL_HALO)
		_canvas.draw_string(font, pos, String(l["text"]), HORIZONTAL_ALIGNMENT_LEFT,
			-1, LABEL_FONT, MapStyle.STREET_LABEL)
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ----------------------------------------------------- POIs + clustering ---

## Recalcula os itens de desenho (ícones ou agrupamentos, hit-test), os
## rótulos de rua e a posição do cartão da vista atual.
func _rebuild_draw_items() -> void:
	_rebuild_poi_items()
	_layout_street_labels()
	_update_card()


func _rebuild_poi_items() -> void:
	_draw_items.clear()
	_hover = {}
	if _registry == null or _map_rect.size.x <= 1.0:
		return
	# POIs visíveis no retângulo atual e cuja categoria não foi filtrada.
	var visible_pois: Array[Dictionary] = []
	for poi in _registry.all():
		var cat := String(poi.get("category", ""))
		if _hidden.has(cat):
			continue
		var pos: Vector3 = poi["pos"]
		var screen := _world_to_screen(Vector2(pos.x, pos.z))
		if not _map_rect.grow(8.0).has_point(screen):
			continue
		visible_pois.append({"pos": screen, "cat": cat, "poi": poi})

	# Acima do limiar de zoom: sem clustering (todos individuais).
	if _zoom > CLUSTER_MAX_ZOOM:
		_draw_items = visible_pois
		return

	# Clustering por proximidade em tela (greedy simples e determinístico).
	var used := {}
	var clusters: Array[Dictionary] = []
	for i in visible_pois.size():
		if used.has(i):
			continue
		var base: Dictionary = visible_pois[i]
		var members: Array[int] = [i]
		used[i] = true
		var bp: Vector2 = base["pos"]
		for j in range(i + 1, visible_pois.size()):
			if used.has(j):
				continue
			if (visible_pois[j]["pos"] as Vector2).distance_to(bp) <= CLUSTER_DIST:
				members.append(j)
				used[j] = true
		if members.size() == 1:
			_draw_items.append(base)
		else:
			clusters.append({"cluster": true, "pos": bp, "members": members,
				"count": members.size()})
	for c in clusters:
		_draw_items.append(c)


# ------------------------------------------------------------- Interação ---

func _on_canvas_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_by(ZOOM_STEP, mb.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_by(1.0 / ZOOM_STEP, mb.position)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					_press_begin(mb.position, mb.button_index)
				else:
					_press_end(mb.position, mb.button_index)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					clear_destination()
	elif event is InputEventMouseMotion:
		_on_motion((event as InputEventMouseMotion).position)


func _on_canvas_mouse_exited() -> void:
	if not _hover.is_empty():
		_hover = {}
		_canvas.queue_redraw()


func _press_begin(pos: Vector2, button: int) -> void:
	_press_active = true
	_press_button = button
	_press_pos = pos
	_drag_last = pos
	_dragging = false
	_drag_vel = Vector2.ZERO
	_drag_time_ms = Time.get_ticks_msec()
	_inertia = Vector2.ZERO


func _on_motion(pos: Vector2) -> void:
	if _press_active:
		if not _dragging and pos.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragging = true
			_drag_last = _press_pos
			_hover = {}
			_canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
		if _dragging:
			var delta := pos - _drag_last
			var now := Time.get_ticks_msec()
			var dt := maxf(0.001, float(now - _drag_time_ms) / 1000.0)
			_drag_time_ms = now
			_drag_vel = _drag_vel.lerp(delta / dt, 0.4)
			_drag_last = pos
			_pan_screen(delta)
		return
	_update_hover(pos)


func _press_end(pos: Vector2, button: int) -> void:
	if not _press_active or button != _press_button:
		return
	_press_active = false
	if _dragging:
		_dragging = false
		_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
		# Inércia só se o mouse ainda estava se movendo ao soltar.
		var idle_ms := Time.get_ticks_msec() - _drag_time_ms
		_inertia = _drag_vel.limit_length(2500.0) if idle_ms < 90 else Vector2.ZERO
		return
	if button == MOUSE_BUTTON_LEFT:
		_click(pos)


## Ícone ou agrupamento sob `pos` (o mais próximo dentro do raio), ou {}.
func _item_at(pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := POI_HIT_RADIUS * POI_HIT_RADIUS
	for item in _draw_items:
		var d: float = (item["pos"] as Vector2).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = item
	return best


func _update_hover(pos: Vector2) -> void:
	var item := _item_at(pos)
	if item.is_empty() != _hover.is_empty() or (not item.is_empty()
			and not is_same(item, _hover)):
		_hover = item
		_canvas.mouse_default_cursor_shape = (Control.CURSOR_ARROW if item.is_empty()
			else Control.CURSOR_POINTING_HAND)
		_canvas.queue_redraw()


## Clique (sem arrasto) do botão esquerdo no mapa.
func _click(pos: Vector2) -> void:
	var item := _item_at(pos)
	if not item.is_empty():
		if item.has("cluster"):
			# Clicar num agrupamento aproxima o mapa nele.
			_zoom_by(ZOOM_STEP * 1.2, item["pos"])
			return
		var poi: Dictionary = item["poi"]
		if not _selected.is_empty() and int(_selected.get("id", -1)) == int(poi.get("id", -2)):
			confirm_destination()
		else:
			select_poi(poi)
		return
	# Em terra vazia, com cartão aberto, o clique só fecha o cartão.
	if not _selected.is_empty():
		_close_card()
		return
	mark_free_destination(_screen_to_world(pos))


func _on_card_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		confirm_destination()
		_card.accept_event()


# ----------------------------------------------------------- Filtros ------

## Liga/desliga uma categoria de ícones (chips de filtro).
func toggle_category(cat: String) -> void:
	if _hidden.has(cat):
		_hidden.erase(cat)
	else:
		_hidden[cat] = true
	_sync_filter_chips()
	_rebuild_draw_items()
	_canvas.queue_redraw()


## Categorias ocultas pelos filtros.
func hidden_categories() -> Array:
	return _hidden.keys()


# ------------------------------------------------------- Destino e cartão ---

## Abre o cartão de um lugar (e o seleciona).
func select_poi(poi: Dictionary) -> void:
	_selected = poi
	_refresh_card()
	_update_card()
	if _canvas != null:
		_canvas.queue_redraw()


func _close_card() -> void:
	_selected = {}
	if _card != null:
		_card.visible = false
	if _canvas != null:
		_canvas.queue_redraw()


## Confirma o lugar do cartão como destino GPS e fecha o cartão.
func confirm_destination() -> void:
	if _selected.is_empty():
		return
	var poi := _selected
	_close_card()
	destination_requested.emit(poi)
	_update_chip()


## Remove o destino e a rota (botão direito). Sem destino, não faz nada.
func clear_destination() -> void:
	if _gps == null or not _gps.is_active():
		return
	route_cleared.emit()
	_update_chip()
	if _canvas != null:
		_canvas.queue_redraw()


## Marca um destino livre num ponto do mundo (terra firme). Devolve true se marcou.
func mark_free_destination(world: Vector2) -> bool:
	if _data == null or not _data.bounds().has_point(world) or not _data.is_land(world):
		return false
	var sub := ""
	if _gps != null:
		var street := MapStyle.abbreviate_street(_gps.nearest_road_name(world))
		if street != "":
			sub = "perto da %s" % street
	destination_requested.emit({
		"id": -1, "free": true, "name": "Destino marcado", "subtitle": sub,
		"category": "", "pos": Vector3(world.x, 0.0, world.y)})
	_update_chip()
	return true


func _player_pos3() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position
	return Vector3.ZERO


func _refresh_card() -> void:
	if _card == null or _selected.is_empty():
		return
	var cat := String(_selected.get("category", ""))
	_card_cat.text = EstablishmentDefs.label(cat).to_upper()
	_card_cat.add_theme_color_override("font_color", EstablishmentDefs.icon_color(cat))
	(_card.get_theme_stylebox("panel") as StyleBoxFlat).border_color = \
		EstablishmentDefs.icon_color(cat)
	_card_title.text = String(_selected.get("name", ""))
	var line := ""
	if _gps != null:
		var pv := _gps.preview(_player_pos3(), _selected)
		if bool(pv["found"]):
			line = "%s · %s" % [MapStyle.format_distance(float(pv["distance_m"])),
				MapStyle.format_walk_time(float(pv["walk_seconds"]))]
			var via := MapStyle.abbreviate_street(String(pv["via"]))
			if via != "":
				line += "\nseguir pela %s" % via
	if line == "":
		line = EstablishmentDefs.description(cat)
	_card_line.text = line
	_card.reset_size()


## Posiciona o cartão junto ao ícone selecionado (ou o esconde se o ícone saiu
## da tela).
func _update_card() -> void:
	if _card == null:
		return
	if _selected.is_empty():
		_card.visible = false
		return
	var pos: Vector3 = _selected["pos"]
	var icon := _world_to_screen(Vector2(pos.x, pos.z))
	if not _map_rect.has_point(icon):
		_card.visible = false
		return
	_card.reset_size()
	var avoid: Array[Rect2] = [Rect2(icon - Vector2.ONE * (POI_ICON_BASE + 8.0),
		Vector2.ONE * (POI_ICON_BASE + 8.0) * 2.0)]
	var pp := _player_screen()
	if pp != Vector2.INF:
		avoid.append(Rect2(pp - Vector2.ONE * 24.0, Vector2.ONE * 48.0))
	for r in hud_rects().values():
		avoid.append(r)
	_card.position = FullMap.card_rect(icon, _card.size, _map_rect, avoid).position
	_card.visible = true


## Retângulo do cartão (tela), vazio se fechado.
func card_screen_rect() -> Rect2:
	if _card == null or not _card.visible:
		return Rect2()
	return Rect2(_card.position, _card.size)


## Escolhe onde pôr um cartão `card_size` junto a `icon_pos`: tenta os quatro
## cantos do ícone e usa o primeiro que cabe em `area` sem cobrir nada de
## `avoid`; se nenhum serve, o de menor sobreposição, sempre recolhido para
## dentro de `area`. Função pura (testável).
static func card_rect(icon_pos: Vector2, card_size: Vector2, area: Rect2,
		avoid: Array[Rect2], gap: float = CARD_GAP) -> Rect2:
	var cands: Array[Rect2] = [
		Rect2(icon_pos + Vector2(gap, gap), card_size),
		Rect2(icon_pos + Vector2(gap, -card_size.y - gap), card_size),
		Rect2(icon_pos + Vector2(-card_size.x - gap, gap), card_size),
		Rect2(icon_pos + Vector2(-card_size.x - gap, -card_size.y - gap), card_size)]
	var best := cands[0]
	var best_score := -INF
	for c in cands:
		var overlap := 0.0
		for a in avoid:
			var i := c.intersection(a)
			overlap += maxf(0.0, i.size.x) * maxf(0.0, i.size.y) if i.has_area() else 0.0
		var visible_part := c.intersection(area)
		var out_area := c.get_area() - (visible_part.get_area() if visible_part.has_area() else 0.0)
		if overlap <= 0.0 and out_area <= 0.0:
			return c
		var score := -overlap - out_area * 4.0
		if score > best_score:
			best_score = score
			best = c
	best.position = best.position.clamp(area.position, area.end - best.size)
	return best


func _player_screen() -> Vector2:
	if _player == null or not is_instance_valid(_player):
		return Vector2.INF
	return _world_to_screen(Vector2(_player.global_position.x, _player.global_position.z))


## Atualiza o chip do destino (distância e tempo a pé restantes).
func _update_chip() -> void:
	if _dest_chip == null:
		return
	if _gps == null or not _gps.is_active():
		_dest_chip.visible = false
		return
	var dist := _gps.remaining_distance(_player_pos3()) if _player != null \
		and is_instance_valid(_player) else float(_gps.route.get("distance_m", 0.0))
	var title := "DESTINO GPS · %s" % String(_gps.route.get("target_name", ""))
	var sub := String(_gps.route.get("target_subtitle", ""))
	if sub != "":
		title += " · %s" % sub
	_chip_title.text = title
	_chip_dist.text = MapStyle.format_distance(dist)
	_chip_time.text = MapStyle.format_walk_time(dist / GpsRouter.WALK_SPEED)
	_dest_chip.visible = true
