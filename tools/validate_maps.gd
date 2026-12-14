extends SceneTree
## Validação dos MAPAS: minimapa da HUD e mapa completo (tecla M).
## Change `redesign-minimap-and-world-map`.
##
## Uso:
##   godot --headless --path . --script tools/validate_maps.gd
##
## Roda em headless: as checagens usam a geometria da câmera do minimapa
## (projeção), os nós e materiais do mundo simplificado e os layouts calculados
## (balões, rótulos), não pixels.

const MAIN_SCENE := "res://scenes/main/Main.tscn"

var _failures: int = 0
var _main: Node
var _world: ScenarioWorld
var _hud: Node
var _player: Node3D
var _minimap: Control


func _initialize() -> void:
	print("== Validação dos mapas ==")
	_main = load(MAIN_SCENE).instantiate()
	root.add_child(_main)
	var guard := 0
	while guard < 900:
		await process_frame
		guard += 1
		_world = _main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null:
			break
	_check(_world != null and _world.data != null, "Cenário gerado")
	if _world == null or _world.data == null:
		_finish()
		return
	_hud = _main.get_node_or_null("HUD")
	guard = 0
	while guard < 300 and _hud != null and not bool(_hud.get("_map_ready")):
		await process_frame
		guard += 1
	_check(_hud != null and bool(_hud.get("_map_ready")), "HUD ligou os mapas ao mundo")
	_player = get_first_node_in_group_safe("player") as Node3D
	_minimap = _hud.get_node_or_null("Root/Minimap") as Control

	await _check_minimap_basics()
	_check_style()
	await _check_theme()
	await _check_proxy_world()
	await _check_minimap_shape_and_camera()
	if _minimap.has_method("map_camera"):
		await _check_minimap_rotation()
		await _check_minimap_zoom()
		await _check_minimap_projection()
		await _check_north_marker()
	_check_gps_helpers()
	if _minimap.has_method("map_camera"):
		await _check_route_and_halo()
		await _check_street_names_and_readout()
	await _check_full_map()
	await _check_full_map_interaction()
	await _check_detail_tweaks()
	await _check_round_two()
	_finish()


func get_first_node_in_group_safe(group: String) -> Node:
	return root.get_tree().get_first_node_in_group(group)


# ------------------------------------------------------- Minimapa: base ----

func _check_minimap_basics() -> void:
	_check(_minimap != null, "HUD contém minimapa")
	if _minimap == null:
		return
	_check(_minimap.anchor_top >= 0.99 and _minimap.anchor_bottom >= 0.99,
		"Minimapa ancorado na parte inferior")
	_check(_minimap.anchor_left <= 0.01 and _minimap.offset_left < 100.0,
		"Minimapa à esquerda")
	var vp := _minimap.get_node_or_null("MinimapViewport") as SubViewport
	_check(vp != null, "Minimapa tem SubViewport próprio")
	_check(vp != null and vp.own_world_3d, "SubViewport do minimapa usa mundo próprio")


# --------------------------------------------------------------- Estilo ----

func _check_style() -> void:
	_check(MapStyle.abbreviate_street("Avenida Principal") == "Av. Principal"
			and MapStyle.abbreviate_street("Rua Residencial") == "R. Residencial"
			and MapStyle.abbreviate_street("Travessa X") == "Tv. X"
			and MapStyle.abbreviate_street("Beco") == "Beco",
		"Siglas de via: Av., R., Tv.")
	var rc := CityTypes.RoadClass
	var w := func(c: int) -> float: return MapStyle.road_width(c)
	_check(w.call(rc.HIGHWAY) >= w.call(rc.AVENUE) and w.call(rc.ARTERIAL) >= w.call(rc.AVENUE),
		"Rodovia/arterial ≥ avenida no mapa")
	_check(w.call(rc.AVENUE) > w.call(rc.STREET), "Avenida mais larga que rua no mapa")
	_check(w.call(rc.STREET) > w.call(rc.RESIDENTIAL) and w.call(rc.STREET) > w.call(rc.ACCESS),
		"Rua mais larga que residencial/acesso no mapa")
	var cols := {"terra": MapStyle.LAND, "quadra": MapStyle.BLOCK, "parque": MapStyle.PARK,
		"água": MapStyle.WATER, "via": MapStyle.ROAD_FILL}
	var names := cols.keys()
	var distinct := true
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Color = cols[names[i]]
			var b: Color = cols[names[j]]
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.04:
				distinct = false
				print("         cores parecidas: %s × %s" % [names[i], names[j]])
	_check(distinct, "Cores de terra, quadra, parque, água e via são distintas")
	_check(MapStyle.ROAD_OUTLINE.v < MapStyle.ROAD_FILL.v, "Contorno da via mais escuro que o preenchimento")
	_check(UiTheme.luminance(MapStyle.ROAD_FILL) > 0.85 and UiTheme.luminance(MapStyle.LAND) > 0.8,
		"Mapa claro: vias brancas e terra clara")
	_check(MapStyle.PARK.g > MapStyle.PARK.r and MapStyle.PARK.g > MapStyle.PARK.b,
		"Parques em verde (cor de mato)")


# ------------------------------------------------- Tema único (unify-ui-theme) ----

func _all_colors(node: Node, out: Array) -> void:
	for pn in ["font_color", "font_hover_color"]:
		if node is Control and (node as Control).has_theme_color_override(pn):
			out.append([node.name, (node as Control).get_theme_color(pn)])
	if node is Control:
		for sn in ["panel", "normal", "hover", "pressed", "fill", "background"]:
			if (node as Control).has_theme_stylebox_override(sn):
				var sb := (node as Control).get_theme_stylebox(sn)
				if sb is StyleBoxFlat:
					out.append([node.name, (sb as StyleBoxFlat).bg_color])
					if (sb as StyleBoxFlat).border_width_left + (sb as StyleBoxFlat).border_width_top \
							+ (sb as StyleBoxFlat).border_width_bottom > 0:
						out.append([node.name, (sb as StyleBoxFlat).border_color])
	for c in node.get_children():
		_all_colors(c, out)


func _is_theme_color(c: Color) -> bool:
	var rgb := Color(c.r, c.g, c.b, 1.0)
	for ok in [UiTheme.BLACK, UiTheme.PANEL, UiTheme.ELEVATED, UiTheme.LINE, UiTheme.TEXT,
			UiTheme.TEXT_MUTED, UiTheme.PURPLE, UiTheme.PURPLE_DEEP, UiTheme.ORANGE, UiTheme.SKY,
			UiTheme.PAPER, UiTheme.INK, UiTheme.INK_MUTED, UiTheme.PAPER_LINE, UiTheme.PAPER_HOVER,
			UiTheme.PURPLE_STRONG, UiTheme.PURPLE_STRONG_DEEP, UiTheme.SKY_STRONG,
			Color(0.027, 0.027, 0.043), Color.WHITE, Color.BLACK]:
		if rgb.is_equal_approx(ok):
			return true
	return false


func _check_theme() -> void:
	# Contraste do texto sobre o painel.
	var worst := 99.0
	for c in [UiTheme.TEXT, UiTheme.TEXT_MUTED, UiTheme.PURPLE, UiTheme.ORANGE, UiTheme.SKY]:
		worst = minf(worst, UiTheme.contrast(c, UiTheme.PANEL))
	_check(worst >= 4.5, "Texto e acentos têm contraste ≥ 4,5:1 sobre o painel preto (pior %.2f)" % worst)
	var worst_light := 99.0
	for c in [UiTheme.INK, UiTheme.INK_MUTED, UiTheme.PURPLE_STRONG, UiTheme.SKY_STRONG]:
		worst_light = minf(worst_light, UiTheme.contrast(c, UiTheme.PAPER))
	_check(worst_light >= 4.5, "Texto e acentos têm contraste ≥ 4,5:1 sobre o painel claro (pior %.2f)" % worst_light)
	_check(UiTheme.contrast(UiTheme.INK, UiTheme.ORANGE) >= 4.5, "Texto escuro legível sobre o laranja")
	var th := UiTheme.make_theme()
	_check(th.has_stylebox("panel", "PanelContainer") and th.has_stylebox("normal", "Button")
			and th.get_color("font_color", "Label") == UiTheme.TEXT,
		"UiTheme.make_theme() traz painel, botão e rótulo na paleta")
	# Fonte única: o MapStyle deriva do UiTheme.
	_check(MapStyle.ROUTE == UiTheme.PURPLE_STRONG and MapStyle.DESTINATION == UiTheme.ORANGE
			and MapStyle.PLAYER == UiTheme.SKY_STRONG,
		"Rota roxa, destino laranja e jogador azul vêm do UiTheme")
	# Ícones: toda categoria presente usa um dos três acentos.
	var accents := [UiTheme.PURPLE_STRONG, UiTheme.ORANGE, UiTheme.SKY_STRONG]
	var all_ok := true
	for cat in EstablishmentDefs.CATEGORY_GROUP_COLOR:
		all_ok = all_ok and accents.has(EstablishmentDefs.icon_color(cat))
	for poi in _world.data.pois:
		all_ok = all_ok and accents.has(EstablishmentDefs.icon_color(String(poi["category"])))
	_check(all_ok, "Todo lugar usa roxo, laranja ou azul claro")
	# HUD do jogo: só cores do tema.
	var cols: Array = []
	_all_colors(_hud, cols)
	var bad := ""
	for pair in cols:
		if not _is_theme_color(pair[1]):
			bad = "%s %s" % [pair[0], pair[1]]
	_check(cols.size() > 6 and bad == "", "HUD só usa cores do tema (%d verificadas; %s)" % [cols.size(), bad])
	# Tela de carregamento.
	var ls_script: Script = load("res://scripts/core/loading_screen.gd")
	var inst: Node = ls_script.new()
	root.add_child(inst)
	var lcols: Array = []
	_all_colors(inst, lcols)
	var bg: ColorRect = null
	for ch in inst.get_children():
		if ch is ColorRect:
			bg = ch
	var l_bad := ""
	for pair in lcols:
		if not _is_theme_color(pair[1]):
			l_bad = "%s %s" % [pair[0], pair[1]]
	_check(bg != null and bg.color == UiTheme.BLACK and l_bad == "",
		"Tela de carregamento: fundo preto e acentos do tema (%s)" % l_bad)
	inst.queue_free()
	# HUD do mapa completo (instancia limpa): sem o amarelo antigo.
	var fm: Control = _hud.get("_full_map")
	var fcols: Array = []
	_all_colors(fm, fcols)
	var f_bad := ""
	for pair in fcols:
		if not _is_theme_color(pair[1]) and not (pair[1] as Color).is_equal_approx(UiTheme.PANEL):
			f_bad = "%s %s" % [pair[0], pair[1]]
	_check(fcols.size() > 6 and f_bad == "", "HUD do mapa só usa cores do tema (%s)" % f_bad)
	_check(not (fm.get_script() as Script).get_script_constant_map().get("HUD_ACCENT", Color.BLACK).is_equal_approx(Color(1.0, 0.76, 0.05)),
		"Amarelo antigo removido da HUD do mapa")


# ------------------------------------------- Mundo simplificado (proxy) ----

const PROXY_ALLOWED := ["Sea", "Beach", "River", "IslandLand", "Blocks", "Parks",
	"SeaWall", "Railways", "RoadOutline", "RoadFill", "MedianOutline", "MedianFill"]


func _check_proxy_world() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	root.add_child(vp)
	var proxy := MinimapProxyBuilder.build(_world.data, vp)
	var names: Array[String] = []
	var only_allowed := true
	var all_unlit := true
	for child in proxy.get_children():
		names.append(String(child.name))
		if not PROXY_ALLOWED.has(String(child.name)):
			only_allowed = false
			print("         camada inesperada: ", child.name)
		if child is GeometryInstance3D:
			var gi := child as GeometryInstance3D
			var mat := _layer_material(gi)
			var code := (mat as ShaderMaterial).shader.code if mat is ShaderMaterial else ""
			if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
					or not code.contains("unshaded") or not code.contains("shadows_disabled"):
				all_unlit = false
				print("         camada com luz/sombra: ", child.name)
	_check(only_allowed, "Mundo do minimapa só tem camadas simplificadas (%s)" % ", ".join(names))
	_check(all_unlit, "Camadas do minimapa sem luz e sem sombra")

	var fill := proxy.get_node_or_null("RoadFill") as GeometryInstance3D
	var outline := proxy.get_node_or_null("RoadOutline") as GeometryInstance3D
	_check(fill != null and outline != null, "Vias em duas camadas: contorno + preenchimento")
	if fill != null and outline != null:
		var mf := _layer_material(fill)
		var mo := _layer_material(outline)
		_check(mf != null and mo != null and mo.render_priority < mf.render_priority,
			"Contorno da via desenhado abaixo do preenchimento")
		var rq := MinimapProxyBuilder.road_quads(_world.data)
		var qf: PackedVector2Array = rq["fill"][0]
		var qo: PackedVector2Array = rq["outline"][0]
		var wf := qf[0].distance_to(qf[3])
		var wo := qo[0].distance_to(qo[3])
		_check(wo > wf + 0.5, "Contorno mais largo que o preenchimento (%.1f > %.1f m)" % [wo, wf])
		_check(_albedo(fill).is_equal_approx(MapStyle.ROAD_FILL)
				and _albedo(outline).is_equal_approx(MapStyle.ROAD_OUTLINE),
			"Cores das vias vêm do MapStyle")
		_check((mf as ShaderMaterial).get_shader_parameter("fade_end") != null,
			"Material das camadas tem esmaecimento por distância")
	var blocks := proxy.get_node_or_null("Blocks") as GeometryInstance3D
	var parks := proxy.get_node_or_null("Parks") as GeometryInstance3D
	_check(blocks != null and _albedo(blocks).is_equal_approx(MapStyle.BLOCK)
			and parks != null and _albedo(parks).is_equal_approx(MapStyle.PARK),
		"Quadras e praças com as cores do MapStyle")

	# Custo fixo: dados com 3× mais vias e quadras geram o MESMO número de nós.
	var big := _bigger_data(_world.data)
	var vp2 := SubViewport.new()
	vp2.own_world_3d = true
	root.add_child(vp2)
	var proxy2 := MinimapProxyBuilder.build(big, vp2)
	_check(proxy2.get_child_count() == proxy.get_child_count(),
		"Nós de desenho não crescem com vias/quadras (%d = %d)" % [
			proxy.get_child_count(), proxy2.get_child_count()])
	vp.queue_free()
	vp2.queue_free()
	await process_frame


func _layer_material(gi: GeometryInstance3D) -> Material:
	if gi.material_override != null:
		return gi.material_override
	if gi is MultiMeshInstance3D:
		var mm := (gi as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null:
			return mm.mesh.surface_get_material(0)
	if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
		return (gi as MeshInstance3D).mesh.surface_get_material(0)
	return null


func _albedo(gi: GeometryInstance3D) -> Color:
	var m := _layer_material(gi)
	if m is ShaderMaterial:
		var c = (m as ShaderMaterial).get_shader_parameter("albedo")
		if c is Color:
			return c
	if m is StandardMaterial3D:
		return (m as StandardMaterial3D).albedo_color
	return Color(0, 0, 0, 0)


func _bigger_data(src: CityMapData) -> CityMapData:
	var d := CityMapData.new()
	d.extent_x = src.extent_x
	d.extent_z = src.extent_z
	for k in 3:
		var off := Vector2(float(k) * 3.0, 0.0)
		for road in src.roads:
			var r: Dictionary = road.duplicate()
			r["a"] = (road["a"] as Vector2) + off
			r["b"] = (road["b"] as Vector2) + off
			d.roads.append(r)
		for block in src.blocks:
			var b: Dictionary = block.duplicate()
			b["rect"] = Rect2((block["rect"] as Rect2).position + off, (block["rect"] as Rect2).size)
			d.blocks.append(b)
	return d


# ------------------------------------------- Minimapa: forma e câmera ----

var _test_cam: Camera3D


## Coloca o jogador parado em `pos`, com o corpo virado para `body_yaw` e a
## câmera de teste (a "câmera do jogo") atrás dele olhando para `cam_yaw`.
## Yaw: frente = (−sin yaw, 0, −cos yaw); 0 = norte (−Z), −90° = leste.
func _pose(pos: Vector3, cam_yaw: float, body_yaw: float = INF) -> void:
	if _test_cam == null:
		_test_cam = Camera3D.new()
		_test_cam.fov = 60.0
		root.add_child(_test_cam)
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = pos
	var visual := _player.get_node_or_null("Visual") as Node3D
	if visual != null:
		visual.global_rotation = Vector3(0.0, cam_yaw if body_yaw == INF else body_yaw, 0.0)
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	_test_cam.global_position = pos - fwd * 4.0 + Vector3(0.0, 2.2, 0.0)
	_test_cam.look_at(pos + fwd * 6.0 + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_test_cam.make_current()


func _settle(frames: int = 4) -> void:
	for i in frames:
		await process_frame
	if _minimap.has_method("refresh_now"):
		_minimap.call("refresh_now")


func _check_minimap_shape_and_camera() -> void:
	var sz := _minimap.size
	var ratio := sz.x / maxf(1.0, sz.y)
	_check(ratio >= 1.5 and ratio <= 1.7, "Minimapa retangular paisagem (razão %.2f)" % ratio)
	_check(absf(sz.x - 288.0) <= 16.0 and absf(sz.y - 180.0) <= 12.0,
		"Minimapa com cerca de 288 × 180 (%.0f × %.0f)" % [sz.x, sz.y])
	var vis := _minimap.get_viewport_rect().size
	var gr := _minimap.get_global_rect()
	_check(gr.position.x <= 32.0 and vis.y - gr.end.y <= 32.0,
		"Minimapa a ≤ 32 px da esquerda (%.0f) e de baixo (%.0f)" % [
			gr.position.x, vis.y - gr.end.y])
	var surface := _minimap.get_node_or_null("Surface") as CanvasItem
	_check(surface != null and surface.material == null,
		"Imagem do minimapa sem máscara circular")
	_check(_minimap.get_node_or_null("Frame") != null, "Minimapa tem moldura (Frame)")
	if not _minimap.has_method("map_camera"):
		_check(false, "Minimapa expõe a câmera inclinada (map_camera)")
		return
	var east := -PI * 0.5
	await _pose(Vector3(-25.0, 0.1, 0.0), east)
	await _settle()
	var cam: Camera3D = _minimap.call("map_camera")
	_check(cam.projection == Camera3D.PROJECTION_PERSPECTIVE, "Câmera do minimapa em perspectiva")
	var pitch := rad_to_deg(-cam.global_rotation.x)
	var to_player := Vector3(_player.global_position.x, 0.0, _player.global_position.z) - cam.global_position
	var view_angle := rad_to_deg(asin(-to_player.normalized().y))
	_check(absf(view_angle - 35.0) <= 1.5 and pitch <= 30.0,
		"Câmera de horizonte: jogador visto a %.1f° do chão (inclinação %.1f°)" % [view_angle, pitch])
	var ps: Vector2 = _minimap.call("player_screen")
	_check(ps.y > sz.y * 2.0 / 3.0 and absf(ps.x - sz.x * 0.5) <= 4.0,
		"Jogador no terço inferior e centralizado (%.1f, %.1f)" % [ps.x, ps.y])
	# Ruas convergem: 10 m de chão no quinto superior do quadro aparecem com no
	# máximo metade da largura dos mesmos 10 m na altura do jogador.
	var near_w := _screen_width(Vector3(-25.0, 0.0, -5.0), Vector3(-25.0, 0.0, 5.0))
	var far_x := -25.0
	for i in 400:
		var s: Vector2 = _minimap.call("world_to_screen", Vector3(far_x, 0.0, 0.0), false)
		if s == Vector2.INF or s.y <= sz.y * 0.2:
			break
		far_x += 0.5
	var far_w := _screen_width(Vector3(far_x, 0.0, -5.0), Vector3(far_x, 0.0, 5.0))
	_check(far_w > 0.0 and far_w <= near_w * 0.5,
		"Chão converge no horizonte (%.1f px no quinto superior ≤ metade de %.1f px)" % [far_w, near_w])
	# Mais chão à frente do que atrás.
	var depth := _ground_depths(cam)
	_check(depth.x >= 2.0 * depth.y,
		"Chão visível à frente ≥ 2× o de trás (%.1f m × %.1f m)" % [depth.x, depth.y])


func _screen_width(a: Vector3, b: Vector3) -> float:
	var sa: Vector2 = _minimap.call("world_to_screen", a, false)
	var sb: Vector2 = _minimap.call("world_to_screen", b, false)
	if sa == Vector2.INF or sb == Vector2.INF:
		return -1.0
	return sa.distance_to(sb)


## (profundidade à frente, profundidade atrás) do chão visível, medidas a partir
## do jogador ao longo da linha central do minimapa.
func _ground_depths(cam: Camera3D) -> Vector2:
	var vp_size := Vector2(cam.get_viewport().size)
	var p := Vector2(_player.global_position.x, _player.global_position.z)
	var fwd3 := -cam.global_basis.z
	var fwd := Vector2(fwd3.x, fwd3.z).normalized()
	var res := Vector2.ZERO
	var k := 0
	for sy in [1.0, vp_size.y - 1.0]:
		var o := cam.project_ray_origin(Vector2(vp_size.x * 0.5, sy))
		var n := cam.project_ray_normal(Vector2(vp_size.x * 0.5, sy))
		var t := -o.y / n.y if n.y < -0.0001 else 1e6
		var hit := o + n * t
		var along := (Vector2(hit.x, hit.z) - p).dot(fwd)
		if k == 0:
			res.x = along
		else:
			res.y = -along
		k += 1
	return res


# --------------------------------------- Minimapa: rotação, zoom, "N" ----

func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)


func _check_minimap_rotation() -> void:
	var p := Vector3(-25.0, 0.1, -6.0)
	await _pose(p, 0.0)
	await _settle()
	var y0: float = _minimap.call("camera_yaw")
	var cam: Camera3D = _minimap.call("map_camera")
	var cam_yaw0 := cam.global_rotation.y
	# Só o corpo gira (câmera parada): o mapa não gira.
	await _pose(p, 0.0, -PI * 0.5)
	await _settle()
	var y1: float = _minimap.call("camera_yaw")
	_check(absf(_wrap(y1 - y0)) < 0.01 and absf(_wrap(cam.global_rotation.y - cam_yaw0)) < 0.01,
		"Girar só o corpo não gira o minimapa (Δ = %.3f rad)" % _wrap(y1 - y0))
	# A câmera do jogo gira 90° para a direita: o mapa gira junto.
	await _pose(p, -PI * 0.5, -PI * 0.5)
	await _settle()
	var y2: float = _minimap.call("camera_yaw")
	_check(absf(_wrap(y2 - (y0 - PI * 0.5))) < 0.02
			and absf(_wrap(cam.global_rotation.y - (cam_yaw0 - PI * 0.5))) < 0.02,
		"Girar a câmera do jogo 90° gira o minimapa 90° (Δ = %.1f°)" % rad_to_deg(_wrap(y2 - y0)))
	# O que estava à direita agora está à frente (para cima).
	var ahead: Vector2 = _minimap.call("world_to_screen", p + Vector3(15.0, -0.1, 0.0), false)
	var ps: Vector2 = _minimap.call("player_screen")
	_check(ahead != Vector2.INF and ahead.y < ps.y - 10.0 and absf(ahead.x - ps.x) < 6.0,
		"Após girar, o chão a leste aparece à frente do jogador")


func _check_minimap_zoom() -> void:
	await _pose(Vector3(-25.0, 0.1, -6.0), 0.0)
	_minimap.set("speed_override", 0.0)
	for i in 120:
		await process_frame
	var z0: float = _minimap.call("zoom_factor")
	_check(absf(z0 - 1.0) < 0.02, "Parado, zoom do minimapa ≈ 1,0 (%.2f)" % z0)
	# Corrida por 2 s a ~60 Hz (passo fixo, sem depender do relógio real).
	_minimap.set_process(false)
	_minimap.set("speed_override", 6.5)
	var prev := z0
	var max_jump := 0.0
	for i in 120:
		_minimap.call("_update_speed", 1.0 / 60.0)
		var z: float = _minimap.call("zoom_factor")
		max_jump = maxf(max_jump, absf(z - prev) / prev)
		prev = z
	_check(prev > 1.3, "Correndo 2 s, o minimapa mostra mais chão (zoom %.2f)" % prev)
	_check(max_jump < 0.10,
		"Zoom sobe de forma gradual (maior salto por quadro %.1f%%)" % (max_jump * 100.0))
	_minimap.set("speed_override", 0.0)
	for i in 120:
		_minimap.call("_update_speed", 1.0 / 60.0)
	var z_back: float = _minimap.call("zoom_factor")
	_check(z_back < 1.05, "Ao parar, o zoom volta (%.2f)" % z_back)
	_minimap.set("speed_override", -1.0)
	_minimap.set_process(true)
	_check(not _minimap.has_method("cycle_zoom") and not _minimap.has_method("zoom_name"),
		"Zoom por tecla (cycle_zoom/zoom_name) removido")


func _check_minimap_projection() -> void:
	# Jogador no meio da rua, olhando para a Praça Norte (+Z, "sul" do mundo).
	await _pose(Vector3(0.0, 0.1, 20.0), PI)
	await _settle()
	var praca := Vector3(0.0, 0.0, ScenarioPlan.STREET_ASPHALT_END + 2.0)
	var s: Vector2 = _minimap.call("world_to_screen", praca, true)
	var inner: Rect2 = _minimap.call("inner_rect")
	_check(s != Vector2.INF and inner.has_point(s), "Praça Norte à frente cai dentro do quadro")
	var behind := Vector3(0.0, 0.0, 20.0) + Vector3(0.0, 0.0, -400.0)
	var cam: Camera3D = _minimap.call("map_camera")
	var far_behind := cam.global_position + cam.global_basis.z * 50.0
	_check(_minimap.call("world_to_screen", far_behind, true) == Vector2.INF,
		"Ponto atrás da câmera é descartado")
	_check(_minimap.call("world_to_screen", behind, true) == Vector2.INF,
		"Ponto fora do quadro é descartado")


func _check_north_marker() -> void:
	var w := _minimap.size.x
	var p := Vector3(-25.0, 0.1, -6.0)
	var cases := [[0.0, "top", "norte"], [-PI * 0.5, "left", "leste"], [PI, "bottom", "sul"]]
	for c in cases:
		await _pose(p, float(c[0]))
		await _settle()
		var edge: String = _minimap.call("north_marker_edge")
		var pos: Vector2 = _minimap.call("north_marker_position")
		var ok := edge == String(c[1])
		if edge == "top":
			ok = ok and absf(pos.x - w * 0.5) < 2.0
		_check(ok, "Câmera para %s: \"N\" na borda %s (%s em %.0f, %.0f)" % [
			c[2], c[1], edge, pos.x, pos.y])
	# Com rota ativa, o "N" nunca cobre a caixa de distância (câmera a noroeste
	# leva o "N" para o canto superior esquerdo).
	var gps: GpsRouter = _hud.get("_gps")
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	var clear := true
	for k in 16:
		await _pose(p, TAU * float(k) / 16.0)
		await _settle(1)
		var box: Rect2 = _minimap.call("readout_rect")
		var pos: Vector2 = _minimap.call("north_marker_position")
		var r := 9.0
		if box.size != Vector2.ZERO and box.intersects(Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0)):
			clear = false
	_check(clear, "\"N\" nunca cobre a distância (16 direções)")
	gps.clear()


func _poi(poi_name: String) -> Dictionary:
	for poi in _world.data.pois:
		if String(poi.get("name", "")) == poi_name:
			return poi
	return {}


# ------------------------------------------------- GPS: distância e ruas ----

## Malha sintética longa (avenida de 1,2 km × rua de 600 m) para medir
## distâncias maiores que o cenário de 100 m.
func _long_graph() -> RoadGraph:
	var d := CityMapData.new()
	d.extent_x = 1400.0
	d.extent_z = 1400.0
	d.roads.append({"id": 0, "a": Vector2(-600, 0), "b": Vector2(600, 0),
		"class": CityTypes.RoadClass.AVENUE, "width": 20.0, "one_way": false,
		"dir": Vector2.RIGHT, "name": "Avenida Principal"})
	d.roads.append({"id": 1, "a": Vector2(0, 0), "b": Vector2(0, 600),
		"class": CityTypes.RoadClass.STREET, "width": 12.0, "one_way": false,
		"dir": Vector2.DOWN, "name": "Rua Residencial"})
	d.intersections.append({"id": 0, "pos": Vector2(0, 0), "roads": [0, 1]})
	d.intersections.append({"id": 1, "pos": Vector2(-600, 0), "roads": [0]})
	d.intersections.append({"id": 2, "pos": Vector2(600, 0), "roads": [0]})
	d.intersections.append({"id": 3, "pos": Vector2(0, 600), "roads": [1]})
	var g := RoadGraph.new()
	g.build(d)
	return g


func _check_gps_helpers() -> void:
	var gps := GpsRouter.new()
	gps.setup(_long_graph())
	var rev0 := gps.revision
	var target := {"name": "Destino", "pos": Vector3(0, 0, 590)}
	gps.set_destination(Vector3(-250, 0, 0), target)
	_check(gps.is_active() and gps.revision > rev0, "Rota sintética calculada (revisão sobe)")
	var d0 := gps.remaining_distance(Vector3(-250, 0, 0))
	var d1 := gps.remaining_distance(Vector3(-150, 0, 0))
	_check(absf((d0 - d1) - 100.0) <= 2.0,
		"Andar 100 m na rota reduz a distância em 100 ± 2 m (%.1f m)" % (d0 - d1))
	_check(MapStyle.format_distance(12940.0) == "12,9 km",
		"12 940 m → \"12,9 km\" (%s)" % MapStyle.format_distance(12940.0))
	_check(MapStyle.format_distance(850.0) == "850 m",
		"850 m → \"850 m\" (%s)" % MapStyle.format_distance(850.0))
	_check(MapStyle.format_distance(1000.0) == "1,0 km", "1 000 m → \"1,0 km\"")
	var runs := gps.road_runs_ahead(Vector3(-250, 0, 0), 2)
	var names: Array[String] = []
	for r in runs:
		names.append(String(r["name"]))
	_check(names == ["Avenida Principal", "Rua Residencial"],
		"Ruas à frente na rota: %s" % ", ".join(names))
	var runs2 := gps.road_runs_ahead(Vector3(0, 0, 100), 2)
	_check(runs2.size() == 1 and String(runs2[0]["name"]) == "Rua Residencial",
		"Depois da curva, a rua atual é a Rua Residencial")
	var rev1 := gps.revision
	gps.clear()
	_check(gps.revision > rev1 and gps.road_runs_ahead(Vector3.ZERO).is_empty(),
		"Limpar a rota sobe a revisão e não deixa ruas")


# --------------------------------------------- Rota, halo, balões, distância ----

func _check_route_and_halo() -> void:
	var vp := _minimap.get_node("MinimapViewport")
	var fill := vp.get_node_or_null("RouteFill") as MeshInstance3D
	var halo := vp.get_node_or_null("Halo") as MeshInstance3D
	_check(fill != null and halo != null, "Minimapa tem fita da rota e halo no chão")
	if fill == null or halo == null:
		return
	var gps: GpsRouter = _hud.get("_gps")
	gps.clear()
	await _pose(Vector3(-16.0, 0.1, 6.0), -PI * 0.5)
	await _settle()
	_check(not fill.visible or fill.mesh == null, "Sem rota, não há fita roxa")
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	await _settle()
	_check(fill.visible and fill.mesh != null and fill.mesh.get_surface_count() > 0,
		"Com rota, a fita roxa existe no chão")
	var n0: int = _minimap.get("route_rebuilds")
	for i in 30:
		await process_frame
	var n1: int = _minimap.get("route_rebuilds")
	_check(n1 == n0, "Parado e sem mudar a rota, a fita não é reconstruída (%d → %d)" % [n0, n1])
	await _pose(Vector3(-8.0, 0.1, 3.0), -PI * 0.5)
	await _settle()
	var n2: int = _minimap.get("route_rebuilds")
	_check(n2 > n1, "Andando na rota, a fita é recortada (reconstruída)")
	var hp := halo.global_position
	_check(absf(hp.x - _player.global_position.x) < 0.01 and absf(hp.z - _player.global_position.z) < 0.01
			and absf(hp.y) < 0.05, "Halo segue o jogador no chão")
	gps.clear()
	await _settle()
	_check(not fill.visible, "Ao limpar a rota, a fita some")


func _check_street_names_and_readout() -> void:
	var gps: GpsRouter = _hud.get("_gps")
	gps.clear()
	await _pose(Vector3(-16.0, 0.1, 6.0), -PI * 0.5)
	await _settle()
	_check(String(_minimap.call("distance_text")) == "", "Sem rota: nenhuma distância")
	_check(_minimap.get("balloons") == null and not _minimap.has_method("_draw_balloon"),
		"Minimapa não usa balões para nomes de rua")
	var labels: Array = _minimap.get("street_labels")
	var texts: Array[String] = []
	for l in labels:
		texts.append(String(l["text"]))
	_check(texts.has("Av. Principal") and texts.has("R. Residencial"),
		"Nomes abreviados escritos no chão: %s" % ", ".join(texts))
	var vp := _minimap.get_node("MinimapViewport")
	var shown := 0
	var flat := true
	var styled := true
	for child in vp.get_children():
		var lbl := child as Label3D
		if lbl == null or not lbl.visible:
			continue
		shown += 1
		if lbl.global_transform.basis.z.normalized().dot(Vector3.UP) < 0.99:
			flat = false
		if lbl.modulate != MapStyle.STREET_LABEL or lbl.outline_size != 0 \
				or lbl.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			styled = false
	_check(shown == labels.size() and shown > 0 and flat,
		"Nomes deitados sobre a via (%d no chão)" % shown)
	_check(styled, "Nomes em cinza bem clarinho, sem contorno nem balão")
	var half_med := ScenarioPlan.AVE_MEDIAN_W * 0.5
	var off_median := true
	var on_road := true
	for l in labels:
		var p: Vector3 = l["pos"]
		if String(l["text"]) == "Av. Principal":
			if absf(p.z) < half_med + 1.0:
				off_median = false
			if absf(p.z) > ScenarioPlan.AVE_CARRIAGE_OUTER:
				on_road = false
	_check(off_median and on_road, "Nome da avenida numa pista, fora do canteiro central")
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	await _settle()
	var inner: Rect2 = _minimap.call("inner_rect")
	var txt := String(_minimap.call("distance_text"))
	var box: Rect2 = _minimap.call("readout_rect")
	var expected := MapStyle.format_distance(gps.remaining_distance(_player.global_position))
	_check(txt == expected and box.size != Vector2.ZERO and inner.encloses(box)
			and box.position.x < inner.position.x + 8.0 and box.position.y < inner.position.y + 8.0,
		"Distância no canto superior esquerdo (%s)" % txt)
	# Girando a câmera, os nomes nunca ficam de cabeça para baixo na tela.
	var all_ok := true
	var flipped := false
	var first_dir := {}
	for k in 8:
		await _pose(Vector3(-16.0, 0.1, 6.0), TAU * float(k) / 8.0)
		await _settle(1)
		_minimap.call("refresh_now")
		for l in _minimap.get("street_labels"):
			var p: Vector3 = l["pos"]
			var dir: Vector2 = l["dir"]
			var s0: Vector2 = _minimap.call("world_to_screen", p, false)
			var s1: Vector2 = _minimap.call("world_to_screen", p + Vector3(dir.x, 0.0, dir.y), false)
			if s0 == Vector2.INF or s1 == Vector2.INF:
				continue
			if (s1 - s0).normalized().x < -0.3:
				all_ok = false
			var key := String(l["text"])
			if first_dir.has(key) and (first_dir[key] as Vector2).dot(dir) < -0.9:
				flipped = true
			elif not first_dir.has(key):
				first_dir[key] = dir
	_check(all_ok, "Girando o mapa, nenhum nome fica de cabeça para baixo")
	_check(flipped, "O nome vira 180° quando a câmera dá a volta")
	gps.clear()


# --------------------------------------------------------- Mapa completo ----

func _check_full_map() -> void:
	var fm = _hud.get("_full_map")
	_check(fm != null, "HUD tem o mapa completo")
	if fm == null:
		return
	var consts: Dictionary = (fm.get_script() as Script).get_script_constant_map()
	var same: bool = (consts.get("LAND_COLOR") == MapStyle.LAND
		and consts.get("BLOCK_COLOR") == MapStyle.BLOCK
		and consts.get("PARK_COLOR") == MapStyle.PARK
		and consts.get("WATER_COLOR") == MapStyle.WATER
		and consts.get("ROAD_COLOR") == MapStyle.ROAD_FILL)
	_check(same, "Mapa completo usa as cores do MapStyle (terra, quadra, parque, água, via)")
	_check(consts.get("ROUTE_COLOR") == MapStyle.ROUTE and consts.get("PLAYER_COLOR") == MapStyle.PLAYER,
		"Rota e jogador em roxo no mapa completo")
	_check(not consts.has("DISTRICT_TINT"), "Mapa completo não pinta distritos")

	# Abre como o jogador (M) e verifica rótulos de rua.
	await _pose(Vector3(-16.0, 0.1, 6.0), -PI * 0.5)
	fm.call("open")
	for i in 6:
		await process_frame
	_check(not _minimap.is_visible_in_tree(), "Com o mapa aberto, o minimapa some")
	var has_labels: bool = fm.has_method("street_labels")
	_check(has_labels, "Mapa completo calcula rótulos de rua")
	if has_labels:
		var labels: Array = fm.call("street_labels")
		var texts: Array[String] = []
		var upright := true
		for l in labels:
			texts.append(String(l["text"]))
			var ang := float(l["angle"])
			if ang < -PI * 0.5 - 0.001 or ang > PI * 0.5 + 0.001:
				upright = false
		_check(texts.has("Av. Principal") and texts.has("R. Residencial"),
			"Nomes das ruas abreviados ao longo das vias: %s" % ", ".join(texts))
		var med: Dictionary = MinimapProxyBuilder.median_quads(_world.data)
		var clear_med := true
		for l in labels:
			for quad in med["fill"]:
				var sq := PackedVector2Array()
				for pt in quad:
					sq.append(fm.call("_world_to_screen", pt))
				if not Geometry2D.intersect_polygons(l["poly"], sq).is_empty():
					clear_med = false
		_check(clear_med, "Nenhum nome sobre o canteiro central")
		_check(upright, "Nenhum nome de rua de cabeça para baixo")
		var no_overlap := true
		var badges: Array = fm.call("poi_screen_rects")
		for i in labels.size():
			var poly_i: PackedVector2Array = labels[i]["poly"]
			for j in range(i + 1, labels.size()):
				if not Geometry2D.intersect_polygons(poly_i, labels[j]["poly"]).is_empty():
					no_overlap = false
			for b in badges:
				var r: Rect2 = b
				var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y),
					r.end, Vector2(r.position.x, r.end.y)])
				if not Geometry2D.intersect_polygons(poly_i, rp).is_empty():
					no_overlap = false
		_check(no_overlap, "Rótulos de rua não se sobrepõem entre si nem aos lugares")
	# Definir destino pelo mapa reestilizado: rota aparece nos dois mapas.
	var gps: GpsRouter = _hud.get("_gps")
	gps.clear()
	fm.call("select_poi", _poi("Praça Norte"))
	fm.call("confirm_destination")
	await process_frame
	_check(gps.is_active(), "Selecionar lugar + definir destino traça a rota")
	if has_labels:
		fm.call("_rebuild_draw_items")
		var lr: Array = fm.call("street_labels")
		var lt: Array[String] = []
		for l in lr:
			lt.append(String(l["text"]))
		_check(lt.has("Av. Principal") and lt.has("R. Residencial"),
			"Com rota ativa, os nomes das ruas continuam visíveis (%s)" % ", ".join(lt))
	fm.call("close")
	for i in 3:
		await process_frame
	await _settle()
	var fill := _minimap.get_node("MinimapViewport").get_node_or_null("RouteFill") as MeshInstance3D
	_check(_minimap.is_visible_in_tree() and fill != null and fill.visible,
		"Ao fechar o mapa, o minimapa volta já com a rota")
	gps.clear()

	# Via curta (menor que o nome na tela) fica sem rótulo.
	if has_labels:
		var d := CityMapData.new()
		d.extent_x = 400.0
		d.extent_z = 400.0
		d.roads.append({"id": 0, "a": Vector2(-150, 0), "b": Vector2(150, 0),
			"class": CityTypes.RoadClass.AVENUE, "width": 20.0, "name": "Avenida Longa"})
		d.roads.append({"id": 1, "a": Vector2(50, 0), "b": Vector2(50, 4),
			"class": CityTypes.RoadClass.ACCESS, "width": 4.0, "name": "Travessa Muito Curta"})
		var fm2: Control = (fm.get_script() as Script).new()
		_hud.add_child(fm2)
		fm2.call("setup", d, null, null, null)
		fm2.call("open")
		for i in 6:
			await process_frame
		var l2: Array = fm2.call("street_labels")
		var t2: Array[String] = []
		for l in l2:
			t2.append(String(l["text"]))
		_check(t2.has("Av. Longa") and not t2.has("Tv. Muito Curta"),
			"Via curta demais fica sem nome (%s)" % ", ".join(t2))
		fm2.call("close")
		fm2.queue_free()


# ------------------------------- Mapa completo interativo (interactive-world-map)

func _mouse_button(pos: Vector2, button: int, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = button
	e.pressed = pressed
	return e


func _mouse_move(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	return e


func _click_at(fm: Control, pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	fm.call("_on_canvas_input", _mouse_button(pos, button, true))
	fm.call("_on_canvas_input", _mouse_button(pos, button, false))


func _hud_overlap(rects: Dictionary) -> String:
	var keys := rects.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a: Rect2 = rects[keys[i]]
			var b: Rect2 = rects[keys[j]]
			if a.has_area() and b.has_area() and a.intersects(b):
				return "%s x %s" % [keys[i], keys[j]]
	return ""


func _check_full_map_interaction() -> void:
	var fm: Control = _hud.get("_full_map")
	var gps: GpsRouter = _hud.get("_gps")
	await _pose(Vector3(-16.0, 0.1, 6.0), -PI * 0.5)
	gps.clear()
	fm.call("open")
	for i in 8:
		await process_frame
	var vsize: Vector2 = fm.size
	var map_rect: Rect2 = fm.get("_map_rect")

	# --- Tela cheia e HUD flutuante ------------------------------------------
	_check(map_rect == Rect2(Vector2.ZERO, vsize) and vsize.x >= 900.0,
		"Mapa ocupa a janela inteira (%s)" % str(vsize))
	_check(fm.get_node_or_null("Sidebar") == null and fm.get_node_or_null("Panel") == null
			and fm.find_child("Sidebar", true, false) == null,
		"Sem painel moldurado nem barra lateral")
	var hint_texts := PackedStringArray()
	for l in fm.find_child("Hints", true, false).find_children("*", "Label", true, false):
		hint_texts.append((l as Label).text)
	var hints_ok := true
	for w in ["CLIQUE", "destino", "DIREITO", "limpar", "SCROLL", "zoom", "ARRASTAR", "mover"]:
		hints_ok = hints_ok and hint_texts.has(w)
	_check(hints_ok, "Barra de dicas: CLIQUE/DIREITO/SCROLL/ARRASTAR (%s)" % ", ".join(hint_texts))
	_check(fm.find_child("DestinationChip", true, false) != null
			and not (fm.find_child("DestinationChip", true, false) as Control).visible,
		"Sem destino, o chip do destino não aparece")

	# --- Zoom ancorado e limites ---------------------------------------------
	var c := map_rect.get_center() + Vector2(60.0, 40.0)
	fm.call("_zoom_by", 3.0, c)
	var w0: Vector2 = fm.call("_screen_to_world", c)
	fm.call("finish_zoom")
	var back: Vector2 = fm.call("_world_to_screen", w0)
	_check(back.distance_to(c) < 1.5, "Zoom mantém o ponto sob o cursor (%.2f px)" % back.distance_to(c))
	fm.call("_zoom_by", 100.0, c)
	fm.call("finish_zoom")
	var zmax: float = fm.get("_zoom")
	fm.call("_zoom_by", 0.0001, c)
	fm.call("finish_zoom")
	var zmin: float = fm.get("_zoom")
	_check(is_equal_approx(zmax, 8.0) and is_equal_approx(zmin, 1.0),
		"Zoom limitado entre 1× e 8× (%.1f, %.1f)" % [zmax, zmin])
	var before_keys: float = fm.get("_zoom_target")
	fm.call("handle_key", KEY_EQUAL)
	fm.call("handle_key", KEY_EQUAL)
	var after_plus: float = fm.get("_zoom_target")
	fm.call("handle_key", KEY_MINUS)
	_check(after_plus > before_keys and float(fm.get("_zoom_target")) < after_plus,
		"Teclas + e − mudam o zoom")
	fm.call("handle_key", KEY_HOME)
	_check(is_equal_approx(float(fm.get("_zoom")), 1.0) and is_equal_approx(float(fm.get("_zoom_target")), 1.0),
		"Home restaura a cidade inteira")

	# --- Arrastar -------------------------------------------------------------
	fm.call("_zoom_by", 4.0, map_rect.get_center())
	fm.call("finish_zoom")
	var start := map_rect.get_center() + Vector2(40.0, 0.0)
	var wd: Vector2 = fm.call("_screen_to_world", start)
	var center_before: Vector2 = fm.get("_view_center")
	fm.call("_on_canvas_input", _mouse_button(start, MOUSE_BUTTON_LEFT, true))
	fm.call("_on_canvas_input", _mouse_move(start + Vector2(-100.0, 0.0)))
	fm.call("_on_canvas_input", _mouse_button(start + Vector2(-100.0, 0.0), MOUSE_BUTTON_LEFT, false))
	fm.set("_inertia", Vector2.ZERO)
	var wd_screen: Vector2 = fm.call("_world_to_screen", wd)
	_check(wd_screen.distance_to(start + Vector2(-100.0, 0.0)) < 1.5,
		"Arrastar 100 px: o ponto sob o cursor o acompanha (%.2f px)"
		% wd_screen.distance_to(start + Vector2(-100.0, 0.0)))
	_check(gps.is_active() == false, "Arrastar não marca destino")
	var center_mid: Vector2 = fm.get("_view_center")
	_check(not center_mid.is_equal_approx(center_before), "Arrastar move a vista")
	# Micro-movimento = clique, não arrasto.
	var p2 := map_rect.get_center() + Vector2(0.0, 120.0)
	var cb: Vector2 = fm.get("_view_center")
	fm.call("_on_canvas_input", _mouse_button(p2, MOUSE_BUTTON_LEFT, true))
	fm.call("_on_canvas_input", _mouse_move(p2 + Vector2(2.0, 0.0)))
	fm.call("_on_canvas_input", _mouse_button(p2 + Vector2(2.0, 0.0), MOUSE_BUTTON_LEFT, false))
	_check((fm.get("_view_center") as Vector2).is_equal_approx(cb),
		"2 px de movimento é clique: o mapa não se move")
	gps.clear()
	# Não sai dos limites da cidade.
	fm.call("_on_canvas_input", _mouse_button(start, MOUSE_BUTTON_LEFT, true))
	fm.call("_on_canvas_input", _mouse_move(start + Vector2(9000.0, 9000.0)))
	fm.call("_on_canvas_input", _mouse_button(start, MOUSE_BUTTON_LEFT, false))
	fm.set("_inertia", Vector2.ZERO)
	_check(_world.data.bounds().grow(0.01).has_point(fm.get("_view_center")),
		"Arrastar longe não sai dos limites da cidade")

	# --- Centralizar no jogador ----------------------------------------------
	fm.call("handle_key", KEY_SPACE)
	var ps: Vector2 = fm.call("_player_screen")
	_check(ps.distance_to(map_rect.get_center()) < 2.0 and float(fm.get("_zoom")) > 3.0,
		"Espaço centraliza no jogador mantendo o zoom (%.1f px do centro)"
		% ps.distance_to(map_rect.get_center()))

	# --- Cartão, hover e destino pelo cartão ---------------------------------
	fm.call("handle_key", KEY_HOME)
	var plaza_pos: Vector3 = _poi("Praça Norte")["pos"]
	fm.call("_zoom_by", 8.0, map_rect.get_center())
	fm.call("finish_zoom")
	fm.set("_view_center", Vector2(plaza_pos.x, plaza_pos.z))
	fm.call("_pan_screen", Vector2.ZERO)
	var items: Array = fm.get("_draw_items")
	var poi_item: Dictionary = {}
	for it in items:
		if not it.has("cluster") and map_rect.grow(-60.0).has_point(it["pos"]):
			poi_item = it
			break
	_check(not poi_item.is_empty(), "Em zoom alto há um ícone individual para clicar")
	if not poi_item.is_empty():
		var ipos: Vector2 = poi_item["pos"]
		fm.call("_on_canvas_input", _mouse_move(ipos + Vector2(3.0, 2.0)))
		_check(not (fm.get("_hover") as Dictionary).is_empty(), "Passar o mouse destaca o ícone")
		fm.call("_on_canvas_input", _mouse_move(ipos + Vector2(200.0, 150.0)))
		_check((fm.get("_hover") as Dictionary).is_empty(), "Sair do ícone remove o destaque")
		_click_at(fm, ipos)
		for i in 3:
			await process_frame
		var card: Control = fm.find_child("Card", true, false)
		var crect: Rect2 = fm.call("card_screen_rect")
		_check(card.visible and crect.has_area(), "Clicar no ícone abre o cartão")
		_check(map_rect.encloses(crect), "Cartão fica inteiro dentro do mapa")
		_check(not crect.has_point(ipos), "Cartão não cobre o ícone")
		var overlap := ""
		var hr: Dictionary = fm.call("hud_rects")
		for k in hr:
			if (hr[k] as Rect2).has_area() and crect.intersects(hr[k]):
				overlap = k
		_check(overlap == "", "Cartão não cobre a HUD (%s)" % overlap)
		var texts := PackedStringArray()
		for l in card.find_children("*", "Label", true, false):
			texts.append((l as Label).text)
		var joined := "\n".join(texts)
		_check(joined.contains(String((poi_item["poi"] as Dictionary)["name"]))
				and joined.contains("min a pé") and joined.contains("CLIQUE PARA MARCAR O DESTINO"),
			"Cartão mostra nome, distância/tempo e a chamada para marcar")
		# Esc fecha o cartão primeiro.
		_check(bool(fm.call("handle_cancel")) and not card.visible and fm.call("is_open"),
			"Esc fecha só o cartão")
		_check(not bool(fm.call("handle_cancel")), "Segundo Esc não encontra cartão (o HUD fecha o mapa)")
		# Clicar no vazio fecha o cartão sem marcar destino.
		_click_at(fm, ipos)
		var empty_pos := ipos + Vector2(220.0, 160.0)
		if not map_rect.grow(-20.0).has_point(empty_pos):
			empty_pos = ipos - Vector2(220.0, 160.0)
		_click_at(fm, empty_pos)
		_check(not card.visible and not gps.is_active(), "Clique no vazio fecha o cartão sem marcar destino")
		# Clicar no cartão (ou no ícone de novo) confirma o destino.
		fm.call("select_poi", poi_item["poi"])
		fm.call("_on_card_input", _mouse_button(Vector2(10, 10), MOUSE_BUTTON_LEFT, true))
		await process_frame
		_check(gps.is_active() and not card.visible, "Clicar no cartão marca o destino e fecha o cartão")
		var rev: int = gps.revision
		var pv: Dictionary = gps.preview(_player.global_position, _poi("Praça Norte"))
		_check(gps.revision == rev and bool(pv["found"]) and float(pv["walk_seconds"]) > 0.0,
			"preview() não altera a rota ativa")
		gps.clear()
		_click_at(fm, ipos)
		_click_at(fm, ipos)
		_check(gps.is_active(), "Clicar no ícone selecionado de novo marca o destino")

	# --- Destino livre -------------------------------------------------------
	gps.clear()
	fm.call("handle_key", KEY_HOME)
	var free_screen: Vector2 = fm.call("_world_to_screen", Vector2(-30.0, -30.0))
	var near_icon := false
	for r in fm.call("poi_screen_rects"):
		if (r as Rect2).grow(10.0).has_point(free_screen):
			near_icon = true
	if near_icon:
		free_screen = fm.call("_world_to_screen", Vector2(30.0, 30.0))
	var is_land: bool = _world.data.is_land(fm.call("_screen_to_world", free_screen))
	_click_at(fm, free_screen)
	for i in 3:
		await process_frame
	_check(is_land and gps.is_active() and String(gps.route["target_name"]) == "Destino marcado",
		"Clicar em terra livre marca um destino livre")
	_check(String(gps.route.get("target_subtitle", "")).begins_with("perto da "),
		"Destino livre é nomeado pela rua próxima (%s)" % String(gps.route.get("target_subtitle", "")))
	var chip: Control = fm.find_child("DestinationChip", true, false)
	_check(chip.visible, "Com destino, o chip aparece")
	var chip_texts := PackedStringArray()
	for l in chip.find_children("*", "Label", true, false):
		chip_texts.append((l as Label).text)
	_check(" ".join(chip_texts).contains("min a pé") and " ".join(chip_texts).contains("m"),
		"Chip mostra distância e tempo a pé (%s)" % " | ".join(chip_texts))
	_check(String(gps.route["target_name"]) != "" and bool(gps.route["active"]),
		"Rota até a via mais próxima traçada")
	var tpos: Vector3 = gps.route["target_pos"]
	var rpts: PackedVector2Array = gps.route["points"]
	var road_end := rpts[rpts.size() - 1]
	_check(road_end.distance_to(Vector2(tpos.x, tpos.z)) <= 60.0
			and _world.road_graph.road_name(_world.road_graph.nearest_road(road_end)) != "",
		"A rota termina numa via")
	# O pino acompanha o fim da rota na pista e o último trecho não é diagonal.
	var dpath: PackedVector2Array = gps.display_path(_player.global_position)
	var dpin: Vector2 = gps.destination_point(_player.global_position)
	var last_seg := dpath[dpath.size() - 1] - dpath[dpath.size() - 2]
	_check(dpin.is_equal_approx(dpath[dpath.size() - 1]),
		"Pino do destino livre fica no fim da rota")
	_check(absf(last_seg.x) < 0.05 or absf(last_seg.y) < 0.05,
		"Último trecho até o destino livre segue a pista (sem diagonal: %s)" % str(last_seg))
	var overlap_hud := _hud_overlap(fm.call("hud_rects"))
	_check(overlap_hud == "", "Elementos da HUD não se sobrepõem (%s)" % overlap_hud)
	# Novo clique substitui o destino.
	var second_screen: Vector2 = fm.call("_world_to_screen", Vector2(30.0, -34.0))
	_click_at(fm, second_screen)
	var tpos2: Vector3 = gps.route["target_pos"]
	_check(not Vector2(tpos2.x, tpos2.z).is_equal_approx(Vector2(tpos.x, tpos.z)),
		"Novo clique substitui o destino anterior")
	# Água: não cria nem muda destino.
	var before_target: Vector3 = gps.route["target_pos"]
	var marked: bool = fm.call("mark_free_destination", Vector2(5000.0, 5000.0))
	_check(not marked and (gps.route["target_pos"] as Vector3) == before_target,
		"Clicar na água não cria destino")
	# Botão direito limpa.
	_click_at(fm, free_screen, MOUSE_BUTTON_RIGHT)
	await process_frame
	_check(not gps.is_active() and not chip.visible, "Botão direito limpa destino, rota e chip")
	var clears := [0]
	fm.connect("route_cleared", func() -> void: clears[0] += 1)
	_click_at(fm, free_screen, MOUSE_BUTTON_RIGHT)
	_check(clears[0] == 0, "Botão direito sem destino não faz nada")

	# --- Filtros ---------------------------------------------------------------
	var chips := fm.find_child("Filters", true, false).find_children("Chip_*", "Button", true, false)
	_check(chips.size() >= 1, "Há um chip de filtro por categoria (%d)" % chips.size())
	if chips.size() >= 1:
		var first := chips[0] as Button
		var cat := String(first.name).trim_prefix("Chip_")
		first.emit_signal("pressed")
		var hid := true
		for it in fm.get("_draw_items"):
			if not it.has("cluster") and String(it["cat"]) == cat:
				hid = false
		_check(hid and (fm.call("hidden_categories") as Array).has(cat) and first.modulate.a < 1.0,
			"Filtro esconde a categoria e escurece o chip")
		var other := false
		for it in fm.get("_draw_items"):
			if not it.has("cluster") and String(it["cat"]) != cat:
				other = true
		_check(other or chips.size() == 1, "Outras categorias continuam visíveis")
		first.emit_signal("pressed")
		_check(not (fm.call("hidden_categories") as Array).has(cat), "Segundo clique mostra a categoria de novo")
		first.emit_signal("pressed")
		fm.call("close")
		fm.call("open")
		for i in 3:
			await process_frame
		_check((fm.call("hidden_categories") as Array).is_empty(), "Abrir o mapa restaura os filtros")

	# --- Posicionamento do cartão perto das bordas ---------------------------
	var area := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var csize := Vector2(260, 110)
	var edge_ok := true
	for ip in [Vector2(20, 20), Vector2(1260, 20), Vector2(20, 700), Vector2(1260, 700),
			Vector2(640, 360), Vector2(1260, 360)]:
		var r: Rect2 = FullMap.card_rect(ip, csize, area, [])
		if not area.encloses(r) or r.has_point(ip):
			edge_ok = false
	_check(edge_ok, "card_rect mantém o cartão dentro da área e fora do ícone nas bordas")
	_check(MapStyle.format_walk_time(310.0 / GpsRouter.WALK_SPEED) == "4 min a pé",
		"310 m ≈ 4 min a pé")

	# --- Resolução menor -------------------------------------------------------
	fm.call("close")
	await process_frame
	fm.call("open")
	for i in 4:
		await process_frame
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	await _settle(6)
	var o2 := _hud_overlap(fm.call("hud_rects"))
	_check(o2 == "", "HUD sem sobreposição com rota ativa (%s)" % o2)
	# Janela pequena (960×540): a HUD continua sem sobreposição.
	fm.size = Vector2(960.0, 540.0)
	fm.call("_recompute_layout")
	await _settle(6)
	var small_map: Rect2 = fm.get("_map_rect")
	var o3 := _hud_overlap(fm.call("hud_rects"))
	_check(small_map.size == Vector2(960.0, 540.0) and o3 == "",
		"A 960×540 o mapa ocupa a janela e a HUD não se sobrepõe (%s)" % o3)
	fm.set("_selected", {})
	fm.call("select_poi", _poi("Praça Norte"))
	await _settle(3)
	var crect2: Rect2 = fm.call("card_screen_rect")
	_check(small_map.encloses(crect2) or not crect2.has_area(),
		"A 960×540 o cartão fica dentro do mapa")
	fm.call("handle_cancel")
	fm.size = Vector2(1280.0, 720.0)
	fm.call("_recompute_layout")
	gps.clear()
	fm.call("close")
	for i in 3:
		await process_frame


# ------------------------------------------ Ajustes após o teste em jogo ----

func _check_detail_tweaks() -> void:
	# 8.1 Canteiro central: duas faixas, uma de cada lado do cruzamento.
	var segs := MinimapProxyBuilder.median_segments(_world.data)
	var street_half := ScenarioPlan.STREET_ASPHALT_W * 0.5
	var west := false
	var east := false
	var across := false
	for sg in segs:
		var xa := minf((sg["a"] as Vector2).x, (sg["b"] as Vector2).x)
		var xb := maxf((sg["a"] as Vector2).x, (sg["b"] as Vector2).x)
		if xb <= -street_half + 0.01 and xb >= -street_half - 0.5:
			west = true
		if xa >= street_half - 0.01 and xa <= street_half + 0.5:
			east = true
		if xa < street_half - 0.1 and xb > -street_half + 0.1:
			across = true
	_check(segs.size() == 2 and west and east and not across,
		"Canteiro da avenida em duas faixas, aberto no cruzamento (%d faixas)" % segs.size())
	var vp := _minimap.get_node("MinimapViewport")
	_check(vp.get_node_or_null("MinimapWorld/MedianFill") != null,
		"Minimapa desenha o canteiro central")

	# 8.2 Aviãozinho do jogador.
	var plane := MapStyle.plane_polygon(Vector2.ZERO, Vector2.RIGHT, Minimap.PLAYER_ICON_LENGTH)
	var lo := plane[0]
	var hi := plane[0]
	for pt in plane:
		lo = lo.min(pt)
		hi = hi.max(pt)
	var tpl := MapStyle.plane_template()
	var mirrored := true
	for pt in tpl:
		var found := false
		for other in tpl:
			if (other as Vector2).is_equal_approx(Vector2(-(pt as Vector2).x, (pt as Vector2).y)):
				found = true
		mirrored = mirrored and found
	_check(hi.x - lo.x >= 20.0 and is_equal_approx(plane[0].x, hi.x),
		"Aviãozinho com %.0f px e nariz na frente" % (hi.x - lo.x))
	_check(mirrored and is_zero_approx(tpl[0].x),
		"Aviãozinho simétrico (asas espelhadas, nariz no eixo)")
	# Deitado no chão: olhando para a frente, achata na vertical (perspectiva).
	await _pose(Vector3(-25.0, 0.1, -6.0), 0.0, 0.0)
	await _settle()
	var gp: PackedVector2Array = _minimap.call("player_ground_polygon")
	var glo := gp[0] if gp.size() > 0 else Vector2.ZERO
	var ghi := glo
	for pt in gp:
		glo = glo.min(pt)
		ghi = ghi.max(pt)
	var gsize := ghi - glo
	_check(gp.size() == 4 and gsize.x >= 18.0 and gsize.y < gsize.x * 0.95
			and is_equal_approx(gp[0].y, glo.y),
		"Aviãozinho deitado no chão, em perspectiva (%.0f × %.0f px)" % [gsize.x, gsize.y])
	# Olhando para a frente, as asas (atrás do nariz) ficam mais perto da câmera.
	var near_wing := absf(gp[1].x - gp[3].x) if gp.size() == 4 else 0.0
	await _pose(Vector3(-25.0, 0.1, -6.0), 0.0, PI)
	await _settle()
	var gb: PackedVector2Array = _minimap.call("player_ground_polygon")
	var far_wing := absf(gb[1].x - gb[3].x) if gb.size() == 4 else 0.0
	_check(near_wing > far_wing, "Asas mais perto da câmera ficam maiores (%.1f > %.1f px)" % [near_wing, far_wing])
	await _pose(Vector3(-25.0, 0.1, -6.0), 0.0, -PI * 0.5)
	await _settle()
	var pdir: Vector2 = _minimap.call("player_screen_dir")
	_check(pdir.x > 0.95, "Corpo para leste com câmera ao norte: aviãozinho aponta para a direita")

	# 8.3 Caminho desenhado a partir do jogador.
	var gps: GpsRouter = _hud.get("_gps")
	gps.clear()
	await _pose(Vector3(-16.0, 0.1, 6.0), -PI * 0.5)
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	await _pose(Vector3(-12.0, 0.1, 6.0), -PI * 0.5)
	var path := gps.display_path(_player.global_position)
	print("         caminho desenhado: ", path)
	var p0 := Vector2(_player.global_position.x, _player.global_position.z)
	_check(path.size() >= 3 and path[0].distance_to(p0) < 0.01, "Rota desenhada começa no jogador")
	_check(path.size() >= 2 and absf(path[1].y - path[0].y) < 0.5,
		"Primeiro trecho segue paralelo à avenida (sem diagonal)")
	var no_back := true
	for i in range(1, path.size() - 1):
		var u := (path[i] - path[i - 1]).normalized()
		var v := (path[i + 1] - path[i]).normalized()
		if u.dot(v) < -0.3:
			no_back = false
	_check(no_back, "Rota desenhada não volta para trás")
	var rev := gps.revision
	await _pose(Vector3(-35.0, 0.1, -25.0), -PI * 0.5)
	var guard := 0
	while guard < 240 and gps.revision == rev:
		await process_frame
		guard += 1
	_check(gps.revision > rev and gps.is_active(), "Afastar-se > 20 m recalcula a rota")
	gps.clear()

	# 8.4 Pino maior.
	var ph := MapStyle.pin_height(Minimap.PIN_RADIUS)
	var pin := MapStyle.pin_polygon(Vector2.ZERO, Minimap.PIN_RADIUS)
	var top := 0.0
	for pt in pin:
		top = minf(top, pt.y)
	_check(ph >= 24.0 and absf(-top - ph) < 0.5, "Pino de destino com %.0f px de altura" % ph)

	# 8.5 Opacidade da imagem do mapa.
	var surface := _minimap.get_node("Surface") as CanvasItem
	var overlay := _minimap.get_node("Overlay") as CanvasItem
	var frame := _minimap.get_node("Frame") as CanvasItem
	_check(is_equal_approx(surface.self_modulate.a * surface.modulate.a, 0.85)
			and is_equal_approx(overlay.modulate.a * overlay.self_modulate.a, 1.0)
			and is_equal_approx(frame.modulate.a * frame.self_modulate.a, 1.0)
			and is_equal_approx(_minimap.modulate.a, 1.0),
		"Imagem do mapa a 85%, marcadores e moldura opacos")


# ------------------------------------------- Segunda rodada de ajustes ----

func _check_round_two() -> void:
	# 9.2 Vias terminam onde terminam: só estendem a ponta num cruzamento.
	var q := MinimapProxyBuilder.road_quads(_world.data)
	var fills: Array = q["fill"]
	var ave_max := -INF
	var street_max := -INF
	for i in _world.data.roads.size():
		var road: Dictionary = _world.data.roads[i]
		for pt in fills[i]:
			if String(road["name"]) == "Avenida Principal":
				ave_max = maxf(ave_max, absf((pt as Vector2).x))
			elif String(road["name"]) == "Rua Residencial":
				street_max = maxf(street_max, absf((pt as Vector2).y))
	_check(ave_max <= ScenarioPlan.HALF + 0.01,
		"Avenida termina na borda do cenário (|x| máx %.1f m)" % ave_max)
	_check(street_max <= ScenarioPlan.STREET_ASPHALT_END + 0.01,
		"Rua termina onde o asfalto termina (|z| máx %.1f m)" % street_max)
	var center_filled := 0
	for poly in fills:
		if Geometry2D.is_point_in_polygon(Vector2(1.0, 1.0), poly):
			center_filled += 1
	_check(center_filled >= 1, "Cruzamento continua preenchido")

	# 9.3 GPS nas pistas, nunca no canteiro nem voltando.
	var gps: GpsRouter = _hud.get("_gps")
	var half_med := ScenarioPlan.AVE_MEDIAN_W * 0.5
	gps.clear()
	await _pose(Vector3(37.0, 0.1, -6.0), -PI * 0.5)
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	var path := gps.display_path(_player.global_position)
	print("         rota perto do fim da avenida: ", path)
	var max_x := -INF
	for pt in path:
		max_x = maxf(max_x, pt.x)
	_check(max_x <= 38.0, "Perto do fim da avenida, a rota não vai até a ponta (x máx %.1f)" % max_x)
	_check(not _route_on_median(path, half_med), "Rota não corre sobre o canteiro central")

	gps.clear()
	await _pose(Vector3(2.0, 0.1, 30.0), PI)
	gps.set_destination(_player.global_position, {"name": "Teste", "pos": Vector3(-44.0, 0.2, -12.0)})
	path = gps.display_path(_player.global_position)
	print("         rota virando na avenida: ", path)
	var along_z := _path_z_at(path, -20.0)
	_check(not is_nan(along_z) and along_z <= -half_med,
		"Depois da curva para oeste, a rota segue na pista da direita (z = %.1f em x = -20)" % along_z)
	_check(not _route_on_median(path, half_med), "Rota após a curva não corre sobre o canteiro")
	gps.clear()


## z do caminho onde ele cruza x (NAN se não cruzar).
func _path_z_at(path: PackedVector2Array, x: float) -> float:
	for i in range(path.size() - 1):
		var a := path[i]
		var b := path[i + 1]
		if (a.x - x) * (b.x - x) <= 0.0 and absf(b.x - a.x) > 0.01:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return NAN


## Algum trecho corre ao longo da avenida (eixo x) dentro do canteiro central?
func _route_on_median(path: PackedVector2Array, half_med: float) -> bool:
	for i in range(path.size() - 1):
		var a := path[i]
		var b := path[i + 1]
		if absf(b.y - a.y) < 0.5 and absf(b.x - a.x) > 2.0 and absf(a.y) < half_med:
			return true
	return false


# ------------------------------------------------------------ Utilidades ----

func _finish() -> void:
	print("")
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)
