extends Control
class_name Minimap
## Minimapa retangular no canto inferior esquerdo, inclinado para o horizonte.
##
## Estilo de app de navegação: só o necessário para se localizar (terra,
## quadras, praças, água, vias, rota, lugares e o jogador), na paleta clara do
## MapStyle, a mesma do mapa completo.
##
## Estrutura:
##  - SubViewport com mundo próprio (own_world_3d) e a maquete simplificada do
##    MinimapProxyBuilder, vista por uma câmera EM PERSPECTIVA, atrás e acima do
##    jogador, olhando para a frente e só um pouco para baixo (~33°, visão de
##    "horizonte", não aérea). O jogador fica no terço
##    inferior; o chão longe se dissolve na cor de fundo (horizonte suave);
##  - o mapa gira com a CÂMERA DO JOGO (estilo GTA): o que está à frente da
##    câmera aponta para cima. Girar só o corpo do personagem não gira o mapa;
##  - o que fica no chão entra na maquete (rota roxa e halo do jogador), então
##    a perspectiva encurta junto com as ruas;
##  - o que precisa ser lido fica numa camada 2D por cima (Overlay): lugares,
##    pino do destino, aviãozinho do jogador (deitado no chão) e a
##    distância; a imagem do mapa fica a 85% de opacidade, o resto opaco;
##  - moldura dupla (Frame) com o "N" deslizando sobre ela na direção do norte;
##  - zoom pela velocidade: correndo, o mapa mostra mais chão.

const MAP_SIZE := Vector2(288.0, 180.0)
## Resolução interna do SubViewport em relação ao tamanho na tela.
const OVERSAMPLE := 2.0
## Ângulo (acima do chão) da linha de visão da câmera até o jogador: 28°, bem
## "horizonte". A inclinação da câmera sai dele (camera_pitch_deg).
const VIEW_ANGLE_DEG := 28.0
const FOV_DEG := 34.0
## Alcance (m no zoom 1,0) quando o topo do quadro já aponta para o horizonte:
## sem isso o chão "infinito" faria a distância de corte virar negativa.
const HORIZON_REACH_M := 400.0
## Altura (fração, de cima para baixo) em que o jogador aparece.
const PLAYER_SCREEN_Y := 0.78
## Altura da câmera (m) no zoom 1,0 e zoom máximo pela velocidade.
const BASE_HEIGHT := 30.0
const ZOOM_MAX := 1.6
const ZOOM_SPEED_LOW := 3.2
const ZOOM_SPEED_HIGH := 6.5
const ZOOM_TAU := 0.6
const UPDATE_HZ := 20.0
## Moldura: faixa escura externa, fresta clara, faixa escura interna (px).
const FRAME_OUTER := 2.0
const FRAME_GAP := 1.5
const FRAME_INNER := 1.5
const NORTH_RADIUS := 9.0
const POI_RADIUS := 6.5
const HALO_RADIUS_M := 5.0
const READOUT_FONT := 13
const NORTH_DIST_M := 4.0
## Comprimento do aviãozinho do jogador (px) e raio da cabeça do pino.
const PLAYER_ICON_LENGTH := 24.0
## Aviãozinho deitado no chão (m de comprimento no zoom 1,0): sofre a mesma
## perspectiva do mapa.
const PLAYER_ICON_M := 4.0
const PIN_RADIUS := 9.0
## Opacidade da IMAGEM do mapa (marcadores, textos e moldura ficam opacos).
const MAP_OPACITY := 0.85
## Acima deste zoom (andando rápido) os traços de faixa somem: em baixa escala
## viram ruído serrilhado.
const LANE_HIDE_ZOOM := 1.3
## Brilho da rota: fita opaca mais larga por baixo do contorno.
const ROUTE_GLOW_FACTOR := 2.2
## Nomes de rua no chão: altura das letras (m), quantos no máximo e quão à
## frente do jogador procurar o ponto de cada nome.
const LABEL_HEIGHT_M := 3.2
const LABEL_FONT_SIZE := 64
const LABEL_POOL := 8
const LABEL_LOOKAHEAD_M := 22.0
const LABEL_PRIORITY := 25
const LABEL_PLAYER_CLEAR_M := 6.0

## Velocidade forçada (testes/capturas); < 0 usa a velocidade real do jogador.
var speed_override: float = -1.0
## Quantas vezes a fita da rota foi reconstruída (diagnóstico/testes).
var route_rebuilds: int = 0
## Balões calculados no último quadro: [{text, rect: Rect2, anchor: Vector2}].
## Nomes de rua escritos no chão nesta atualização: {text, road, pos (Vector3),
## dir (Vector2, sentido de leitura no mundo)}.
var street_labels: Array[Dictionary] = []

var _player: Node3D
var _data: CityMapData
var _registry: PoiRegistry
var _gps: GpsRouter

var _viewport: SubViewport
var _camera: Camera3D
var _surface: TextureRect
var _overlay: Control
var _frame: Control
var _materials: Array[ShaderMaterial] = []
var _route_fill: MeshInstance3D
var _route_outline: MeshInstance3D
var _route_glow: MeshInstance3D
var _lane_nodes: Array[Node3D] = []
var _halo: MeshInstance3D
var _label_pool: Array[Label3D] = []

var _zoom: float = 1.0
var _accum: float = 0.0
var _yaw: float = 0.0
var _player_pos: Vector3 = Vector3.ZERO
var _last_pos: Vector3 = Vector3.INF
var _speed: float = 0.0
var _nearby_pois: Array[Dictionary] = []
var _distance_text: String = ""
var _route_key: String = ""
var _north_pos: Vector2 = Vector2.ZERO
var _north_edge: String = "top"


func setup(data: CityMapData, registry: PoiRegistry, gps: GpsRouter, player: Node3D) -> void:
	_data = data
	_registry = registry
	_gps = gps
	_player = player
	_build_ui()
	_build_world()
	set_process(true)


func _ready() -> void:
	custom_minimum_size = MAP_SIZE
	size = MAP_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# ------------------------------------------------------------- UI --------

func _build_ui() -> void:
	if _viewport != null:
		return
	size = MAP_SIZE

	_viewport = SubViewport.new()
	_viewport.name = "MinimapViewport"
	_viewport.size = Vector2i(MAP_SIZE * OVERSAMPLE)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)

	# Fundo na cor da terra, sem céu, sem névoa e sem ajuste de tom: a cor que
	# sai é exatamente a da paleta.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = MapStyle.LAND
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	_viewport.add_child(we)

	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.fov = FOV_DEG
	_camera.near = 1.0
	_camera.far = 2000.0
	_camera.current = true
	_viewport.add_child(_camera)

	_surface = TextureRect.new()
	_surface.name = "Surface"
	_surface.texture = _viewport.get_texture()
	_surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_surface.stretch_mode = TextureRect.STRETCH_SCALE
	_surface.position = Vector2.ZERO
	_surface.size = MAP_SIZE
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.self_modulate = Color(1.0, 1.0, 1.0, MAP_OPACITY)
	add_child(_surface)

	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.position = Vector2.ZERO
	_overlay.size = MAP_SIZE
	_overlay.clip_contents = true
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	_frame = Control.new()
	_frame.name = "Frame"
	_frame.position = Vector2.ZERO
	_frame.size = MAP_SIZE
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.draw.connect(_draw_frame)
	add_child(_frame)


func _build_world() -> void:
	if _data == null:
		return
	var proxy := MinimapProxyBuilder.build(_data, _viewport)
	var mats: Array[ShaderMaterial] = proxy.get_meta(MinimapProxyBuilder.META_MATERIALS)
	_materials = mats.duplicate()
	_lane_nodes.clear()
	for lname in ["LaneDash", "LaneCentre"]:
		var ln := proxy.get_node_or_null(lname)
		if ln is Node3D:
			_lane_nodes.append(ln)

	_route_glow = _make_layer_node("RouteGlow")
	_route_outline = _make_layer_node("RouteOutline")
	_route_fill = _make_layer_node("RouteFill")
	_halo = _make_layer_node("Halo")
	_halo.mesh = _disc_mesh(1.0, 28)
	for i in LABEL_POOL:
		var label := Label3D.new()
		label.name = "StreetLabel%d" % i
		label.font_size = LABEL_FONT_SIZE
		label.pixel_size = LABEL_HEIGHT_M / LABEL_FONT_SIZE
		label.modulate = MapStyle.STREET_LABEL
		label.outline_size = 0
		label.shaded = false
		label.double_sided = true
		label.no_depth_test = true
		label.fixed_size = false
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.render_priority = LABEL_PRIORITY
		label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.visible = false
		_viewport.add_child(label)
		_label_pool.append(label)


func _make_layer_node(layer: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = layer
	var mat := MinimapProxyBuilder.make_material(layer)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_materials.append(mat)
	_viewport.add_child(node)
	return node


# ------------------------------------------------------- API (testes) ----

func map_camera() -> Camera3D:
	return _camera


## Retângulo interno (dentro da moldura), em coordenadas locais.
func inner_rect() -> Rect2:
	var b := FRAME_OUTER + FRAME_GAP + FRAME_INNER
	return Rect2(Vector2(b, b), MAP_SIZE - Vector2(b, b) * 2.0)


## Yaw atual do mapa (o da câmera do jogo; 0 = olhando para −Z/norte).
func camera_yaw() -> float:
	return _yaw


## Os traços de faixa estão visíveis (zoom baixo o bastante)?
func lane_marks_visible() -> bool:
	return _zoom <= LANE_HIDE_ZOOM


func zoom_factor() -> float:
	return _zoom


## Distância (m, no chão, a partir do jogador) até onde o minimapa enxerga.
func view_reach() -> float:
	var h := BASE_HEIGHT * _zoom
	var top := deg_to_rad(camera_pitch_deg() - FOV_DEG * 0.5)
	if top <= 0.02:
		return HORIZON_REACH_M * _zoom
	return minf(h / tan(top), HORIZON_REACH_M * _zoom)


## Inclinação da câmera (graus para baixo) que põe o jogador em
## PLAYER_SCREEN_Y visto a VIEW_ANGLE_DEG do chão.
static func camera_pitch_deg() -> float:
	var half_fov := deg_to_rad(FOV_DEG) * 0.5
	var delta := atan((PLAYER_SCREEN_Y - 0.5) * 2.0 * tan(half_fov))
	return VIEW_ANGLE_DEG - rad_to_deg(delta)


func distance_text() -> String:
	return _distance_text


func north_marker_position() -> Vector2:
	return _north_pos


## Borda da moldura onde está o "N": "top", "bottom", "left" ou "right".
func north_marker_edge() -> String:
	return _north_edge


## Caixa da distância no canto superior esquerdo (vazia sem rota).
func readout_rect() -> Rect2:
	if _distance_text == "":
		return Rect2()
	var font := ThemeDB.fallback_font
	var ts := font.get_string_size(_distance_text, HORIZONTAL_ALIGNMENT_LEFT, -1, READOUT_FONT)
	var ir := inner_rect()
	return Rect2(ir.position + Vector2(3.0, 3.0), Vector2(ts.x + 12.0, 20.0))


## Ponto do mundo → posição no minimapa (local). Vector2.INF se estiver atrás
## da câmera ou (com `clip`) fora do retângulo interno.
func world_to_screen(world: Vector3, clip: bool = true) -> Vector2:
	if _camera == null or _camera.is_position_behind(world):
		return Vector2.INF
	var s := _camera.unproject_position(world) / OVERSAMPLE
	if clip and not inner_rect().has_point(s):
		return Vector2.INF
	return s


func player_screen() -> Vector2:
	return world_to_screen(Vector3(_player_pos.x, 0.0, _player_pos.z), false)


## Direção na tela da frente do personagem (para onde o aviãozinho aponta).
func player_screen_dir() -> Vector2:
	var cy := _character_yaw()
	var cf := Vector2(-sin(cy), -cos(cy))
	var fwd := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	return _screen_dir(cf, Vector2(cf.dot(right), -cf.dot(fwd)))


## Aviãozinho do jogador desenhado NO CHÃO: o molde em metros em volta do
## jogador, virado para a frente do corpo e projetado pela câmera inclinada.
## Vazio se algum vértice cair atrás da câmera.
func player_ground_polygon() -> PackedVector2Array:
	var out := PackedVector2Array()
	if _camera == null:
		return out
	var cy := _character_yaw() if _player != null else _yaw
	var cf := Vector2(-sin(cy), -cos(cy))
	var right := Vector2(-cf.y, cf.x)
	var length := PLAYER_ICON_M * _zoom
	var center := Vector2(_player_pos.x, _player_pos.z)
	for p in MapStyle.plane_template():
		var w := center + (right * p.x - cf * p.y) * length
		var s := world_to_screen(Vector3(w.x, 0.0, w.y), false)
		if s == Vector2.INF:
			return PackedVector2Array()
		out.append(s)
	return out


## Atualiza câmera, rota e layouts agora (testes chamam sem esperar 20 Hz).
func refresh_now() -> void:
	if not _read_player():
		return
	_update_camera()
	_update_slow()
	_update_layout()
	_overlay.queue_redraw()
	_frame.queue_redraw()


# -------------------------------------------------------- Atualização ----

func _process(delta: float) -> void:
	if _data == null or not _read_player():
		return
	_update_speed(delta)
	_update_camera()
	_accum += delta
	if _accum >= 1.0 / UPDATE_HZ:
		_accum = 0.0
		_update_slow()
	_update_layout()
	_overlay.queue_redraw()
	_frame.queue_redraw()


func _read_player() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return false
	_player_pos = _player.global_position
	_yaw = _game_camera_yaw()
	return true


## Yaw da câmera do jogo (frente projetada no chão). Sem câmera ativa (ou
## olhando reto para baixo), usa a direção do corpo do personagem.
func _game_camera_yaw() -> float:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		var f := -cam.global_basis.z
		var flat := Vector2(f.x, f.z)
		if flat.length() > 0.05:
			return atan2(-flat.x, -flat.y)
	return _character_yaw()


func _character_yaw() -> float:
	var visual := _player.get_node_or_null("Visual") as Node3D
	var b := visual.global_basis if visual != null else _player.global_basis
	var f := -b.z
	return atan2(-f.x, -f.z)


func _update_speed(delta: float) -> void:
	var speed := speed_override
	if speed < 0.0:
		if _player is CharacterBody3D:
			var v := (_player as CharacterBody3D).velocity
			speed = Vector2(v.x, v.z).length()
		elif _last_pos != Vector3.INF and delta > 0.0:
			speed = Vector2(_player_pos.x - _last_pos.x, _player_pos.z - _last_pos.z).length() / delta
		else:
			speed = 0.0
	_last_pos = _player_pos
	_speed = speed
	var target := 1.0 + (ZOOM_MAX - 1.0) * smoothstep(ZOOM_SPEED_LOW, ZOOM_SPEED_HIGH, speed)
	_zoom += (target - _zoom) * (1.0 - exp(-delta / ZOOM_TAU))


## Câmera atrás e acima do jogador, olhando na direção da câmera do jogo e
## inclinada camera_pitch_deg() para baixo; o jogador cai em PLAYER_SCREEN_Y.
func _update_camera() -> void:
	if _camera == null:
		return
	var pitch := deg_to_rad(camera_pitch_deg())
	var half_fov := deg_to_rad(FOV_DEG) * 0.5
	var delta := atan((PLAYER_SCREEN_Y - 0.5) * 2.0 * tan(half_fov))
	var dep := pitch + delta
	var h := BASE_HEIGHT * _zoom
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var ground := Vector3(_player_pos.x, 0.0, _player_pos.z)
	_camera.global_position = ground - fwd * (h / tan(dep)) + Vector3(0.0, h, 0.0)
	_camera.global_basis = Basis.from_euler(Vector3(-pitch, _yaw, 0.0))
	# Horizonte: começa a dissolver um pouco depois do meio do caminho entre o
	# jogador e a borda de cima e termina logo além dela.
	var d_player := h / sin(dep)
	var top_angle := pitch - half_fov
	var d_top := minf(h / sin(top_angle), HORIZON_REACH_M * _zoom) if top_angle > 0.02 else HORIZON_REACH_M * _zoom
	var fade_start := lerpf(d_player, d_top, 0.4)
	var fade_end := d_top * 0.98
	for m in _materials:
		m.set_shader_parameter("fade_start", fade_start)
		m.set_shader_parameter("fade_end", fade_end)
	_camera.far = d_top * 4.0
	var lanes_on := lane_marks_visible()
	for ln in _lane_nodes:
		ln.visible = lanes_on
	if _halo != null:
		var r := HALO_RADIUS_M * _zoom
		_halo.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), ground)


## Parte lenta (20 Hz): lugares próximos, distância e a fita da rota.
func _update_slow() -> void:
	_nearby_pois.clear()
	if _registry != null:
		for poi in _registry.near(_player_pos, view_reach()):
			_nearby_pois.append(poi)
	var active := _gps != null and _gps.is_active()
	_distance_text = MapStyle.format_distance(_gps.remaining_distance(_player_pos)) if active else ""
	_update_route_mesh()
	_update_street_labels()


## Reconstrói a fita da rota só quando a rota muda ou o jogador se move: ela
## sempre começa embaixo do jogador (caminho desenhado do GPS). A linha sólida
## corre na faixa; os conectores (jogador → pista, pista → porta) são tracejados.
func _update_route_mesh() -> void:
	if _route_fill == null:
		return
	var active := _gps != null and _gps.is_active()
	var key := ""
	var polys: Array = []
	if active:
		var parts := _gps.display_parts(_player_pos)
		var lane: PackedVector2Array = parts["lane"]
		if lane.size() >= 2:
			polys.append(lane)
		for k in ["start_connector", "end_connector"]:
			polys.append_array(MapStyle.dash_polylines(parts[k], 3.0, 2.0))
		var q := lane[0] if lane.size() > 0 else Vector2.ZERO
		key = "%d|%d|%d|%d" % [_gps.revision, polys.size(), roundi(q.x * 2.0), roundi(q.y * 2.0)]
	if key == _route_key:
		return
	_route_key = key
	if not active or polys.is_empty():
		_route_fill.mesh = null
		_route_outline.mesh = null
		_route_glow.mesh = null
		_route_fill.visible = false
		_route_outline.visible = false
		_route_glow.visible = false
		return
	route_rebuilds += 1
	_route_fill.mesh = _multi_ribbon_mesh(polys, MapStyle.ROUTE_WIDTH_M)
	_route_outline.mesh = _multi_ribbon_mesh(polys, MapStyle.ROUTE_WIDTH_M + MapStyle.ROUTE_OUTLINE_M * 2.0)
	_route_glow.mesh = _multi_ribbon_mesh(polys, MapStyle.ROUTE_WIDTH_M * ROUTE_GLOW_FACTOR)
	_route_fill.visible = true
	_route_outline.visible = true
	_route_glow.visible = true


## Fita plana no chão ao longo de uma polilinha (trechos + discos nas juntas).
static func _ribbon_mesh(points: PackedVector2Array, width: float) -> ArrayMesh:
	return _multi_ribbon_mesh([points], width)


## Várias polilinhas numa malha só (linha da faixa + traços dos conectores).
static func _multi_ribbon_mesh(polys: Array, width: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var half := width * 0.5
	for points in polys:
		_append_ribbon(verts, points, half)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _append_ribbon(verts: PackedVector3Array, points: PackedVector2Array, half: float) -> void:
	for k in range(1, points.size()):
		var a := points[k - 1]
		var b := points[k]
		var d := b - a
		if d.length() < 0.01:
			continue
		var n := Vector2(-d.y, d.x).normalized() * half
		var p0 := a - n
		var p1 := b - n
		var p2 := b + n
		var p3 := a + n
		verts.append_array([Vector3(p0.x, 0, p0.y), Vector3(p1.x, 0, p1.y), Vector3(p2.x, 0, p2.y),
			Vector3(p0.x, 0, p0.y), Vector3(p2.x, 0, p2.y), Vector3(p3.x, 0, p3.y)])
	for p in points:
		var seg := 14
		for i in seg:
			var t0 := TAU * float(i) / seg
			var t1 := TAU * float(i + 1) / seg
			verts.append_array([Vector3(p.x, 0, p.y),
				Vector3(p.x + cos(t0) * half, 0, p.y + sin(t0) * half),
				Vector3(p.x + cos(t1) * half, 0, p.y + sin(t1) * half)])


static func _disc_mesh(radius: float, segments: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	for i in segments:
		var t0 := TAU * float(i) / segments
		var t1 := TAU * float(i + 1) / segments
		verts.append_array([Vector3.ZERO,
			Vector3(cos(t0) * radius, 0, sin(t0) * radius),
			Vector3(cos(t1) * radius, 0, sin(t1) * radius)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ------------------------------------------------------------ Layout ----

## Posições que dependem da câmera (a cada quadro): o "N".
func _update_layout() -> void:
	_layout_north()


## Direção na tela de um deslocamento no chão a partir do jogador.
func _screen_dir(world_dir: Vector2, fallback: Vector2) -> Vector2:
	var p := Vector3(_player_pos.x, 0.0, _player_pos.z)
	var a := world_to_screen(p, false)
	var b := world_to_screen(p + Vector3(world_dir.x, 0.0, world_dir.y) * NORTH_DIST_M, false)
	if a == Vector2.INF or b == Vector2.INF or a.distance_to(b) < 0.01:
		return fallback
	return (b - a).normalized()


## "N" sobre a moldura: onde a linha do jogador para o norte do mundo (−Z)
## cruza a moldura. Nunca cobre a caixa de distância.
func _layout_north() -> void:
	var fwd := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var north := Vector2(0.0, -1.0)
	var analytic := Vector2(north.dot(right), -north.dot(fwd))
	var v := _screen_dir(north, analytic)
	var origin := player_screen()
	if origin == Vector2.INF:
		origin = MAP_SIZE * 0.5
	var mid := FRAME_OUTER + FRAME_GAP * 0.5
	var r := Rect2(Vector2(mid, mid), MAP_SIZE - Vector2(mid, mid) * 2.0)
	var t := INF
	var edge := "top"
	if v.x > 0.0001:
		var tx := (r.end.x - origin.x) / v.x
		if tx < t:
			t = tx
			edge = "right"
	elif v.x < -0.0001:
		var tx := (r.position.x - origin.x) / v.x
		if tx < t:
			t = tx
			edge = "left"
	if v.y > 0.0001:
		var ty := (r.end.y - origin.y) / v.y
		if ty < t:
			t = ty
			edge = "bottom"
	elif v.y < -0.0001:
		var ty := (r.position.y - origin.y) / v.y
		if ty < t:
			t = ty
			edge = "top"
	var pos := origin + v * (t if t != INF else 0.0)
	# Mantém o círculo inteiro sobre a borda (sem pendurar nos cantos).
	var lo := Vector2(NORTH_RADIUS + 2.0, NORTH_RADIUS + 2.0)
	var hi := MAP_SIZE - lo
	if edge == "top" or edge == "bottom":
		pos.x = clampf(pos.x, lo.x, hi.x)
		pos.y = r.position.y if edge == "top" else r.end.y
	else:
		pos.y = clampf(pos.y, lo.y, hi.y)
		pos.x = r.position.x if edge == "left" else r.end.x
	var box := readout_rect()
	if box.size != Vector2.ZERO:
		var grown := box.grow(3.0)
		var circle := Rect2(pos - Vector2(NORTH_RADIUS, NORTH_RADIUS),
			Vector2(NORTH_RADIUS, NORTH_RADIUS) * 2.0)
		if grown.intersects(circle):
			if edge == "top":
				pos.x = grown.end.x + NORTH_RADIUS
			elif edge == "left":
				pos.y = grown.end.y + NORTH_RADIUS
	_north_pos = pos
	_north_edge = edge


## Nomes das ruas escritos NO CHÃO, deitados ao longo da via (como no Google
## Maps): abreviados ("Av.", "R."), cinza bem clarinho, numa pista (nunca no
## canteiro central), longe dos cruzamentos e sempre legíveis — giram 180°
## quando ficariam de cabeça para baixo para a câmera.
func _update_street_labels() -> void:
	street_labels.clear()
	if _data == null or _label_pool.is_empty():
		return
	var player_xz := Vector2(_player_pos.x, _player_pos.z)
	var fwd := Vector2(-sin(_yaw), -cos(_yaw))
	var focus := player_xz + fwd * LABEL_LOOKAHEAD_M * _zoom
	var reach := view_reach() * 0.7
	var font := ThemeDB.fallback_font
	var px_m := LABEL_HEIGHT_M / LABEL_FONT_SIZE
	var candidates: Array[Dictionary] = []
	for road in _data.roads:
		var text := MapStyle.abbreviate_street(String(road.get("name", "")))
		if text == "":
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var d := (b - a) / length
		var half_text := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			LABEL_FONT_SIZE).x * px_m * 0.5 + 1.5
		var lane := GpsRouter._lane_offset(road)
		var n := Vector2(-d.y, d.x)
		var side := 1.0 if (player_xz - a).dot(n) >= 0.0 else -1.0
		# Sentido de leitura: "em cima" do texto apontando para longe da câmera;
		# via apontando para a frente lê de baixo para cima.
		var read := d
		var up := Vector2(read.y, -read.x)
		var facing := up.dot(fwd)
		var right := Vector2(-fwd.y, fwd.x)
		if absf(facing) <= 0.1:
			# Via quase na direção da câmera: o texto lê da esquerda para a
			# direita na tela (senão a inclinação deixa o nome de cabeça para baixo).
			if read.dot(right) < 0.0:
				read = -read
		elif facing < 0.0:
			read = -read
		# Primeiro ponto livre (sem cruzamento nem jogador), mais perto do foco,
		# em que o nome inteiro cabe dentro do quadro.
		# Via com canteiro: tenta a pista do lado do jogador e depois a outra
		# (onde o aviãozinho não atrapalha).
		var center := Vector2.INF
		var sides: Array[float] = [side]
		if lane > 0.0:
			sides.append(-side)
		var t0 := clampf((focus - a).dot(d), 0.0, length)
		for si in sides.size():
			for t in _free_spots(road, a, d, length, t0, half_text, si > 0):
				var c := a + d * t + n * lane * sides[si]
				if c.distance_to(player_xz) > reach:
					continue
				var e0 := c - read * half_text
				var e1 := c + read * half_text
				if world_to_screen(Vector3(e0.x, 0.0, e0.y), true) == Vector2.INF \
						or world_to_screen(Vector3(e1.x, 0.0, e1.y), true) == Vector2.INF:
					continue
				center = c
				break
			if center != Vector2.INF:
				break
		if center == Vector2.INF:
			continue
		candidates.append({"text": text, "road": int(road.get("id", -1)),
			"pos": Vector3(center.x, 0.05, center.y), "dir": read,
			"dist": center.distance_to(focus)})
	candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["dist"]) < float(y["dist"]))
	for i in _label_pool.size():
		var label := _label_pool[i]
		if i >= candidates.size():
			label.visible = false
			continue
		var c: Dictionary = candidates[i]
		var dir: Vector2 = c["dir"]
		var x_axis := Vector3(dir.x, 0.0, dir.y)
		var z_axis := Vector3.UP
		var y_axis := z_axis.cross(x_axis)
		label.text = String(c["text"])
		label.transform = Transform3D(Basis(x_axis, y_axis, z_axis), c["pos"])
		label.visible = true
		street_labels.append(c)


## Posições (distância desde `a`), da mais perto de `t0` para a mais longe,
## onde o nome cabe inteiro na via sem encostar num cruzamento nem passar
## embaixo do aviãozinho do jogador.
func _free_spots(road: Dictionary, a: Vector2, d: Vector2, length: float, t0: float,
		half_text: float, ignore_player: bool = false) -> Array[float]:
	var blocked: Array[Vector2] = []
	var player_xz := Vector2(_player_pos.x, _player_pos.z)
	var tp := (player_xz - a).dot(d)
	var lateral := (player_xz - a - d * tp).length()
	if not ignore_player and lateral <= MapStyle.map_road_width(road) * 0.5 + 3.0:
		var keep := LABEL_PLAYER_CLEAR_M * _zoom
		blocked.append(Vector2(tp - keep, tp + keep))
	for other in _data.roads:
		if other == road:
			continue
		var oa: Vector2 = other["a"]
		var ob: Vector2 = other["b"]
		var hit = Geometry2D.segment_intersects_segment(a, a + d * length, oa, ob)
		if hit == null:
			var qa := Geometry2D.get_closest_point_to_segment(oa, a, a + d * length)
			var qb := Geometry2D.get_closest_point_to_segment(ob, a, a + d * length)
			var ow := MapStyle.map_road_width(other) * 0.5
			if qa.distance_to(oa) <= ow + 0.5:
				hit = qa
			elif qb.distance_to(ob) <= ow + 0.5:
				hit = qb
		if hit == null:
			continue
		var tx := ((hit as Vector2) - a).dot(d)
		var w := MapStyle.map_road_width(other) * 0.5 + 2.0
		blocked.append(Vector2(tx - w, tx + w))
	var out: Array[float] = []
	var lo := half_text
	var hi := length - half_text
	if lo > hi:
		return out
	var tries: Array[float] = [clampf(t0, lo, hi)]
	for k in range(1, 30):
		tries.append(t0 + 2.0 * k)
		tries.append(t0 - 2.0 * k)
	for iv in blocked:
		tries.append(iv.x - half_text)
		tries.append(iv.y + half_text)
	for t in tries:
		if t < lo - 0.001 or t > hi + 0.001:
			continue
		var free := true
		for iv in blocked:
			if t + half_text > iv.x and t - half_text < iv.y:
				free = false
				break
		if free:
			out.append(t)
	out.sort_custom(func(x: float, y: float) -> bool: return absf(x - t0) < absf(y - t0))
	return out


# ------------------------------------------------------------ Desenho ----

func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	# Lugares: badges em pé sobre o ponto, tamanho constante.
	var badge_r := inner_rect().grow(-POI_RADIUS)
	for poi in _nearby_pois:
		var p: Vector3 = poi["pos"]
		var s := world_to_screen(Vector3(p.x, 0.0, p.z), false)
		if s == Vector2.INF:
			continue
		var c := s - Vector2(0.0, POI_RADIUS + 1.0)
		if not badge_r.has_point(c):
			continue
		var cat := String(poi.get("category", ""))
		PoiIcons.draw_badge(_overlay, cat, c, POI_RADIUS, EstablishmentDefs.icon_color(cat))
	# Pino do destino.
	if _gps != null and _gps.is_active():
		var pin := _gps.destination_point(_player.global_position if _player != null
			and is_instance_valid(_player) else Vector3.ZERO)
		var ts := world_to_screen(Vector3(pin.x, 0.0, pin.y), true)
		if ts != Vector2.INF:
			MapStyle.draw_pin(_overlay, ts, PIN_RADIUS)
	# Jogador: aviãozinho roxo deitado no chão, na direção do CORPO (o mapa
	# segue a câmera), com a mesma perspectiva do resto do mapa.
	var plane := player_ground_polygon()
	if not plane.is_empty():
		MapStyle.draw_player_polygon(_overlay, plane, PLAYER_ICON_LENGTH)
	# Distância até o destino.
	if _distance_text != "":
		var box := readout_rect()
		_overlay.draw_style_box(_rounded(MapStyle.READOUT_BG, 4), box)
		_overlay.draw_string(font, box.position + Vector2(6.0, 15.0), _distance_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, READOUT_FONT, MapStyle.READOUT_TEXT)


static func _rounded(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


func _draw_frame() -> void:
	_band(0.0, FRAME_OUTER, MapStyle.FRAME_DARK)
	_band(FRAME_OUTER, FRAME_GAP, MapStyle.FRAME_LIGHT)
	_band(FRAME_OUTER + FRAME_GAP, FRAME_INNER, MapStyle.FRAME_DARK)
	# "N" sobre a moldura.
	_frame.draw_circle(_north_pos, NORTH_RADIUS + 1.5, MapStyle.FRAME_LIGHT)
	_frame.draw_circle(_north_pos, NORTH_RADIUS, MapStyle.FRAME_DARK)
	var font := ThemeDB.fallback_font
	var ts := font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	_frame.draw_string(font, _north_pos + Vector2(-ts.x * 0.5, 4.0), "N",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1))


## Faixa retangular da moldura (quatro tiras) a `inset` px da borda.
func _band(inset: float, thickness: float, color: Color) -> void:
	var w := MAP_SIZE.x - inset * 2.0
	var h := MAP_SIZE.y - inset * 2.0
	_frame.draw_rect(Rect2(inset, inset, w, thickness), color)
	_frame.draw_rect(Rect2(inset, MAP_SIZE.y - inset - thickness, w, thickness), color)
	_frame.draw_rect(Rect2(inset, inset, thickness, h), color)
	_frame.draw_rect(Rect2(MAP_SIZE.x - inset - thickness, inset, thickness, h), color)
