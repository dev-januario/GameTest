extends Control
class_name FullMap
## Mapa completo da cidade (tecla M).
##
## Não é um screenshot da câmera: é uma REPRESENTAÇÃO 2D própria, desenhada a
## partir dos dados geográficos (CityMapData) — água, quadras, regiões, vias e
## POIs. Assim o mapa funciona mesmo com a cidade descarregada pelo streaming.
##
## Interação:
##  - abre em popup sobre o jogo, libera o cursor (sem sair da janela);
##  - clicar num estabelecimento o seleciona, mostra nome/categoria e permite
##    defini-lo como destino do GPS;
##  - a rota ativa aparece em laranja; o jogador, como seta visível;
##  - fecha com M ou pelo botão "Fechar", devolvendo o cursor ao jogo.

signal closed
signal destination_requested(poi: Dictionary)
signal route_cleared

const WATER_COLOR := Color(0.55, 0.70, 0.80)
const RIVER_COLOR := Color(0.50, 0.66, 0.78)
const SAND_COLOR := Color(0.90, 0.85, 0.68)
const BG_COLOR := Color(0.80, 0.80, 0.78)
const ROAD_COLOR := Color(0.62, 0.63, 0.64)
const HIGHWAY_COLOR := Color(0.48, 0.49, 0.51)
const ROUTE_COLOR := Color(1.0, 0.55, 0.12)
const PLAYER_COLOR := Color(0.98, 0.98, 1.0)
const SELECT_COLOR := Color(1.0, 0.85, 0.30)
const PANEL_BG := Color(0.06, 0.07, 0.09, 0.94)

var _data: CityMapData
var _registry: PoiRegistry
var _gps: GpsRouter
var _player: Node3D

var _canvas: Control
var _info_panel: PanelContainer
var _info_title: Label
var _info_sub: Label
var _dest_btn: Button
var _clear_btn: Button
var _legend_box: VBoxContainer
var _close_btn: Button

var _map_rect: Rect2 = Rect2()
var _scale: float = 1.0
var _origin: Vector2 = Vector2.ZERO
var _selected: Dictionary = {}
var _poi_screen: Array[Dictionary] = []   # {pos, cat, poi}
var _open: bool = false
var _redraw_accum: float = 0.0

const POI_HIT_RADIUS := 12.0


func setup(data: CityMapData, registry: PoiRegistry, gps: GpsRouter, player: Node3D) -> void:
	_data = data
	_registry = registry
	_gps = gps
	_player = player
	if _canvas != null:
		_build_legend()
		_canvas.queue_redraw()


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	# Fundo escurecido.
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# Área do mapa (desenho próprio).
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.resized.connect(_recompute_layout)
	add_child(_canvas)

	# Painel de detalhes (canto superior direito).
	_info_panel = PanelContainer.new()
	_info_panel.name = "Info"
	_info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	sb.border_width_left = 2
	sb.border_color = Color(0.62, 0.86, 1.0, 0.8)
	_info_panel.add_theme_stylebox_override("panel", sb)
	add_child(_info_panel)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	_info_panel.add_child(iv)

	var header := Label.new()
	header.text = "MAPA DA CIDADE"
	header.add_theme_font_size_override("font_size", 15)
	header.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
	iv.add_child(header)

	_info_title = Label.new()
	_info_title.text = "Selecione um estabelecimento"
	_info_title.add_theme_font_size_override("font_size", 18)
	_info_title.add_theme_color_override("font_color", Color(0.97, 0.97, 0.98))
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_title.custom_minimum_size = Vector2(260, 0)
	iv.add_child(_info_title)

	_info_sub = Label.new()
	_info_sub.text = ""
	_info_sub.add_theme_font_size_override("font_size", 13)
	_info_sub.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90))
	iv.add_child(_info_sub)

	_dest_btn = Button.new()
	_dest_btn.text = "Definir como destino GPS"
	_dest_btn.disabled = true
	_dest_btn.pressed.connect(_on_dest_pressed)
	iv.add_child(_dest_btn)

	_clear_btn = Button.new()
	_clear_btn.text = "Limpar rota"
	_clear_btn.pressed.connect(_on_clear_pressed)
	iv.add_child(_clear_btn)

	_close_btn = Button.new()
	_close_btn.text = "Fechar (M)"
	_close_btn.pressed.connect(close)
	iv.add_child(_close_btn)

	# Legenda de categorias (canto inferior direito, rolável).
	var legend_panel := PanelContainer.new()
	legend_panel.name = "Legend"
	legend_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = PANEL_BG
	lsb.set_corner_radius_all(8)
	lsb.set_content_margin_all(10)
	legend_panel.add_theme_stylebox_override("panel", lsb)
	add_child(legend_panel)

	var lv := VBoxContainer.new()
	legend_panel.add_child(lv)
	var lh := Label.new()
	lh.text = "LEGENDA"
	lh.add_theme_font_size_override("font_size", 13)
	lh.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
	lv.add_child(lh)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(280, 300)
	lv.add_child(scroll)
	_legend_box = VBoxContainer.new()
	_legend_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_legend_box)


# --------------------------------------------------------------- Layout ---

func _recompute_layout() -> void:
	if _canvas == null:
		return
	var vp := _canvas.size
	# Área quadrada central (o mapa é 5x5 km), deixando espaço para os painéis.
	var side := minf(vp.x - 360.0, vp.y - 80.0)
	side = maxf(side, 200.0)
	_map_rect = Rect2(Vector2(24.0, (vp.y - side) * 0.5), Vector2(side, side))
	if _data != null:
		_scale = _map_rect.size.x / maxf(1.0, _data.extent_x)
		_origin = _map_rect.position

	_info_panel.position = Vector2(vp.x - 320.0, 24.0)
	_info_panel.size = Vector2(300, 0)
	var legend := get_node_or_null("Legend") as Control
	if legend != null:
		legend.position = Vector2(vp.x - 320.0, 300.0)
	_canvas.queue_redraw()


func _world_to_screen(world: Vector2) -> Vector2:
	if _data == null:
		return Vector2.ZERO
	var b := _data.bounds()
	return _origin + Vector2(
		(world.x - b.position.x) * _scale,
		(world.y - b.position.y) * _scale)


# -------------------------------------------------------------- Abrir/Fechar

func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_recompute_layout()
	_refresh_info()
	_canvas.queue_redraw()
	set_process(true)


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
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


# ------------------------------------------------------------- Desenho -----

func _draw_map() -> void:
	if _data == null or _canvas == null:
		return
	if _map_rect.size.x <= 1.0:
		_recompute_layout()
		return

	# Fundo (terra) com borda.
	_canvas.draw_rect(_map_rect, BG_COLOR, true)
	_canvas.draw_rect(_map_rect, Color(0.15, 0.17, 0.20), false, 2.0)

	# Água (mar + rio) e areia.
	if not _data.coast.is_empty():
		var sea: Rect2 = _data.coast.get("sea_rect", Rect2())
		var beach: Rect2 = _data.coast.get("beach_rect", Rect2())
		_draw_world_rect(beach, SAND_COLOR)
		_draw_world_rect(sea, WATER_COLOR)
	if not _data.river.is_empty() and bool(_data.river.get("enabled", false)):
		for r in _data.river.get("water_rects", []):
			_draw_world_rect(r as Rect2, RIVER_COLOR)

	# Regiões (tinta translúcida + rótulo).
	_draw_regions()

	# Quadras (mancha urbana) e vias.
	for block in _data.blocks:
		var r: Rect2 = block["rect"]
		var col := Color(0.70, 0.69, 0.66)
		if block.get("park", false):
			col = Color(0.55, 0.70, 0.50)
		_draw_world_rect(r, col)
	_draw_roads()

	# Rota ativa (laranja), por baixo dos ícones.
	if _gps != null and _gps.is_active():
		var points: PackedVector2Array = _gps.route["points"]
		var screen_pts := PackedVector2Array()
		for p in points:
			screen_pts.append(_world_to_screen(p))
		if screen_pts.size() >= 2:
			_canvas.draw_polyline(screen_pts, ROUTE_COLOR, 4.0, true)

	# POIs (ícones por categoria) — guarda posições para hit-test.
	_poi_screen.clear()
	if _registry != null:
		for poi in _registry.all():
			var pos: Vector3 = poi["pos"]
			var screen := _world_to_screen(Vector2(pos.x, pos.z))
			if not _map_rect.grow(4.0).has_point(screen):
				continue
			var cat := String(poi.get("category", ""))
			_poi_screen.append({"pos": screen, "cat": cat, "poi": poi})
			PoiIcons.draw_icon(_canvas, cat, screen, 7.0,
				EstablishmentDefs.icon_color(cat))
			# Destaque do selecionado.
			if not _selected.is_empty() and int(_selected.get("id", -1)) == int(poi.get("id", -2)):
				_canvas.draw_arc(screen, 12.0, 0, TAU, 20, SELECT_COLOR, 2.5)

	# Marcador do jogador.
	if _player != null and is_instance_valid(_player):
		var pp := _world_to_screen(Vector2(_player.global_position.x, _player.global_position.z))
		_canvas.draw_circle(pp, 7.0, Color(0.1, 0.12, 0.16))
		_canvas.draw_circle(pp, 5.0, PLAYER_COLOR)
		_canvas.draw_arc(pp, 9.0, 0, TAU, 20, Color(0.62, 0.86, 1.0), 1.5)


func _draw_world_rect(rect: Rect2, color: Color) -> void:
	var a := _world_to_screen(rect.position)
	var sz := rect.size * _scale
	_canvas.draw_rect(Rect2(a, sz), color, true)


func _draw_roads() -> void:
	for road in _data.roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var is_highway := int(road["class"]) == CityTypes.RoadClass.HIGHWAY
		var col := HIGHWAY_COLOR if is_highway else ROAD_COLOR
		var w := 2.4 if is_highway else 1.4
		_canvas.draw_line(_world_to_screen(a), _world_to_screen(b), col, w)


const DISTRICT_TINT := {
	CityTypes.DistrictKind.CBD: Color(0.85, 0.75, 0.55, 0.10),
	CityTypes.DistrictKind.COMMERCIAL: Color(0.90, 0.70, 0.50, 0.10),
	CityTypes.DistrictKind.RESIDENTIAL_HIGH: Color(0.60, 0.80, 0.60, 0.10),
	CityTypes.DistrictKind.RESIDENTIAL_MID: Color(0.55, 0.75, 0.85, 0.08),
	CityTypes.DistrictKind.RESIDENTIAL_LOW: Color(0.75, 0.70, 0.55, 0.08),
	CityTypes.DistrictKind.INDUSTRIAL: Color(0.70, 0.60, 0.70, 0.10),
	CityTypes.DistrictKind.LEISURE: Color(0.55, 0.85, 0.70, 0.10),
	CityTypes.DistrictKind.SUBURBAN: Color(0.70, 0.78, 0.60, 0.08),
	CityTypes.DistrictKind.EXPANSION: Color(0.80, 0.78, 0.62, 0.08),
}


func _draw_regions() -> void:
	var font := ThemeDB.fallback_font
	for region in _data.regions:
		var r: Rect2 = region["rect"]
		var kind := int(region["kind"])
		var tint: Color = DISTRICT_TINT.get(kind, Color(0, 0, 0, 0))
		if tint.a > 0.0:
			_draw_world_rect(r, tint)
		# Rótulo no centro da região (fonte pequena).
		var c := _world_to_screen(r.get_center())
		if _map_rect.grow(-10.0).has_point(c):
			_canvas.draw_string(font, c + Vector2(-40, 4), String(region.get("name", "")),
				HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color(0.20, 0.22, 0.26, 0.85))


# ------------------------------------------------------------- Interação ---

func _on_canvas_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_select_at(mb.position)


func _select_at(pos: Vector2) -> void:
	var best: Dictionary = {}
	var best_d := POI_HIT_RADIUS * POI_HIT_RADIUS
	for entry in _poi_screen:
		var d: float = (entry["pos"] as Vector2).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = entry
	if best.is_empty():
		_selected = {}
	else:
		_selected = best["poi"]
	_refresh_info()
	_canvas.queue_redraw()


func _refresh_info() -> void:
	if _selected.is_empty():
		_info_title.text = "Selecione um estabelecimento"
		_info_sub.text = "Clique num ícone no mapa para ver o nome,\na categoria e definir o destino do GPS."
		_dest_btn.disabled = true
		return
	_info_title.text = String(_selected.get("name", ""))
	var cat := String(_selected.get("category", ""))
	var district := int(_selected.get("district", 0))
	var district_txt := CityTypes.district_label(district)
	_info_sub.text = "%s\nRegião: %s" % [EstablishmentDefs.label(cat), district_txt]
	_dest_btn.disabled = false


func _on_dest_pressed() -> void:
	if _selected.is_empty():
		return
	destination_requested.emit(_selected)


func _on_clear_pressed() -> void:
	route_cleared.emit()


func _build_legend() -> void:
	if _legend_box == null:
		return
	for child in _legend_box.get_children():
		child.queue_free()
	if _registry == null:
		return
	for cat in _registry.categories_present():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(18, 18)
		var cat_copy := cat
		icon.draw.connect(func() -> void:
			PoiIcons.draw_icon(icon, cat_copy, Vector2(9, 9), 8.0,
				EstablishmentDefs.icon_color(cat_copy)))
		row.add_child(icon)
		var lbl := Label.new()
		lbl.text = EstablishmentDefs.label(cat)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94))
		row.add_child(lbl)
		_legend_box.add_child(row)


func select_poi(poi: Dictionary) -> void:
	_selected = poi
	_refresh_info()
	if _canvas != null:
		_canvas.queue_redraw()
