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
		await _check_balloons_and_readout()
	await _check_full_map()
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


# ------------------------------------------- Mundo simplificado (proxy) ----

const PROXY_ALLOWED := ["Sea", "Beach", "River", "IslandLand", "Blocks", "Parks",
	"SeaWall", "Railways", "RoadOutline", "RoadFill"]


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
	_check(pitch >= 45.0 and pitch <= 65.0, "Inclinação entre 45° e 65° (%.1f°)" % pitch)
	var ps: Vector2 = _minimap.call("player_screen")
	_check(ps.y > sz.y * 2.0 / 3.0 and absf(ps.x - sz.x * 0.5) <= 4.0,
		"Jogador no terço inferior e centralizado (%.1f, %.1f)" % [ps.x, ps.y])
	# Ruas convergem: largura projetada da avenida perto × longe.
	var hw := MapStyle.road_width(CityTypes.RoadClass.AVENUE) * 0.5
	var near_w := _screen_width(Vector3(-25.0, 0.0, -hw), Vector3(-25.0, 0.0, hw))
	var far_w := _screen_width(Vector3(5.0, 0.0, -hw), Vector3(5.0, 0.0, hw))
	_check(far_w > 0.0 and far_w < near_w * 0.85,
		"Avenida converge à frente (%.1f px longe < %.1f px perto)" % [far_w, near_w])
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


func _check_balloons_and_readout() -> void:
	var gps: GpsRouter = _hud.get("_gps")
	gps.clear()
	await _pose(Vector3(-16.0, 0.1, 6.0), -PI * 0.5)
	await _settle()
	var b0: Array = _minimap.get("balloons")
	_check(b0.is_empty() and String(_minimap.call("distance_text")) == "",
		"Sem rota: nenhum balão e nenhuma distância")
	gps.set_destination(_player.global_position, _poi("Praça Norte"))
	await _settle()
	var balloons: Array = _minimap.get("balloons")
	var texts: Array[String] = []
	for b in balloons:
		texts.append(String(b["text"]))
	_check(texts.has("Avenida Principal") and texts.has("Rua Residencial"),
		"Balões da rua atual e da próxima: %s" % ", ".join(texts))
	var inner: Rect2 = _minimap.call("inner_rect")
	var ps: Vector2 = _minimap.call("player_screen")
	var player_r := Rect2(ps - Vector2(9, 9), Vector2(18, 18))
	var ok_inside := true
	var ok_overlap := true
	for i in balloons.size():
		var r: Rect2 = balloons[i]["rect"]
		if not inner.encloses(r) or r.intersects(player_r):
			ok_inside = false
		for j in range(i + 1, balloons.size()):
			if r.intersects(balloons[j]["rect"]):
				ok_overlap = false
	_check(ok_inside, "Balões dentro do quadro e fora do marcador do jogador")
	_check(ok_overlap, "Balões não se sobrepõem")
	var txt := String(_minimap.call("distance_text"))
	var box: Rect2 = _minimap.call("readout_rect")
	var expected := MapStyle.format_distance(gps.remaining_distance(_player.global_position))
	_check(txt == expected and box.size != Vector2.ZERO and inner.encloses(box)
			and box.position.x < inner.position.x + 8.0 and box.position.y < inner.position.y + 8.0,
		"Distância no canto superior esquerdo (%s)" % txt)
	# Girando a câmera, os balões continuam dentro e sem sobreposição.
	var all_ok := true
	for k in 8:
		await _pose(Vector3(-16.0, 0.1, 6.0), TAU * float(k) / 8.0)
		await _settle(1)
		var bs: Array = _minimap.get("balloons")
		for i in bs.size():
			var r: Rect2 = bs[i]["rect"]
			if not inner.encloses(r):
				all_ok = false
			for j in range(i + 1, bs.size()):
				if r.intersects(bs[j]["rect"]):
					all_ok = false
	_check(all_ok, "Girando o mapa, balões seguem legíveis (dentro e sem sobreposição)")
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
		_check(texts.has("Avenida Principal") and texts.has("Rua Residencial"),
			"Nomes das ruas escritos ao longo das vias: %s" % ", ".join(texts))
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
	fm.call("_on_dest_pressed")
	await process_frame
	_check(gps.is_active(), "Selecionar lugar + definir destino traça a rota")
	if has_labels:
		fm.call("_rebuild_draw_items")
		var lr: Array = fm.call("street_labels")
		var lt: Array[String] = []
		for l in lr:
			lt.append(String(l["text"]))
		_check(lt.has("Avenida Principal") and lt.has("Rua Residencial"),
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
		_check(t2.has("Avenida Longa") and not t2.has("Travessa Muito Curta"),
			"Via curta demais fica sem nome (%s)" % ", ".join(t2))
		fm2.call("close")
		fm2.queue_free()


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
