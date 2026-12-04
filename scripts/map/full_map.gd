extends Control
class_name FullMap
## Mapa completo da cidade (tecla M).
##
## Não é um screenshot da câmera: é uma REPRESENTAÇÃO 2D própria, desenhada a
## partir dos dados geográficos (CityMapData) — água, quadras, regiões, vias e
## POIs. Assim o mapa funciona mesmo com a cidade descarregada pelo streaming.
##
## Layout (painel branco centralizado em 90% da tela, três áreas INDEPENDENTES):
##   A. Mapa      — representação geográfica (ocupa a maior área; nada sobreposto)
##   B. Info POI  — coluna lateral, detalhes do ponto selecionado
##   C. Legenda   — abaixo do painel de informações, com ícone + nome + descrição
##
## O mapa NÃO altera o mouse nem congela o jogador: emite `opened`/`closed` e a
## HUD (única autoridade de entrada) aplica o estado. Ver scripts/core/hud.gd.

signal opened
signal closed
signal destination_requested(poi: Dictionary)
signal route_cleared

# --- Paleta (painel claro, estilo mapa de mundo aberto) -------------------
const PANEL_BG := Color(0.98, 0.98, 0.99)
const PANEL_BORDER := Color(0.80, 0.82, 0.86)
const SIDEBAR_BG := Color(0.96, 0.96, 0.97)
const TEXT_DARK := Color(0.14, 0.16, 0.20)
const TEXT_MUTED := Color(0.42, 0.45, 0.50)
const ACCENT := Color(0.10, 0.40, 0.85)

const LAND_COLOR := Color(0.95, 0.94, 0.91)
const WATER_COLOR := Color(0.60, 0.75, 0.87)
const RIVER_COLOR := Color(0.54, 0.70, 0.83)
const SAND_COLOR := Color(0.95, 0.91, 0.76)
const BLOCK_COLOR := Color(0.80, 0.79, 0.76)
const PARK_COLOR := Color(0.66, 0.80, 0.62)
const ROAD_COLOR := Color(1.00, 1.00, 1.00)
const HIGHWAY_COLOR := Color(1.00, 0.93, 0.72)
const AVENUE_COLOR := Color(1.00, 0.98, 0.90)
const ROUTE_COLOR := Color(0.98, 0.52, 0.10)
const PLAYER_COLOR := Color(0.15, 0.45, 0.95)
const SELECT_COLOR := Color(0.98, 0.70, 0.10)

# --- Zoom ------------------------------------------------------------------
## Fator de zoom relativo ao enquadramento "cidade inteira" (1.0 = tudo visível).
const ZOOM_MIN := 1.0
const ZOOM_MAX := 8.0
const ZOOM_STEP := 1.35
## Raio visual base dos ícones (px), antes do ajuste por zoom.
const POI_ICON_BASE := 11.0
const POI_HIT_RADIUS := 15.0
## Distância (px) abaixo da qual POIs próximos são agrupados (clustering).
const CLUSTER_DIST := 26.0
const CLUSTER_MAX_ZOOM := 3.0     # acima disto, sempre mostra ícones individuais

# --- Proporção das colunas (mapa | lateral) --------------------------------
## Fração da largura interna reservada à coluna lateral (25–30%).
const SIDEBAR_FRACTION := 0.27
const SIDEBAR_MIN_WIDTH := 260.0
const SIDEBAR_MAX_WIDTH := 380.0

var _data: CityMapData
var _registry: PoiRegistry
var _gps: GpsRouter
var _player: Node3D

# Estrutura
var _root_panel: PanelContainer
var _body_hbox: HBoxContainer
var _map_area: Control          # Área A (mapa, sem sobreposição)
var _sidebar: PanelContainer    # Coluna lateral: Área B (info) + Área C (legenda)
var _canvas: Control
var _title_label: Label
var _info_panel: PanelContainer
var _info_title: Label
var _info_sub: Label
var _info_icon: Control
var _dest_btn: Button
var _clear_btn: Button
var _legend_box: VBoxContainer
var _close_btn: Button
var _zoom_label: Label

# Estado de desenho
var _map_rect: Rect2 = Rect2()      # retângulo (tela) onde o mundo é desenhado
var _view_center: Vector2 = Vector2.ZERO  # centro do mundo visível (m)
var _view_span: float = 1.0         # largura do mundo visível (m)
var _zoom: float = 1.0
var _selected: Dictionary = {}
var _draw_items: Array[Dictionary] = []   # {pos, cat, poi} ou {cluster:[...]}
var _open: bool = false
var _redraw_accum: float = 0.0


func setup(data: CityMapData, registry: PoiRegistry, gps: GpsRouter, player: Node3D) -> void:
	_data = data
	_registry = registry
	_gps = gps
	_player = player
	_refresh_title()
	if _legend_box != null:
		_build_legend()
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
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.03, 0.04, 0.06, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# Painel central: 90% da largura e da altura (anchors 0.05..0.95).
	_root_panel = PanelContainer.new()
	_root_panel.name = "Panel"
	_root_panel.anchor_left = 0.05
	_root_panel.anchor_top = 0.05
	_root_panel.anchor_right = 0.95
	_root_panel.anchor_bottom = 0.95
	_root_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var psb := StyleBoxFlat.new()
	psb.bg_color = PANEL_BG
	psb.set_corner_radius_all(14)
	psb.set_content_margin_all(0)
	psb.set_border_width_all(1)
	psb.border_color = PANEL_BORDER
	psb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	psb.shadow_size = 12
	_root_panel.add_theme_stylebox_override("panel", psb)
	add_child(_root_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	_root_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# Cabeçalho: título + zoom + botão fechar.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	_title_label = Label.new()
	_title_label.text = "MAPA"
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", TEXT_DARK)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_title_label)

	var zoom_minus := _tool_button("−", "Diminuir zoom")
	zoom_minus.pressed.connect(func() -> void: _zoom_by(1.0 / ZOOM_STEP, Vector2.INF))
	header.add_child(zoom_minus)
	var zoom_plus := _tool_button("+", "Aumentar zoom")
	zoom_plus.pressed.connect(func() -> void: _zoom_by(ZOOM_STEP, Vector2.INF))
	header.add_child(zoom_plus)
	var zoom_reset := _tool_button("⤢", "Restaurar enquadramento")
	zoom_reset.pressed.connect(_reset_view)
	header.add_child(zoom_reset)
	_zoom_label = Label.new()
	_zoom_label.text = "1.0×"
	_zoom_label.custom_minimum_size = Vector2(48, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_zoom_label.add_theme_font_size_override("font_size", 13)
	_zoom_label.add_theme_color_override("font_color", TEXT_MUTED)
	header.add_child(_zoom_label)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "✕  Fechar (M)"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.add_theme_font_size_override("font_size", 14)
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	# Corpo: Área A (mapa) + coluna lateral (Áreas B e C).
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	vbox.add_child(body)
	_body_hbox = body
	body.resized.connect(_recompute_layout)

	# --- Área A: mapa (expand) -------------------------------------------
	_map_area = Control.new()
	_map_area.name = "MapArea"
	_map_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_area.clip_contents = true
	_map_area.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(_map_area)
	_map_area.resized.connect(_recompute_layout)

	var map_bg := PanelContainer.new()
	map_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bgsb := StyleBoxFlat.new()
	bgsb.bg_color = Color(0.88, 0.90, 0.93)
	bgsb.set_corner_radius_all(10)
	bgsb.set_border_width_all(1)
	bgsb.border_color = PANEL_BORDER
	map_bg.add_theme_stylebox_override("panel", bgsb)
	_map_area.add_child(map_bg)

	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	_map_area.add_child(_canvas)

	# --- Coluna lateral: Área B (info) + Área C (legenda) -----------------
	# Largura PROPORCIONAL (~27% da área interna) com limites mínimo/máximo,
	# ajustada em _recompute_layout a partir da largura real do corpo.
	_sidebar = PanelContainer.new()
	_sidebar.name = "Sidebar"
	_sidebar.custom_minimum_size = Vector2(SIDEBAR_MIN_WIDTH, 0)
	_sidebar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar.mouse_filter = Control.MOUSE_FILTER_STOP
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = SIDEBAR_BG
	ssb.set_corner_radius_all(10)
	ssb.set_border_width_all(1)
	ssb.border_color = PANEL_BORDER
	_sidebar.add_theme_stylebox_override("panel", ssb)
	body.add_child(_sidebar)

	var side_margin := MarginContainer.new()
	side_margin.add_theme_constant_override("margin_left", 12)
	side_margin.add_theme_constant_override("margin_top", 12)
	side_margin.add_theme_constant_override("margin_right", 12)
	side_margin.add_theme_constant_override("margin_bottom", 12)
	_sidebar.add_child(side_margin)

	var side_vbox := VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 10)
	side_margin.add_child(side_vbox)

	# Área B — informações do POI.
	_info_panel = PanelContainer.new()
	_info_panel.name = "Info"
	_info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color(1, 1, 1, 0.98)
	isb.set_corner_radius_all(8)
	isb.set_content_margin_all(12)
	isb.set_border_width_all(1)
	isb.border_color = PANEL_BORDER
	_info_panel.add_theme_stylebox_override("panel", isb)
	side_vbox.add_child(_info_panel)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	_info_panel.add_child(iv)

	var iheader := HBoxContainer.new()
	iheader.add_theme_constant_override("separation", 8)
	iv.add_child(iheader)

	_info_icon = Control.new()
	_info_icon.custom_minimum_size = Vector2(30, 30)
	_info_icon.draw.connect(_draw_info_icon)
	iheader.add_child(_info_icon)

	var ih_label := Label.new()
	ih_label.text = "PONTO DE INTERESSE"
	ih_label.add_theme_font_size_override("font_size", 12)
	ih_label.add_theme_color_override("font_color", ACCENT)
	ih_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	iheader.add_child(ih_label)

	_info_title = Label.new()
	_info_title.text = "Selecione um ponto de interesse no mapa."
	_info_title.add_theme_font_size_override("font_size", 17)
	_info_title.add_theme_color_override("font_color", TEXT_DARK)
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(_info_title)

	_info_sub = Label.new()
	_info_sub.text = ""
	_info_sub.add_theme_font_size_override("font_size", 12)
	_info_sub.add_theme_color_override("font_color", TEXT_MUTED)
	_info_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(_info_sub)

	_dest_btn = Button.new()
	_dest_btn.text = "Definir como destino GPS"
	_dest_btn.disabled = true
	_dest_btn.focus_mode = Control.FOCUS_NONE
	_dest_btn.pressed.connect(_on_dest_pressed)
	iv.add_child(_dest_btn)

	_clear_btn = Button.new()
	_clear_btn.text = "Limpar rota"
	_clear_btn.focus_mode = Control.FOCUS_NONE
	_clear_btn.pressed.connect(_on_clear_pressed)
	iv.add_child(_clear_btn)

	# Área C — legenda (ícone + nome + descrição), rolagem própria.
	var legend_header := Label.new()
	legend_header.text = "LEGENDA"
	legend_header.add_theme_font_size_override("font_size", 12)
	legend_header.add_theme_color_override("font_color", ACCENT)
	side_vbox.add_child(legend_header)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_vbox.add_child(scroll)

	_legend_box = VBoxContainer.new()
	_legend_box.name = "Legend"
	_legend_box.add_theme_constant_override("separation", 6)
	_legend_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_legend_box)


func _tool_button(text: String, tooltip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(34, 34)
	b.add_theme_font_size_override("font_size", 18)
	return b


# --------------------------------------------------------------- Layout ---

func _recompute_layout() -> void:
	if _canvas == null or _map_area == null:
		return

	# Largura da coluna lateral proporcional à área interna do corpo, com
	# limites mínimo/máximo (evita ficar estreita demais em telas pequenas ou
	# larga demais em telas grandes). O mapa recebe o restante.
	if _body_hbox != null:
		var inner_w := _body_hbox.size.x
		if inner_w > 1.0:
			var side_w := clampf(inner_w * SIDEBAR_FRACTION,
				SIDEBAR_MIN_WIDTH, SIDEBAR_MAX_WIDTH)
			if not is_equal_approx(_sidebar.custom_minimum_size.x, side_w):
				_sidebar.custom_minimum_size = Vector2(side_w, 0)

	var ms := _map_area.size
	if ms.x <= 1.0 or ms.y <= 1.0:
		return

	# A área do mapa é o retângulo inteiro da Área A (sem sobreposição).
	_map_rect = Rect2(Vector2.ZERO, ms)
	# Se ainda estamos no enquadramento "base" (zoom 1×), recalculamos o span
	# agora que a Área A tem tamanho real. Sem isto, a vista inicial era medida
	# antes do layout e a ilha preenchia a moldura de ponta a ponta (parecia um
	# quadrado). O span depende da proporção da área, então precisa do tamanho.
	if _zoom <= ZOOM_MIN + 0.001:
		_view_span = _base_view_span()
		_view_center = _island_center()
	_clamp_view()
	_rebuild_draw_items()
	_canvas.queue_redraw()


## Define o enquadramento base (zoom 1.0) para caber toda a cidade na Área A.
func _base_view_span() -> float:
	if _data == null or _map_area == null:
		return 1.0
	var ms := _map_area.size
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
			# Margem generosa (18%) para o mar cercar a ilha e a silhueta
			# aparecer como ilha — não preenchendo a moldura como um bloco.
			var margin := maxf(bb.size.x, bb.size.y) * 0.18
			span_x = bb.size.x + margin * 2.0
			span_z = bb.size.y + margin * 2.0
	# Largura de mundo que cabe na largura da área, respeitando o aspecto.
	var span_z_needed := span_z * (ms.x / maxf(1.0, ms.y))
	return maxf(span_x, span_z_needed)


func _world_to_screen(world: Vector2) -> Vector2:
	if _data == null:
		return Vector2.ZERO
	var b := _data.bounds()
	var center := b.get_center()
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


# -------------------------------------------------------------- Abrir/Fechar

func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_fit_to_viewport()
	_refresh_title()
	_refresh_info()
	# O enquadramento depende do tamanho real da Área A (que só existe depois
	# que o layout roda). Recalcula no próximo frame para a ilha já nascer com
	# margem de mar correta.
	_zoom = ZOOM_MIN
	_recompute_layout.call_deferred()
	set_process(true)
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	set_process(false)
	closed.emit()


func is_open() -> bool:
	return _open


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func _process(delta: float) -> void:
	if not _open:
		return
	_redraw_accum += delta
	if _redraw_accum >= 0.1:
		_redraw_accum = 0.0
		_canvas.queue_redraw()


# ---------------------------------------------------------------- Zoom -----

func _reset_view() -> void:
	_zoom = ZOOM_MIN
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


## Aplica um fator de zoom. `focus` (tela) mantém o ponto sob o cursor fixo.
## Use Vector2.INF para zoom centralizado (botões +/-).
func _zoom_by(factor: float, focus: Vector2 = Vector2.INF) -> void:
	if _data == null:
		return
	var has_focus := focus != Vector2.INF
	var base := _base_view_span()
	var new_zoom := clampf(_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(new_zoom, _zoom):
		return
	var world_at_focus := _screen_to_world(focus) if has_focus else _view_center
	_zoom = new_zoom
	_view_span = base / _zoom
	# Mantém o ponto de foco no lugar (zoom ancorado no cursor).
	if has_focus:
		var px_per_m := _map_rect.size.x / maxf(0.0001, _view_span)
		_view_center = world_at_focus - (focus - _map_rect.get_center()) / maxf(0.0001, px_per_m)
	_clamp_view()
	_update_zoom_label()
	_rebuild_draw_items()
	_canvas.queue_redraw()


func _update_zoom_label() -> void:
	if _zoom_label != null:
		_zoom_label.text = "%.1f×" % _zoom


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

	# Rota ativa (laranja), por baixo dos ícones.
	if _gps != null and _gps.is_active():
		var points: PackedVector2Array = _gps.route["points"]
		var screen_pts := PackedVector2Array()
		for p in points:
			screen_pts.append(_world_to_screen(p))
		if screen_pts.size() >= 2:
			_canvas.draw_polyline(screen_pts, ROUTE_COLOR, 4.5, true)

	# POIs / agrupamentos (clustering em zoom afastado).
	for item in _draw_items:
		if item.has("cluster"):
			_draw_cluster(item)
		else:
			_draw_poi(item)

	# Marcador do jogador.
	_draw_player_marker()

	_draw_scale_bar()


func _draw_poi(item: Dictionary) -> void:
	var screen: Vector2 = item["pos"]
	var cat: String = item["cat"]
	var poi: Dictionary = item["poi"]
	var selected := (not _selected.is_empty()
		and int(_selected.get("id", -1)) == int(poi.get("id", -2)))
	# Ícone com tamanho constante em tela (não cresce com o zoom).
	if selected:
		_canvas.draw_circle(screen, POI_ICON_BASE + 5.0, SELECT_COLOR)
	PoiIcons.draw_badge(_canvas, cat, screen, POI_ICON_BASE,
		EstablishmentDefs.icon_color(cat))


func _draw_cluster(item: Dictionary) -> void:
	var screen: Vector2 = item["pos"]
	var count: int = int(item["count"])
	_canvas.draw_circle(screen, POI_ICON_BASE + 3.0, Color(0.10, 0.40, 0.85, 0.92))
	_canvas.draw_arc(screen, POI_ICON_BASE + 3.0, 0, TAU, 24, Color(1, 1, 1, 0.9), 2.0, true)
	_canvas.draw_string(ThemeDB.fallback_font,
		screen + Vector2(-10, 5), str(count),
		HORIZONTAL_ALIGNMENT_CENTER, 20, 13, Color(1, 1, 1))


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
	_canvas.draw_circle(pp, 11.0, Color(1, 1, 1, 0.9))
	var arrow := PackedVector2Array([
		pp + Vector2(0, -11).rotated(-heading),
		pp + Vector2(7, 8).rotated(-heading),
		pp + Vector2(0, 4).rotated(-heading),
		pp + Vector2(-7, 8).rotated(-heading),
	])
	_canvas.draw_colored_polygon(arrow, PLAYER_COLOR)
	_canvas.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2],
		arrow[3], arrow[0]]), Color(0.08, 0.15, 0.30), 1.4, true)


func _draw_scale_bar() -> void:
	var font := ThemeDB.fallback_font
	var px_per_m := _px_per_m()
	var target_px := 120.0
	var metres := 50.0
	for m in [50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0]:
		metres = m
		if m * px_per_m >= target_px:
			break
	var bar_px := metres * px_per_m
	var x0 := _map_rect.end.x - bar_px - 16.0
	var y0 := _map_rect.end.y - 16.0
	var ink := Color(0.2, 0.2, 0.22)
	_canvas.draw_line(Vector2(x0, y0), Vector2(x0 + bar_px, y0), ink, 2.0)
	_canvas.draw_line(Vector2(x0, y0 - 4), Vector2(x0, y0 + 4), ink, 2.0)
	_canvas.draw_line(Vector2(x0 + bar_px, y0 - 4), Vector2(x0 + bar_px, y0 + 4), ink, 2.0)
	_canvas.draw_string(font, Vector2(x0, y0 - 8), "%d m" % int(metres),
		HORIZONTAL_ALIGNMENT_CENTER, bar_px, 11, Color(0.2, 0.2, 0.22, 0.9))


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
	# Contorno da costa (linha mais escura para destacar a silhueta da ilha).
	var outline := screen.duplicate()
	outline.append(screen[0])
	_canvas.draw_polyline(outline, Color(0.35, 0.42, 0.48), 1.6, true)


func _draw_roads() -> void:
	var ppm := _px_per_m()
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var cls := int(road.get("class", CityTypes.RoadClass.STREET))
		# Hierarquia visível no mapa: rodovia (amarela), arterial/avenida
		# (branca mais larga), ruas (branca fina).
		var col := ROAD_COLOR
		if cls == CityTypes.RoadClass.HIGHWAY:
			col = HIGHWAY_COLOR
		elif cls == CityTypes.RoadClass.ARTERIAL or cls == CityTypes.RoadClass.AVENUE:
			col = AVENUE_COLOR
		# Largura da via acompanha o zoom, com mínimo legível.
		var w := clampf(float(road.get("width", 6.0)) * ppm, 0.8, 26.0)
		_canvas.draw_line(_world_to_screen(a), _world_to_screen(b), col, w)


## Ferrovia: linha tracejada escura com "dormentes" curtos, por cima das
## ruas (deixa claro que há passagens de nível).
func _draw_railways() -> void:
	if _data.railways.is_empty():
		return
	var rail_col := Color(0.24, 0.20, 0.16)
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


const DISTRICT_TINT := {
	CityTypes.DistrictKind.CBD: Color(0.85, 0.75, 0.55, 0.12),
	CityTypes.DistrictKind.COMMERCIAL: Color(0.90, 0.70, 0.50, 0.12),
	CityTypes.DistrictKind.RESIDENTIAL_HIGH: Color(0.60, 0.80, 0.60, 0.12),
	CityTypes.DistrictKind.RESIDENTIAL_MID: Color(0.55, 0.75, 0.85, 0.10),
	CityTypes.DistrictKind.RESIDENTIAL_LOW: Color(0.75, 0.70, 0.55, 0.10),
	CityTypes.DistrictKind.INDUSTRIAL: Color(0.70, 0.60, 0.70, 0.12),
	CityTypes.DistrictKind.LEISURE: Color(0.55, 0.85, 0.70, 0.12),
	CityTypes.DistrictKind.SUBURBAN: Color(0.70, 0.78, 0.60, 0.10),
	CityTypes.DistrictKind.EXPANSION: Color(0.80, 0.78, 0.62, 0.10),
}


func _draw_regions() -> void:
	var font := ThemeDB.fallback_font
	for region in _data.regions:
		var r: Rect2 = region["rect"]
		var kind := int(region["kind"])
		var tint: Color = DISTRICT_TINT.get(kind, Color(0, 0, 0, 0))
		if tint.a > 0.0:
			_draw_world_rect(r, tint)
		var c := _world_to_screen(r.get_center())
		if _map_rect.grow(-20.0).has_point(c):
			_canvas.draw_string(font, c + Vector2(-60, 4), String(region.get("name", "")),
				HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color(0.22, 0.24, 0.28, 0.85))


# ----------------------------------------------------- POIs + clustering ---

## Recalcula os itens de desenho (ícones ou agrupamentos) e a lista de hit-test.
func _rebuild_draw_items() -> void:
	_draw_items.clear()
	if _registry == null or _map_rect.size.x <= 1.0:
		return
	# POIs visíveis no retângulo atual.
	var visible: Array[Dictionary] = []
	for poi in _registry.all():
		var pos: Vector3 = poi["pos"]
		var screen := _world_to_screen(Vector2(pos.x, pos.z))
		if not _map_rect.grow(8.0).has_point(screen):
			continue
		visible.append({"pos": screen, "cat": String(poi.get("category", "")), "poi": poi})

	# Acima do limiar de zoom: sem clustering (todos individuais).
	if _zoom > CLUSTER_MAX_ZOOM:
		_draw_items = visible
		return

	# Clustering por proximidade em tela (greedy simples e determinístico).
	var used := {}
	var clusters: Array[Dictionary] = []
	for i in visible.size():
		if used.has(i):
			continue
		var base: Dictionary = visible[i]
		var members: Array[int] = [i]
		used[i] = true
		var bp: Vector2 = base["pos"]
		for j in range(i + 1, visible.size()):
			if used.has(j):
				continue
			if (visible[j]["pos"] as Vector2).distance_to(bp) <= CLUSTER_DIST:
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
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_select_at(mb.position)


func _select_at(pos: Vector2) -> void:
	var best: Dictionary = {}
	var best_d := POI_HIT_RADIUS * POI_HIT_RADIUS
	for item in _draw_items:
		if item.has("cluster"):
			# Clicar num agrupamento aproxima o mapa nele.
			if (item["pos"] as Vector2).distance_squared_to(pos) < best_d:
				_zoom_by(ZOOM_STEP * 1.2, item["pos"])
				return
			continue
		var d: float = (item["pos"] as Vector2).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = item
	if best.is_empty():
		_selected = {}
	else:
		_selected = best["poi"]
	_refresh_info()
	_canvas.queue_redraw()


func _refresh_info() -> void:
	if _info_title == null:
		return
	if _selected.is_empty():
		_info_title.text = "Selecione um ponto de interesse no mapa."
		_info_sub.text = "Clique num ícone para ver detalhes e traçar a rota."
		_dest_btn.disabled = true
		_clear_btn.disabled = true
		if _info_icon != null:
			_info_icon.queue_redraw()
		return
	_info_title.text = String(_selected.get("name", ""))
	var cat := String(_selected.get("category", ""))
	var district := int(_selected.get("district", 0))
	var lines := PackedStringArray()
	lines.append(EstablishmentDefs.label(cat))
	var desc := EstablishmentDefs.description(cat)
	if not desc.is_empty():
		lines.append(desc)
	lines.append("Região: %s" % CityTypes.district_label(district))
	_info_sub.text = "\n".join(lines)
	_dest_btn.disabled = false
	_clear_btn.disabled = false
	if _info_icon != null:
		_info_icon.queue_redraw()


func _draw_info_icon() -> void:
	if _info_icon == null:
		return
	if _selected.is_empty():
		return
	var cat := String(_selected.get("category", ""))
	PoiIcons.draw_badge(_info_icon, cat, _info_icon.size * 0.5, 13.0,
		EstablishmentDefs.icon_color(cat))


func _on_dest_pressed() -> void:
	if _selected.is_empty():
		return
	destination_requested.emit(_selected)


func _on_clear_pressed() -> void:
	route_cleared.emit()
	_selected = {}
	_refresh_info()
	if _canvas != null:
		_canvas.queue_redraw()


# ------------------------------------------------------------- Legenda -----

func _build_legend() -> void:
	if _legend_box == null:
		return
	for child in _legend_box.get_children():
		child.queue_free()
	if _registry == null:
		return
	for cat in _registry.categories_present():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.custom_minimum_size = Vector2(0, 24)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(22, 22)
		var cat_copy := cat
		icon.draw.connect(func() -> void:
			PoiIcons.draw_badge(icon, cat_copy, Vector2(11, 11), 9.0,
				EstablishmentDefs.icon_color(cat_copy)))
		row.add_child(icon)

		var text_col := VBoxContainer.new()
		text_col.add_theme_constant_override("separation", 0)
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_col)

		var lbl := Label.new()
		lbl.text = EstablishmentDefs.label(cat)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", TEXT_DARK)
		lbl.clip_text = true
		text_col.add_child(lbl)

		var desc := EstablishmentDefs.description(cat)
		if not desc.is_empty():
			var dlbl := Label.new()
			dlbl.text = desc
			dlbl.add_theme_font_size_override("font_size", 10)
			dlbl.add_theme_color_override("font_color", TEXT_MUTED)
			dlbl.clip_text = true
			text_col.add_child(dlbl)

		_legend_box.add_child(row)


func select_poi(poi: Dictionary) -> void:
	_selected = poi
	_refresh_info()
	if _canvas != null:
		_canvas.queue_redraw()
