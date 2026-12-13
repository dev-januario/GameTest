extends Node3D
## Vitrine dos SEMÁFOROS (changes `add-traffic-signal-models` e
## `add-traffic-signal-placement`).
##
## Cena isolada do cenário, para aprovar modelos, poste e funcionamento:
##
##   Modelos       cabeça de avenida (grupo A) e de rua (grupo B) lado a lado,
##                 no poste com braço real, base a 5,50 m do piso.
##   Cruzamento    réplica do cruzamento avenida × rua do cenário (layout D1 de
##                 `ScenarioPlan.signal_specs()`), mesclado num
##                 `TrafficSignalJunction`: A = avenida, B = rua norte,
##                 C = rua sul. Mesmo controlador de três estágios.
##
## Teclas: 1/2/3 velocidade 1×/5×/20× · Espaço pausa · Tab câmera ·
##         N dia/noite · R reinicia o ciclo · Esc sai.
##
## A HUD acusa CONFLITO se algum dia dois grupos estiverem fora do vermelho ao
## mesmo tempo (não deve acontecer).

const Aspect := TrafficSignalPlan.Aspect
const Variant := TrafficSignalHead.Variant
const Geo := preload("res://scripts/traffic/traffic_signal_geometry.gd")

## Topo do "asfalto" da vitrine (mesma cota do cenário).
const ROAD_Y := 0.02
## Distância cabeça–poste dos modelos.
const MODEL_POLE_OFFSET := 4.0
const JUNCTION_CENTER := Vector3(0.0, 0.0, -45.0)
const ROAD_LENGTH := 80.0
const SPEEDS := [1.0, 5.0, 20.0]
const GROUP_GREENS := [30.0, 20.0, 20.0]
const GROUP_LABELS := ["Grupo A (avenida):  ", "Grupo B (rua norte):", "Grupo C (rua sul):  "]

var controller: TrafficSignalController
var junction: TrafficSignalJunction
## Cabeças avulsas (modelos), por grupo.
var heads_a: Array[TrafficSignalHead] = []
var heads_b: Array[TrafficSignalHead] = []
var model_avenue: TrafficSignalHead
var model_street: TrafficSignalHead
## Instantes amostrados com dois grupos fora do vermelho juntos.
var conflicts: int = 0

var _built := false
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _cameras: Array[Camera3D] = []
var _camera_names: Array[String] = []
var _camera_index := 0
var _night := false
var _hud: Label


func _ready() -> void:
	build()


func _process(_delta: float) -> void:
	sample()


func build() -> void:
	if _built:
		return
	_built = true
	_build_environment()
	controller = TrafficSignalController.new()
	controller.name = "Controller"
	controller.group_greens = PackedFloat64Array(GROUP_GREENS)
	add_child(controller)
	_build_ground()
	_build_models_area()
	_build_junction()
	_build_cameras()
	_build_hud()
	sample()


## Aspecto MOSTRADO por cada grupo: modelos avulsos + proxy do cruzamento.
## Se as cabeças de um grupo discordarem, conta como aberto (pior caso).
func shown_aspects() -> Array[int]:
	var out: Array[int] = []
	for g in GROUP_GREENS.size():
		var shown := Aspect.RED
		var sources: Array = []
		if g == 0:
			sources.append_array(heads_a)
		elif g == 1:
			sources.append_array(heads_b)
		if junction != null:
			sources.append(junction.group_proxy(g))
		for h in sources:
			if h.aspect != Aspect.RED:
				shown = h.aspect
		out.append(shown)
	return out


## Confere conflito entre os grupos (pelo que as cabeças MOSTRAM) e atualiza a
## HUD. Chamado a cada frame; os testes chamam direto.
func sample() -> void:
	var open := 0
	for a in shown_aspects():
		if a != Aspect.RED:
			open += 1
	if open > 1:
		conflicts += 1
	if _hud != null:
		_hud.text = hud_text()
		_hud.modulate = Color(1.0, 0.35, 0.3) if conflicts > 0 else Color.WHITE


func hud_text() -> String:
	var lines: Array[String] = []
	lines.append("SEMÁFOROS — vitrine   (câmera: %s)" % _camera_names[_camera_index]
			if not _camera_names.is_empty() else "SEMÁFOROS — vitrine")
	for g in GROUP_GREENS.size():
		lines.append("%s %s  %02d s" % [GROUP_LABELS[g],
				TrafficSignalPlan.aspect_name(controller.aspect(g)), controller.display_value(g)])
	var plan := controller.get_plan()
	lines.append("Ciclo: %4.1f / %.0f s  ·  verdes %.0f/%.0f/%.0f · amarelo %.0f · vermelho geral %.0f s" % [
			controller.cycle_time(), plan.cycle_length(), plan.greens[0], plan.greens[1],
			plan.greens[2], plan.amber, plan.all_red])
	lines.append("Velocidade: %d×%s%s" % [int(controller.speed),
			"   [PAUSADO]" if controller.paused else "", "   [NOITE]" if _night else ""])
	if conflicts > 0:
		lines.append("!!! CONFLITO: dois grupos abertos juntos (%d amostras) !!!" % conflicts)
	else:
		lines.append("Conflitos detectados: 0")
	lines.append("[1/2/3] velocidade  [Espaço] pausa  [Tab] câmera  [N] dia/noite  [R] reinicia  [Esc] sai")
	return "\n".join(lines)


func set_camera(index: int) -> void:
	_camera_index = posmod(index, _cameras.size())
	_cameras[_camera_index].current = true


func camera_names() -> Array[String]:
	return _camera_names


func set_night(night: bool) -> void:
	_night = night
	_sun.visible = not night
	if night:
		_sky_mat.sky_top_color = Color(0.010, 0.014, 0.030)
		_sky_mat.sky_horizon_color = Color(0.030, 0.035, 0.055)
		_sky_mat.ground_horizon_color = Color(0.020, 0.022, 0.030)
		_sky_mat.ground_bottom_color = Color(0.005, 0.005, 0.008)
		_env.ambient_light_energy = 0.12
	else:
		_sky_mat.sky_top_color = Color(0.20, 0.36, 0.62)
		_sky_mat.sky_horizon_color = Color(0.62, 0.70, 0.78)
		_sky_mat.ground_horizon_color = Color(0.35, 0.36, 0.38)
		_sky_mat.ground_bottom_color = Color(0.10, 0.10, 0.11)
		_env.ambient_light_energy = 0.7


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3:
			controller.speed = SPEEDS[key.keycode - KEY_1]
		KEY_SPACE:
			controller.paused = not controller.paused
		KEY_TAB:
			set_camera(_camera_index + 1)
		KEY_N:
			set_night(not _night)
		KEY_R:
			controller.set_time(0.0)
			conflicts = 0
		KEY_ESCAPE:
			get_tree().quit()


# ------------------------------------------------------------ Construção --

func _build_environment() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.65, 0.72, 0.82)
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Glow: deixa as lentes acesas "estourarem" como LED real.
	_env.glow_enabled = true
	_env.glow_intensity = 0.8
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	# Sol alto, vindo da frente-esquerda dos modelos (ilumina as faces +Z).
	_sun.transform = Transform3D.IDENTITY.looking_at(Vector3(0.45, -0.75, -0.5), Vector3.UP)
	_sun.light_energy = 1.2
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 80.0
	add_child(_sun)
	set_night(false)


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	ground.mesh = plane
	ground.position = Vector3(0.0, 0.0, -30.0)
	ground.material_override = _flat(Color(0.42, 0.44, 0.40), 0.95)
	add_child(ground)


func _build_models_area() -> void:
	var pad := MeshInstance3D.new()
	pad.name = "ModelsPad"
	var pm := BoxMesh.new()
	pm.size = Vector3(16.0, ROAD_Y, 4.0)
	pad.mesh = pm
	pad.position = Vector3(0.75, ROAD_Y * 0.5, -0.5)
	pad.material_override = _flat(Color(0.20, 0.205, 0.215), 0.95)
	add_child(pad)
	model_avenue = _mount(Variant.AVENUE, 0, Vector2(-4.5, 0.0), 0.0, "ModelAvenue")
	model_street = _mount(Variant.STREET, 1, Vector2(2.5, 0.0), 0.0, "ModelStreet")
	heads_a.append(model_avenue)
	heads_b.append(model_street)
	_label("Avenida — grupo A", Vector3(-4.5, 7.8, 0.5))
	_label("Rua — grupo B", Vector3(2.5, 7.8, 0.5))


## Réplica do cruzamento do cenário (medidas de `ScenarioPlan`), com as 4
## cabeças de D1 mescladas num `TrafficSignalJunction`.
func _build_junction() -> void:
	var c := JUNCTION_CENTER
	var asphalt := _flat(Color(0.20, 0.205, 0.215), 0.95)
	var concrete := _flat(Color(0.62, 0.61, 0.58), 0.9)
	var curb_h := ScenarioPlan.CURB_H
	var ave_out := ScenarioPlan.AVE_CARRIAGE_OUTER
	var street_half := ScenarioPlan.STREET_ASPHALT_HALF
	_box("JunctionAvenue", c + Vector3(0.0, ROAD_Y * 0.5, 0.0),
			Vector3(ROAD_LENGTH, ROAD_Y, ave_out * 2.0), asphalt)
	_box("JunctionStreet", c + Vector3(0.0, ROAD_Y * 0.5, 0.0),
			Vector3(street_half * 2.0, ROAD_Y + 0.001, ROAD_LENGTH), asphalt)
	var side_len := ROAD_LENGTH * 0.5 - street_half
	for sx in [-1.0, 1.0]:
		var cx: float = sx * (street_half + side_len * 0.5)
		# Canteiro central (com a ciclovia, simplificado) e calçadas da avenida.
		_box("Median", c + Vector3(cx, curb_h * 0.5, 0.0),
				Vector3(side_len, curb_h, ScenarioPlan.AVE_MEDIAN_W), concrete)
		for sz in [-1.0, 1.0]:
			var w := ScenarioPlan.AVE_SIDEWALK_W
			_box("Sidewalk", c + Vector3(cx, curb_h * 0.5, sz * (ave_out + w * 0.5)),
					Vector3(side_len, curb_h, w), concrete)

	junction = TrafficSignalJunction.new()
	junction.name = "Junction"
	add_child(junction)
	var placements: Array = []
	for spec in ScenarioPlan.signal_specs():
		var p: Dictionary = spec.duplicate()
		p["head"] = (spec["head"] as Vector2) + Vector2(c.x, c.z)
		p["pole"] = (spec["pole"] as Vector2) + Vector2(c.x, c.z)
		placements.append(p)
	junction.build(placements, controller, ROAD_Y)


func _build_cameras() -> void:
	var c := JUNCTION_CENTER
	_add_camera("modelos", Vector3(1.0, 1.7, 16.0), Vector3(1.0, 5.6, 0.0), 45.0)
	_add_camera("cruzamento de cima", c + Vector3(24.0, 26.0, 24.0), c + Vector3(0.0, 2.0, 0.0), 55.0)
	# Motoristas a 1,2 m de altura, antes da linha de retenção, olhando o
	# semáforo do outro lado do cruzamento.
	_add_camera("motorista na avenida (oeste)", c + Vector3(30.0, 1.2, -9.1), c + Vector3(-12.0, 5.0, -9.1), 50.0)
	_add_camera("motorista na rua norte", c + Vector3(-1.5, 1.2, -30.0), c + Vector3(-1.5, 5.0, 0.0), 50.0)
	_add_camera("motorista na rua sul", c + Vector3(1.5, 1.2, 30.0), c + Vector3(1.5, 5.0, 0.0), 50.0)
	set_camera(0)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12.0, 12.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	_hud = Label.new()
	_hud.name = "Readout"
	_hud.add_theme_font_size_override("font_size", 15)
	panel.add_child(_hud)


## Cabeça avulsa no poste com braço real (`TrafficSignalGeometry.emit_mount`),
## base a 5,50 m do piso. `at` = (x, z) do centro da cabeça, `yaw` = rotação em
## Y (0 = olhando para +Z); o poste fica `MODEL_POLE_OFFSET` à direita.
func _mount(variant: int, group: int, at: Vector2, yaw: float, node_name: String) -> TrafficSignalHead:
	var head := TrafficSignalHead.new()
	head.name = node_name
	head.variant = variant
	head.group = group
	head.position = Vector3(at.x, Geo.head_center_y(variant, ROAD_Y), at.y)
	head.rotation.y = yaw
	add_child(head)
	head.build()
	controller.register_head(head, group)

	var metal := ScenarioMesh.new()
	Geo.emit_mount(variant, head.transform, MODEL_POLE_OFFSET, ROAD_Y, {"metal": metal})
	var pole := MeshInstance3D.new()
	pole.name = node_name + "_Pole"
	pole.mesh = metal.commit()
	pole.material_override = TrafficSignalKit.metal_material()
	add_child(pole)
	return head


func _box(node_name: String, center: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = center
	mi.material_override = mat
	add_child(mi)


func _add_camera(cam_name: String, pos: Vector3, look: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.name = "Camera_" + cam_name.replace(" ", "_")
	cam.fov = fov
	add_child(cam)
	cam.look_at_from_position(pos, look, Vector3.UP)
	_cameras.append(cam)
	_camera_names.append(cam_name)


func _label(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.004
	l.position = pos
	l.modulate = Color(0.12, 0.12, 0.14)
	l.outline_size = 0
	add_child(l)


func _flat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
