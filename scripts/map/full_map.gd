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
## O mapa tem VIEWPORT próprio ao lado de uma coluna reservada (DESTINO, filtros,
## controles, zoom/fechar); sobre o mapa ficam só o bairro, a escala e o cartão.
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

# --- Paleta da interface do mapa (painéis escuros translúcidos) ----------------
const HUD_BG := UiTheme.MAP_PANEL
const HUD_TEXT := UiTheme.TEXT
const HUD_MUTED := UiTheme.TEXT_MUTED
const HUD_LINE := UiTheme.MAP_PANEL_BORDER
## Ação/destaque (seleção, chamada do cartão, distâncias da lista): laranja.
const HUD_ACCENT := UiTheme.ORANGE
const HUD_INFO := UiTheme.SKY
## Fundo da coluna lateral (atrás dos blocos).
const SIDE_BG := UiTheme.BLACK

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
## Coluna lateral reservada: largura normal, estreita (< NARROW_BELOW px de
## janela) e, abaixo de BAND_BELOW px, uma faixa sob o mapa com BAND_H de altura.
const SIDE_W := 264.0
const SIDE_W_NARROW := 232.0
const NARROW_BELOW := 900.0
const BAND_BELOW := 640.0
const BAND_H := 196.0
const SIDE_PAD := 12.0
## Tabela de controles: largura do botão de comando e altura de cada linha.
const KEY_W := 84.0
const ROW_H := 24.0
## Faixa inferior (janela estreita): chips mais estreitos e LUGARES mais largo.
const KEY_W_BAND := 66.0
const PLACES_MIN_W_BAND := 176.0
const KEY_BG := UiTheme.CHIP
## Lista de LUGARES: no máximo N linhas; recalcula se o jogador andar > 5 m.
const PLACES_MAX := 50
const PLACES_MOVE_M := 5.0
const PLACES_CHECK_S := 0.5
## Zoom mínimo ao escolher um lugar da lista (para poder centralizar nele).
const PLACE_FOCUS_ZOOM := 2.5
## Pegadas dos prédios só a partir desta escala (px por metro), e só as da tela.
const BUILDINGS_MIN_PX_PER_M := 1.2
## Traços de faixa só a partir desta escala (px por metro).
const LANES_MIN_PX_PER_M := 1.5

var _data: CityMapData
var _registry: PoiRegistry
var _gps: GpsRouter
var _player: Node3D
var _marks: MapMarkings
## Prédios desenhados no último quadro (diagnóstico/testes).
var buildings_drawn: int = 0
## Traços de faixa desenhados no último quadro (diagnóstico/testes).
var lane_marks_drawn: int = 0

# Nós da interface.
var _clip: Control                  # viewport do mapa: recorta o desenho à área cartográfica
var _canvas: Control
var _hud: Control
var _title_panel: PanelContainer
var _title_label: Label
var _side: PanelContainer           # coluna lateral reservada (ou faixa inferior)
var _side_box: BoxContainer
var _dest_panel: PanelContainer
var _dest_dist: Label
var _dest_time: Label
var _top_right: HBoxContainer       # cabeçalho da coluna: zoom + fechar
var _zoom_label: Label
var _close_btn: Button
var _header: PanelContainer         # bloco do cabeçalho (zoom + fechar)
var _filter_panel: Control          # chips de categoria (dentro de LUGARES)
var _filter_flow: HFlowContainer
var _places: PanelContainer         # bloco LUGARES
var _search: LineEdit
var _places_list: VBoxContainer
var _places_pos: Vector3 = Vector3.INF
var _places_accum: float = 0.0
var _controls: PanelContainer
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
	_marks = MapMarkings.new()
	_marks.setup(data, gps.lanes() if gps != null else null)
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
	# Viewport do mapa: recorta o desenho à área cartográfica. O canvas dentro
	# dele usa coordenadas da tela inteira (a origem é compensada em
	# `_recompute_layout`), então a projeção e a entrada não mudam.
	_clip = Control.new()
	_clip.name = "MapViewport"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_exited.connect(_on_canvas_mouse_exited)
	_clip.add_child(_canvas)

	# Coluna lateral: cabeçalho (zoom/fechar), DESTINO, filtros e controles.
	_side = PanelContainer.new()
	_side.name = "SideColumn"
	_side.mouse_filter = Control.MOUSE_FILTER_STOP
	var side_sb := StyleBoxFlat.new()
	side_sb.bg_color = SIDE_BG
	side_sb.border_width_left = 1
	side_sb.border_width_top = 1
	side_sb.border_color = HUD_LINE
	side_sb.content_margin_left = SIDE_PAD
	side_sb.content_margin_right = SIDE_PAD
	side_sb.content_margin_top = SIDE_PAD
	side_sb.content_margin_bottom = SIDE_PAD
	_side.add_theme_stylebox_override("panel", side_sb)
	add_child(_side)
	_side_box = BoxContainer.new()
	_side_box.name = "SideBox"
	_side_box.vertical = true
	_side_box.add_theme_constant_override("separation", 8)
	_side_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.add_child(_side_box)

	# Camada da HUD sobre o mapa: só o nome do bairro e o cartão.
	_hud = Control.new()
	_hud.name = "Hud"
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	_build_title()
	_build_top_right()
	_build_dest_panel()
	_build_places()
	_build_controls()
	_build_card()


static func _box_style(bg: Color, margin_h: float = 14.0, margin_v: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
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


## Bloco da coluna lateral: escuro translúcido, cantos de 12 px, borda
## discreta e margens iguais. TODOS os blocos usam este estilo e a largura da
## coluna (mesma borda esquerda e direita).
static func _block_style() -> StyleBoxFlat:
	var sb := _box_style(HUD_BG, 12.0, 8.0)
	sb.set_corner_radius_all(12)
	return sb


func _make_block(node_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.add_theme_stylebox_override("panel", _block_style())
	return p


func _build_title() -> void:
	_title_panel = PanelContainer.new()
	_title_panel.name = "Title"
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _box_style(HUD_BG, 16.0, 8.0)
	sb.set_corner_radius_all(10)
	sb.border_width_left = 4
	sb.border_color = UiTheme.PURPLE
	_title_panel.add_theme_stylebox_override("panel", sb)
	_title_label = _make_label("MAPA", 22, HUD_TEXT)
	_title_panel.add_child(_title_label)
	_hud.add_child(_title_panel)   # posicionado em `_recompute_layout` (canto do mapa)


## Painel DESTINO: título, pino vermelho, distância em roxo, tempo com ícone azul.
func _build_dest_panel() -> void:
	_dest_panel = _make_block("DestinationPanel")
	_dest_panel.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dest_panel.add_child(col)
	var title := _make_label("DESTINO", 12, HUD_MUTED)
	title.name = "DestinationTitle"
	col.add_child(title)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row1)
	row1.add_child(_icon_control("PinIcon", Vector2(22, 30), _draw_pin_icon))
	_dest_dist = _make_label("", 30, UiTheme.PURPLE)
	_dest_dist.name = "DestinationDistance"
	row1.add_child(_dest_dist)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row2)
	row2.add_child(_icon_control("WalkIcon", Vector2(22, 24), _draw_walk_icon))
	_dest_time = _make_label("", 14, HUD_TEXT)
	_dest_time.name = "DestinationTime"
	row2.add_child(_dest_time)
	_side_box.add_child(_dest_panel)


func _icon_control(node_name: String, min_size: Vector2, painter: Callable) -> Control:
	var c := Control.new()
	c.name = node_name
	c.custom_minimum_size = min_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: painter.call(c))
	return c


## Ícone de localização (o pino vermelho do destino).
func _draw_pin_icon(c: Control) -> void:
	var poly := PackedVector2Array([Vector2(11, 28), Vector2(3, 14), Vector2(19, 14)])
	c.draw_circle(Vector2(11, 10), 8.0, MapStyle.DESTINATION)
	c.draw_colored_polygon(poly, MapStyle.DESTINATION)
	c.draw_circle(Vector2(11, 10), 3.2, Color(1, 1, 1))


## Ícone de caminhada (azul-claro, cor do jogador).
func _draw_walk_icon(c: Control) -> void:
	var col := MapStyle.PLAYER_OUTLINE
	c.draw_circle(Vector2(12, 4.5), 3.2, col)
	c.draw_line(Vector2(12, 8), Vector2(11, 15), col, 2.6, true)
	c.draw_line(Vector2(11, 15), Vector2(7, 22), col, 2.6, true)
	c.draw_line(Vector2(11, 15), Vector2(16, 21), col, 2.6, true)
	c.draw_line(Vector2(12, 9.5), Vector2(7, 13), col, 2.4, true)
	c.draw_line(Vector2(12, 9.5), Vector2(17, 13), col, 2.4, true)


## Ícone de lupa (campo de busca).
func _draw_search_icon(c: Control) -> void:
	c.draw_arc(Vector2(8, 8), 5.5, 0.0, TAU, 20, HUD_MUTED, 1.8, true)
	c.draw_line(Vector2(12, 12), Vector2(17, 17), HUD_MUTED, 2.2, true)


func _build_top_right() -> void:
	_header = _make_block("HeaderBlock")
	_top_right = HBoxContainer.new()
	_top_right.name = "Header"
	_top_right.add_theme_constant_override("separation", 8)
	_top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_top_right)
	_zoom_label = _make_label("1.0×", 15, HUD_TEXT)
	_zoom_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_top_right.add_child(_zoom_label)
	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "✕"
	_close_btn.tooltip_text = "Fechar (M)"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.custom_minimum_size = Vector2(36, 30)
	_close_btn.add_theme_font_size_override("font_size", 16)
	_close_btn.add_theme_color_override("font_color", HUD_TEXT)
	_close_btn.add_theme_color_override("font_hover_color", UiTheme.PURPLE)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := _box_style(UiTheme.CHIP if st == "hover" else Color(0, 0, 0, 0), 8.0, 2.0)
		sb.border_color = HUD_LINE
		_close_btn.add_theme_stylebox_override(st, sb)
	_close_btn.pressed.connect(close)
	_top_right.add_child(_close_btn)
	_side_box.add_child(_header)


## Bloco LUGARES: título, busca, chips de categoria (filtram mapa E lista) e a
## lista dos lugares do mais perto ao mais longe. Clicar num lugar marca o
## destino e centraliza o mapa nele.
func _build_places() -> void:
	_places = _make_block("Places")
	_places.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_places.size_flags_stretch_ratio = 1.4
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_places.add_child(col)
	var title := _make_label("LUGARES", 16, HUD_TEXT)
	title.name = "PlacesTitle"
	col.add_child(title)
	_search = LineEdit.new()
	_search.name = "PlacesSearch"
	_search.placeholder_text = "Pesquisar…"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 32)
	_search.add_theme_font_size_override("font_size", 13)
	_search.add_theme_color_override("font_color", HUD_TEXT)
	_search.add_theme_color_override("font_placeholder_color", HUD_MUTED)
	_search.add_theme_color_override("caret_color", HUD_TEXT)
	for st in ["normal", "focus", "read_only"]:
		var sb := _box_style(Color(0, 0, 0, 0.35), 30.0, 4.0)
		sb.content_margin_left = 30.0
		sb.border_color = UiTheme.PURPLE if st == "focus" else HUD_LINE
		_search.add_theme_stylebox_override(st, sb)
	var lens := _icon_control("SearchIcon", Vector2(18, 18), _draw_search_icon)
	lens.position = Vector2(8, 7)
	_search.add_child(lens)
	_search.text_changed.connect(func(_t: String) -> void: _refresh_places())
	col.add_child(_search)
	# Chips de categoria (os antigos filtros), escondidos na faixa inferior.
	_filter_panel = VBoxContainer.new()
	_filter_panel.name = "Filters"
	_filter_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_filter_panel)
	_filter_flow = HFlowContainer.new()
	_filter_flow.add_theme_constant_override("h_separation", 6)
	_filter_flow.add_theme_constant_override("v_separation", 6)
	_filter_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_panel.add_child(_filter_flow)
	var scroll := ScrollContainer.new()
	scroll.name = "PlacesScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 0)
	col.add_child(scroll)
	_places_list = VBoxContainer.new()
	_places_list.name = "PlacesList"
	_places_list.add_theme_constant_override("separation", 2)
	_places_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_places_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_places_list)
	_side_box.add_child(_places)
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
		chip.custom_minimum_size = Vector2(0, 30)
		chip.add_theme_font_size_override("font_size", 12)
		chip.add_theme_color_override("font_color", HUD_TEXT)
		chip.add_theme_color_override("font_hover_color", HUD_TEXT)
		chip.add_theme_color_override("font_pressed_color", HUD_TEXT)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := _box_style(UiTheme.CHIP if st == "hover" else Color(0, 0, 0, 0.30), 10.0, 4.0)
			sb.set_corner_radius_all(15)
			sb.content_margin_left = 32.0
			chip.add_theme_stylebox_override(st, sb)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(22, 22)
		icon.position = Vector2(6, 4)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cat_copy: String = cat
		icon.draw.connect(func() -> void:
			PoiIcons.draw_badge(icon, cat_copy, Vector2(11, 11), 8.5,
				EstablishmentDefs.icon_color(cat_copy)))
		chip.add_child(icon)
		chip.pressed.connect(toggle_category.bind(cat_copy))
		_filter_flow.add_child(chip)
	_sync_filter_chips()
	_refresh_places()
	_recompute_layout.call_deferred()


func _sync_filter_chips() -> void:
	if _filter_flow == null:
		return
	for chip in _filter_flow.get_children():
		var cat := String(chip.name).trim_prefix("Chip_")
		(chip as Control).modulate = Color(1, 1, 1, 0.42 if _hidden.has(cat) else 1.0)


## Texto sem acentos e em minúsculas (busca de lugares).
const _FOLD := {"á": "a", "à": "a", "â": "a", "ã": "a", "ä": "a", "é": "e", "è": "e",
	"ê": "e", "ë": "e", "í": "i", "ì": "i", "î": "i", "ï": "i", "ó": "o", "ò": "o",
	"ô": "o", "õ": "o", "ö": "o", "ú": "u", "ù": "u", "û": "u", "ü": "u", "ç": "c",
	"ñ": "n"}


static func fold_text(text: String) -> String:
	var t := text.to_lower()
	for k in _FOLD:
		t = t.replace(k, _FOLD[k])
	return t


## Lugares da lista, na ordem mostrada: categorias visíveis, nome contendo a
## busca (sem acento/caixa), do mais perto ao mais longe, até PLACES_MAX.
func places_listed() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _registry == null:
		return out
	var query := fold_text(_search.text.strip_edges()) if _search != null else ""
	for poi in _registry.sorted_by_distance(_player_pos3(), _registry.count()):
		if _hidden.has(String(poi.get("category", ""))):
			continue
		if query != "" and not fold_text(_registry.label_for(poi)).contains(query) \
				and not fold_text(String(poi.get("name", ""))).contains(query):
			continue
		out.append(poi)
		if out.size() >= PLACES_MAX:
			break
	return out


## Reconstrói as linhas da lista de LUGARES.
func _refresh_places() -> void:
	if _places_list == null:
		return
	_places_pos = _player_pos3()
	_places_accum = 0.0
	for child in _places_list.get_children():
		_places_list.remove_child(child)
		child.queue_free()
	var items := places_listed()
	if items.is_empty():
		var none := _make_label("Nenhum lugar encontrado", 13, HUD_MUTED)
		none.name = "PlacesEmpty"
		_places_list.add_child(none)
		return
	for poi in items:
		_places_list.add_child(_place_row(poi))


func _place_row(poi: Dictionary) -> Button:
	var row := Button.new()
	row.name = "Place_%d" % int(poi.get("id", -1))
	row.focus_mode = Control.FOCUS_NONE
	row.flat = false
	row.custom_minimum_size = Vector2(0, 34)
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := _box_style(UiTheme.CHIP if st == "hover" else Color(0, 0, 0, 0), 6.0, 2.0)
		sb.set_border_width_all(0)
		row.add_theme_stylebox_override(st, sb)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 6.0
	box.offset_right = -6.0
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	var cat := String(poi.get("category", ""))
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void:
		PoiIcons.draw_badge(icon, cat, Vector2(11, 11), 8.5, EstablishmentDefs.icon_color(cat)))
	box.add_child(icon)
	var name_l := _make_label(String(poi.get("name", _registry.label_for(poi))), 14, HUD_TEXT)
	name_l.name = "Name"
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.size_flags_vertical = Control.SIZE_FILL
	box.add_child(name_l)
	var dot := _make_label("•", 14, HUD_ACCENT)
	dot.name = "Dot"
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.size_flags_vertical = Control.SIZE_FILL
	box.add_child(dot)
	var p3: Vector3 = poi["pos"]
	var here := _player_pos3()
	var dist := Vector2(p3.x - here.x, p3.z - here.z).length()
	var dist_l := _make_label(MapStyle.format_distance(dist), 13, HUD_MUTED)
	dist_l.name = "Distance"
	dist_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dist_l.size_flags_vertical = Control.SIZE_FILL
	box.add_child(dist_l)
	row.pressed.connect(choose_place.bind(poi))
	return row


## Escolhe um lugar da lista: vira o destino, o mapa centraliza nele e o cartão
## abre (como marcar pelo cartão).
func choose_place(poi: Dictionary) -> void:
	if _search != null and _search.has_focus():
		_search.release_focus()
	var p3: Vector3 = poi["pos"]
	_inertia = Vector2.ZERO
	# Com a cidade inteira à vista não há como centralizar: aproxima antes.
	if _zoom < PLACE_FOCUS_ZOOM:
		_zoom_target = PLACE_FOCUS_ZOOM
		_apply_zoom(PLACE_FOCUS_ZOOM, Vector2.INF)
	_view_center = Vector2(p3.x, p3.z)
	_clamp_view()
	destination_requested.emit(poi)
	select_poi(poi)
	_update_destination()
	_rebuild_draw_items()
	if _canvas != null:
		_canvas.queue_redraw()


## O campo de busca está com o foco (teclas vão para ele, não para o mapa)?
func search_has_focus() -> bool:
	return _search != null and _search.has_focus()


## Lista de comandos: cada linha é um chip escuro de largura fixa (tecla), uma
## barrinha vertical e a ação em branco. Sem cabeçalho.
func _build_controls() -> void:
	_controls = _make_block("Controls")
	var col := VBoxContainer.new()
	col.name = "Rows"
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.add_child(col)
	for pair in [["CLIQUE", "Marcar destino"], ["DIREITO", "Limpar destino"],
			["SCROLL", "Zoom"], ["ARRASTAR", "Mover mapa"]]:
		col.add_child(_control_row(pair[0], pair[1]))
	_side_box.add_child(_controls)


func _control_row(key: String, action: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Row_%s" % key
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := PanelContainer.new()
	chip.name = "Key"
	chip.custom_minimum_size = Vector2(KEY_W, ROW_H)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = KEY_BG
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(1)
	sb.border_color = HUD_LINE
	chip.add_theme_stylebox_override("panel", sb)
	var kl := _make_label(key, 11, HUD_TEXT)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	kl.add_theme_constant_override("outline_size", 1)
	kl.add_theme_color_override("font_outline_color", HUD_TEXT)
	chip.add_child(kl)
	row.add_child(chip)
	var bar := ColorRect.new()
	bar.name = "Bar"
	bar.color = UiTheme.CHIP_BAR
	bar.custom_minimum_size = Vector2(2, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var al := _make_label(action, 13, HUD_TEXT)
	al.name = "Action"
	al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	al.size_flags_vertical = Control.SIZE_FILL
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(al)
	return row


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
	# Viewport do mapa + área reservada: coluna à direita; abaixo de BAND_BELOW px
	# de largura, uma faixa sob o mapa. O mapa nunca ocupa a área da interface.
	var band := size.x < BAND_BELOW
	_side_box.vertical = not band
	_filter_panel.visible = not band
	# Faixa inferior estreita: o cabeçalho fica só com o ✕ e as margens encolhem.
	_zoom_label.visible = not band
	var pad := SIDE_PAD * (0.6 if band else 1.0)
	var side_sb := _side.get_theme_stylebox("panel") as StyleBoxFlat
	side_sb.content_margin_left = pad
	side_sb.content_margin_right = pad
	side_sb.content_margin_top = pad
	side_sb.content_margin_bottom = pad
	_side_box.add_theme_constant_override("separation", 6 if band else 8)
	_places.custom_minimum_size.x = PLACES_MIN_W_BAND if band else 0.0
	for row in _controls.find_children("Row_*", "HBoxContainer", true, false):
		var key := (row as Node).get_node("Key") as Control
		key.custom_minimum_size.x = KEY_W_BAND if band else KEY_W
		(row as HBoxContainer).add_theme_constant_override("separation", 6 if band else 10)
	if band:
		var bh := minf(maxf(BAND_H, _side.get_combined_minimum_size().y), size.y * 0.6)
		_map_rect = Rect2(Vector2.ZERO, Vector2(size.x, size.y - bh))
		_side.position = Vector2(0.0, size.y - bh)
		_side.size = Vector2(size.x, bh)
	else:
		var sw := maxf(SIDE_W_NARROW if size.x < NARROW_BELOW else SIDE_W,
			_side.get_combined_minimum_size().x)
		_map_rect = Rect2(Vector2.ZERO, Vector2(size.x - sw, size.y))
		_side.position = Vector2(size.x - sw, 0.0)
		_side.size = Vector2(sw, size.y)
	_clip.position = _map_rect.position
	_clip.size = _map_rect.size
	_canvas.position = -_map_rect.position
	_canvas.size = size
	if _title_panel != null:
		_title_panel.position = _map_rect.position + Vector2(HUD_MARGIN, HUD_MARGIN)
	# Se ainda estamos no enquadramento "base" (zoom 1×), recalculamos o span
	# agora que a área tem tamanho real: ele depende da proporção da janela.
	if _zoom <= ZOOM_MIN + 0.001:
		_view_span = _base_view_span()
		_view_center = _island_center()
	_clamp_view()
	_rebuild_draw_items()
	_canvas.queue_redraw()


## Retângulo (tela) da área cartográfica (o viewport do mapa).
func map_viewport_rect() -> Rect2:
	return _map_rect


## Retângulo (tela) da coluna lateral reservada (ou da faixa inferior).
func side_rect() -> Rect2:
	if _side == null:
		return Rect2()
	return Rect2(_side.position, _side.size)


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
	var pairs := [["title", _title_panel], ["destination", _dest_panel], ["header", _header],
		["places", _places], ["controls", _controls]]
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
	if _search != null:
		_search.text = ""
	_refresh_places()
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
	_update_destination()
	# O enquadramento depende do tamanho real da janela (o layout só existe
	# depois que roda). Recalcula no próximo frame.
	_recompute_layout.call_deferred()
	set_process(true)
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	if search_has_focus():
		_search.release_focus()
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
	if search_has_focus():
		_search.release_focus()
		return true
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
	# Lista de LUGARES: distâncias valem para onde o jogador está.
	_places_accum += delta
	if _places_accum >= PLACES_CHECK_S:
		_places_accum = 0.0
		var here := _player_pos3()
		if _places_pos == Vector3.INF or here.distance_to(_places_pos) > PLACES_MOVE_M:
			_refresh_places()
	_redraw_accum += delta
	if animating or _dragging or _redraw_accum >= 0.1:
		_redraw_accum = 0.0
		_update_destination()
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
	if not _open or search_has_focus():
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
	_draw_buildings()
	_draw_roads()
	_draw_lane_marks()
	_draw_railways()

	# Rota ativa (azul com brilho), por baixo dos nomes e ícones.
	var route_active := _gps != null and _gps.is_active()
	if route_active:
		# Só o trecho ainda à frente (como no minimapa): começa no jogador. A linha
		# sólida corre na faixa; os conectores até a pista/porta são tracejados.
		# Camadas: brilho translúcido, contorno, azul e um filete claro no meio.
		var parts := _gps.display_parts(_player_pos3())
		var lane_px := _to_screen(parts["lane"])
		if lane_px.size() >= 2:
			_canvas.draw_polyline(lane_px, MapStyle.ROUTE_GLOW, 12.0, true)
			_canvas.draw_polyline(lane_px, MapStyle.ROUTE_OUTLINE, 7.0, true)
			_canvas.draw_polyline(lane_px, ROUTE_COLOR, 4.5, true)
			_canvas.draw_polyline(lane_px, MapStyle.ROUTE_CORE, 1.5, true)
		for k in ["start_connector", "end_connector"]:
			var conn := _to_screen(parts[k])
			for i in range(1, conn.size()):
				_canvas.draw_dashed_line(conn[i - 1], conn[i], MapStyle.ROUTE_OUTLINE, 5.0, 7.0, true, true)
				_canvas.draw_dashed_line(conn[i - 1], conn[i], ROUTE_COLOR, 3.0, 7.0, true, true)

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
		_canvas.draw_circle(screen, POI_ICON_BASE + 8.0, Color(UiTheme.SKY, 0.25))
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
	_canvas.draw_line(icon + dir * (POI_ICON_BASE + 6.0), edge, HUD_TEXT, 2.0, true)


func _draw_cluster(item: Dictionary) -> void:
	var screen: Vector2 = item["pos"]
	var count: int = int(item["count"])
	_canvas.draw_circle(screen, POI_ICON_BASE + 3.0, Color(1, 1, 1, 0.96))
	_canvas.draw_arc(screen, POI_ICON_BASE + 3.0, 0, TAU, 24, UiTheme.SKY, 2.0, true)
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
	# Mesmo marcador do minimapa: halo azul + seta arredondada branca apontando
	# para a frente do personagem (norte para cima: frente = (−sin h, −cos h)).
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
	var ink := HUD_TEXT
	_canvas.draw_line(Vector2(x0, y0), Vector2(x0 + bar_px, y0), ink, 2.0)
	_canvas.draw_line(Vector2(x0, y0 - 4), Vector2(x0, y0 + 4), ink, 2.0)
	_canvas.draw_line(Vector2(x0 + bar_px, y0 - 4), Vector2(x0 + bar_px, y0 + 4), ink, 2.0)
	_canvas.draw_string(font, Vector2(r.position.x, y0 - 8), "%d m" % int(spec["metres"]),
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color(HUD_TEXT, 0.9))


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


## Retângulo do mundo (plano XZ) visível no viewport do mapa.
func view_world_rect() -> Rect2:
	var ppm := maxf(0.0001, _px_per_m())
	return Rect2(_screen_to_world(_map_rect.position), _map_rect.size / ppm)


## Pegadas planas dos prédios: só com zoom suficiente e só as que estão na tela
## (grade de baldes do MapMarkings). Borda sutil + preenchimento.
func _draw_buildings() -> void:
	buildings_drawn = 0
	if _marks == null or _px_per_m() < BUILDINGS_MIN_PX_PER_M:
		return
	for r in _marks.buildings_in(view_world_rect()):
		var a := _world_to_screen(r.position)
		var b := _world_to_screen(r.end)
		var sr := Rect2(a, b - a).abs()
		_canvas.draw_rect(sr, MapStyle.BUILDING_EDGE, true)
		if sr.size.x > 3.0 and sr.size.y > 3.0:
			_canvas.draw_rect(sr.grow(-1.0), MapStyle.BUILDING, true)
		buildings_drawn += 1


## Traços de faixa (tracejado branco) e linhas centrais, só com zoom suficiente.
func _draw_lane_marks() -> void:
	lane_marks_drawn = 0
	var ppm := _px_per_m()
	if _marks == null or ppm < LANES_MIN_PX_PER_M:
		return
	var view := view_world_rect().grow(4.0)
	var width := clampf(ppm * 0.18, 1.0, 2.5)
	for pair in [[_marks.dashes, MapStyle.LANE_DASH], [_marks.centre_lines, MapStyle.LANE_CENTRE]]:
		var pts := PackedVector2Array()
		for seg in pair[0]:
			var p: Vector2 = seg[0]
			var q: Vector2 = seg[1]
			if not view.has_point(p) and not view.has_point(q) \
					and not Rect2(p, Vector2.ZERO).expand(q).intersects(view):
				continue
			pts.append(_world_to_screen(p))
			pts.append(_world_to_screen(q))
		if pts.size() >= 2:
			_canvas.draw_multiline(pts, pair[1], width)
			lane_marks_drawn += pts.size() / 2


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
	if search_has_focus():
		_search.release_focus()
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
	_refresh_places()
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
	_update_destination()


## Remove o destino e a rota (botão direito). Sem destino, não faz nada.
func clear_destination() -> void:
	if _gps == null or not _gps.is_active():
		return
	route_cleared.emit()
	_update_destination()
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
	_update_destination()
	return true


## Pontos do mundo (plano XZ) → tela.
func _to_screen(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(_world_to_screen(p))
	return out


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


## Atualiza o painel DESTINO (distância restante e tempo a pé).
func _update_destination() -> void:
	if _dest_panel == null:
		return
	if _gps == null or not _gps.is_active():
		_dest_panel.visible = false
		return
	var dist := _gps.remaining_distance(_player_pos3()) if _player != null \
		and is_instance_valid(_player) else float(_gps.route.get("distance_m", 0.0))
	_dest_dist.text = MapStyle.format_distance(dist)
	_dest_time.text = MapStyle.format_walk_time(dist / GpsRouter.WALK_SPEED)
	_dest_panel.visible = true
