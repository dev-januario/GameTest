extends Control
class_name Minimap
## Minimapa circular no canto inferior esquerdo.
##
## Estrutura:
##  - SubViewport com câmera ortográfica top-down sobre uma maquete 3D
##    simplificada (own_world_3d), exibida por uma TextureRect;
##  - shader de máscara circular aplicado na própria TextureRect;
##  - camada de desenho por cima (Overlay) com POIs azul-claro, rota laranja
##    e o indicador do jogador;
##  - rotação do mapa conforme a direção do personagem;
##  - atualização a ~20 Hz (não precisa ser por frame).

const SIZE_PX := 220.0
## Níveis de zoom do minimapa (largura do mundo visível, em metros).
## 0 = rua (detalhe), 1 = bairro, 2 = cidade (visão regional).
const ZOOM_LEVELS: Array[float] = [120.0, 300.0, 420.0]
const ZOOM_NAMES: Array[String] = ["Rua", "Bairro", "Cidade"]
const UPDATE_HZ := 20.0
const POI_COLOR := Color(0.62, 0.86, 1.0)
const ROUTE_COLOR := Color(1.0, 0.55, 0.12)
const PLAYER_COLOR := Color(0.98, 0.98, 1.0)

var _player: Node3D
var _data: CityMapData
var _registry: PoiRegistry
var _gps: GpsRouter

var _viewport: SubViewport
var _camera: Camera3D
var _surface: TextureRect
var _overlay: Control

var _zoom_index: int = 0
var _accum: float = 0.0
var _heading: float = 0.0
var _player_pos: Vector3 = Vector3.ZERO
var _poi_screen: Array[Vector2] = []
var _poi_categories: Array[String] = []
var _route_screen: PackedVector2Array = PackedVector2Array()


func setup(data: CityMapData, registry: PoiRegistry, gps: GpsRouter, player: Node3D) -> void:
	_data = data
	_registry = registry
	_gps = gps
	_player = player
	_build_ui()
	_build_world()
	set_process(true)


func _ready() -> void:
	custom_minimum_size = Vector2(SIZE_PX, SIZE_PX)
	size = Vector2(SIZE_PX, SIZE_PX)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# ------------------------------------------------------------- UI --------

func _build_ui() -> void:
	if _viewport != null:
		return
	size = Vector2(SIZE_PX, SIZE_PX)

	_viewport = SubViewport.new()
	_viewport.name = "MinimapViewport"
	_viewport.size = Vector2i(int(SIZE_PX), int(SIZE_PX))
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_viewport)

	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = ZOOM_LEVELS[_zoom_index]
	_camera.near = 1.0
	_camera.far = 4000.0
	_camera.current = true
	_viewport.add_child(_camera)

	# Superfície com a máscara circular aplicada no próprio shader.
	_surface = TextureRect.new()
	_surface.name = "Surface"
	_surface.texture = _viewport.get_texture()
	_surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_surface.stretch_mode = TextureRect.STRETCH_SCALE
	_surface.position = Vector2.ZERO
	_surface.size = Vector2(SIZE_PX, SIZE_PX)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask_mat := ShaderMaterial.new()
	mask_mat.shader = load("res://shaders/minimap_mask.gdshader")
	mask_mat.set_shader_parameter("radius_px", SIZE_PX * 0.5)
	mask_mat.set_shader_parameter("center_px", Vector2(SIZE_PX * 0.5, SIZE_PX * 0.5))
	_surface.material = mask_mat
	add_child(_surface)

	# Camada de desenho por cima da superfície (POIs, rota, jogador).
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.position = Vector2.ZERO
	_overlay.size = Vector2(SIZE_PX, SIZE_PX)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _build_world() -> void:
	if _data == null:
		return
	MinimapProxyBuilder.build(_data, _viewport)


# -------------------------------------------------------- Atualização ----

func _process(delta: float) -> void:
	if _data == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return

	_player_pos = _player.global_position
	var visual := _player.get_node_or_null("Visual")
	if visual is Node3D:
		_heading = (visual as Node3D).global_rotation.y
	else:
		_heading = _player.global_rotation.y

	_update_camera()

	_accum += delta
	if _accum < 1.0 / UPDATE_HZ:
		return
	_accum = 0.0
	_update_overlay()
	if _overlay != null:
		_overlay.queue_redraw()


func _update_camera() -> void:
	if _camera == null:
		return
	# Câmera acima do jogador; o mapa gira conforme a direção do personagem.
	_camera.global_position = _player_pos + Vector3(0.0, 900.0, 0.0)
	# A câmera precisa olhar na MESMA direção do personagem. Com -_heading ela
	# olhava para trás, então o minimapa mostrava o que ficava atrás e a seta
	# (que aponta para cima = frente) parecia invertida.
	_camera.rotation = Vector3(-PI * 0.5, 0.0, _heading)


func _update_overlay() -> void:
	_poi_screen.clear()
	_poi_categories.clear()
	if _registry != null:
		# Só os POIs dentro do raio visível do minimapa (usa índice espacial):
		# varrer a cidade inteira a cada 50 ms seria caro em 25 km².
		var radius := ZOOM_LEVELS[_zoom_index] * 0.75
		var nearby := _registry.near(_player_pos, radius)
		for poi in nearby:
			var p: Vector3 = poi["pos"]
			var screen := _world_to_minimap(Vector2(p.x, p.z))
			if screen != Vector2.INF:
				_poi_screen.append(screen)
				_poi_categories.append(String(poi.get("category", "")))

	_route_screen = PackedVector2Array()
	if _gps != null and _gps.is_active():
		var points: PackedVector2Array = _gps.route["points"]
		for p in points:
			var screen := _world_to_minimap(p)
			if screen != Vector2.INF:
				_route_screen.append(screen)


## Converte um ponto do mundo (XZ) para a tela do minimapa, respeitando a
## rotação do mapa e recortando o que fica fora do círculo.
func _world_to_minimap(world_xz: Vector2) -> Vector2:
	var center := Vector2(SIZE_PX, SIZE_PX) * 0.5
	var rel := world_xz - Vector2(_player_pos.x, _player_pos.z)
	# +_heading: a frente do personagem cai para cima na tela, coerente com a
	# câmera do SubViewport.
	var rot := rel.rotated(_heading)
	var scale_px := SIZE_PX / ZOOM_LEVELS[_zoom_index]
	var screen := center + rot * scale_px
	if screen.distance_to(center) > SIZE_PX * 0.5 - 3.0:
		return Vector2.INF
	return screen


## Alterna o nível de zoom (tecla M). Visão regional mostra mais POIs.
func cycle_zoom() -> void:
	_zoom_index = (_zoom_index + 1) % ZOOM_LEVELS.size()
	if _camera != null:
		_camera.size = ZOOM_LEVELS[_zoom_index]
	queue_redraw()


func zoom_name() -> String:
	return ZOOM_NAMES[_zoom_index]


# ------------------------------------------------------------ Desenho ----

func _draw_overlay() -> void:
	var center := Vector2(SIZE_PX, SIZE_PX) * 0.5
	# Rota em laranja.
	if _route_screen.size() >= 2:
		_overlay.draw_polyline(_route_screen, ROUTE_COLOR, 4.0, true)
	# Pontos de interesse: ícone próprio por categoria, com a mesma cor
	# categórica usada no mapa completo (identidade visual consistente).
	for i in _poi_screen.size():
		var p: Vector2 = _poi_screen[i]
		var cat := _poi_categories[i] if i < _poi_categories.size() else ""
		PoiIcons.draw_badge(_overlay, cat, p, 6.5, EstablishmentDefs.icon_color(cat))
	# Destino destacado.
	if _gps != null and _gps.is_active():
		var target: Vector3 = _gps.route["target_pos"]
		var screen := _world_to_minimap(Vector2(target.x, target.z))
		if screen != Vector2.INF:
			_overlay.draw_circle(screen, 5.5, ROUTE_COLOR)
			_overlay.draw_circle(screen, 3.0, Color(1, 1, 1, 0.95))
	# Bússola: "N" na direção do norte do mundo, girando com o mapa.
	var north_dir := Vector2(0, -1).rotated(_heading)
	var north_pos := center + north_dir * (SIZE_PX * 0.5 - 14.0)
	_overlay.draw_circle(north_pos, 8.0, Color(0.10, 0.12, 0.16, 0.85))
	_overlay.draw_string(ThemeDB.fallback_font, north_pos + Vector2(-4.0, 4.0),
		"N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.95))
	# Rótulo do nível de zoom.
	_overlay.draw_string(ThemeDB.fallback_font, Vector2(6.0, SIZE_PX - 8.0),
		ZOOM_NAMES[_zoom_index], HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(1, 1, 1, 0.8))

	# Indicador do jogador (sempre no centro, apontando para cima).
	var arrow := PackedVector2Array([
		center + Vector2(0, -8), center + Vector2(5.5, 6),
		center + Vector2(0, 3), center + Vector2(-5.5, 6),
	])
	_overlay.draw_colored_polygon(arrow, PLAYER_COLOR)
	var outline := PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]])
	_overlay.draw_polyline(outline, Color(0.1, 0.12, 0.16), 1.2, true)