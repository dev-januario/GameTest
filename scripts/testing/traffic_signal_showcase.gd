extends Node3D
## Vitrine dos SEMÁFOROS (change `add-traffic-signal-models`).
##
## Cena isolada do cenário, para aprovar os modelos e o funcionamento antes de
## posicioná-los na cidade:
##
##   Modelos       cabeça de avenida (grupo A) e de rua (grupo B) lado a lado,
##                 em postes PROVISÓRIOS, alternando pelo mesmo controlador.
##   Cruzamento    duas vias em cruz: grupo A = 2 cabeças de avenida (as duas
##                 aproximações da avenida), grupo B = 2 cabeças de rua (as
##                 aproximações transversais). Mesmo controlador.
##
## Teclas: 1/2/3 velocidade 1×/5×/20× · Espaço pausa · Tab câmera ·
##         N dia/noite · R reinicia o ciclo · Esc sai.
##
## A HUD acusa CONFLITO se algum dia uma cabeça do grupo A e uma do grupo B
## estiverem fora do vermelho ao mesmo tempo (não deve acontecer).

const Aspect := TrafficSignalPlan.Aspect
const Variant := TrafficSignalHead.Variant

## Altura do centro da cabeça — PROVISÓRIA (a altura real é da próxima change).
const HEAD_HEIGHT := 2.6
const POST_RADIUS := 0.06
const JUNCTION_CENTER := Vector3(0.0, 0.0, -30.0)
const AVENUE_HALF_WIDTH := 4.0
const STREET_HALF_WIDTH := 3.0
const ROAD_LENGTH := 44.0
const SPEEDS := [1.0, 5.0, 20.0]

var controller: TrafficSignalController
var heads_a: Array[TrafficSignalHead] = []
var heads_b: Array[TrafficSignalHead] = []
var model_avenue: TrafficSignalHead
var model_street: TrafficSignalHead
## Instantes amostrados com A e B fora do vermelho juntos.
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
	add_child(controller)
	_build_ground()
	_build_models_area()
	_build_junction()
	_build_cameras()
	_build_hud()
	sample()


## Confere conflito entre os grupos (pelo que as cabeças MOSTRAM) e atualiza a
## HUD. Chamado a cada frame; os testes chamam direto.
func sample() -> void:
	var a_open := false
	var b_open := false
	for h in heads_a:
		a_open = a_open or h.aspect != Aspect.RED
	for h in heads_b:
		b_open = b_open or h.aspect != Aspect.RED
	if a_open and b_open:
		conflicts += 1
	if _hud != null:
		_hud.text = hud_text()
		_hud.modulate = Color(1.0, 0.35, 0.3) if conflicts > 0 else Color.WHITE


func hud_text() -> String:
	var lines: Array[String] = []
	lines.append("SEMÁFOROS — vitrine de modelos   (câmera: %s)" % _camera_names[_camera_index]
			if not _camera_names.is_empty() else "SEMÁFOROS — vitrine de modelos")
	lines.append("Grupo A (avenida): %s  %02d s" % [
			TrafficSignalPlan.aspect_name(controller.aspect(0)), controller.display_value(0)])
	lines.append("Grupo B (rua):     %s  %02d s" % [
			TrafficSignalPlan.aspect_name(controller.aspect(1)), controller.display_value(1)])
	var plan := controller.get_plan()
	lines.append("Ciclo: %4.1f / %.0f s  ·  verde %.0f / amarelo %.0f / vermelho geral %.0f s" % [
			controller.cycle_time(), plan.cycle_length(), plan.greens[0], plan.amber, plan.all_red])
	lines.append("Velocidade: %d×%s%s" % [int(controller.speed),
			"   [PAUSADO]" if controller.paused else "", "   [NOITE]" if _night else ""])
	if conflicts > 0:
		lines.append("!!! CONFLITO: A e B abertos juntos (%d amostras) !!!" % conflicts)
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
	plane.size = Vector2(120.0, 120.0)
	ground.mesh = plane
	ground.position = Vector3(0.0, 0.0, -15.0)
	ground.material_override = _flat(Color(0.42, 0.44, 0.40), 0.95)
	add_child(ground)


func _build_models_area() -> void:
	var pad := MeshInstance3D.new()
	pad.name = "ModelsPad"
	var pm := BoxMesh.new()
	pm.size = Vector3(6.0, 0.05, 3.0)
	pad.mesh = pm
	pad.position = Vector3(0.5, 0.025, -0.4)
	pad.material_override = _flat(Color(0.62, 0.61, 0.58), 0.9)
	add_child(pad)
	model_avenue = _mount(Variant.AVENUE, 0, Vector3(-1.1, 0.0, 0.0), 0.0, "ModelAvenue")
	model_street = _mount(Variant.STREET, 1, Vector3(1.0, 0.0, 0.0), 0.0, "ModelStreet")
	heads_a.append(model_avenue)
	heads_b.append(model_street)
	_label("Avenida — grupo A", Vector3(-1.1, 1.85, 0.35))
	_label("Rua — grupo B", Vector3(1.0, 1.85, 0.35))


func _build_junction() -> void:
	var c := JUNCTION_CENTER
	var asphalt := _flat(Color(0.20, 0.205, 0.215), 0.95)
	var avenue := MeshInstance3D.new()
	avenue.name = "JunctionAvenue"
	var am := BoxMesh.new()
	am.size = Vector3(ROAD_LENGTH, 0.04, AVENUE_HALF_WIDTH * 2.0)
	avenue.mesh = am
	avenue.position = c + Vector3(0.0, 0.02, 0.0)
	avenue.material_override = asphalt
	add_child(avenue)
	var street := MeshInstance3D.new()
	street.name = "JunctionStreet"
	var sm := BoxMesh.new()
	sm.size = Vector3(STREET_HALF_WIDTH * 2.0, 0.041, ROAD_LENGTH)
	street.mesh = sm
	street.position = c + Vector3(0.0, 0.0205, 0.0)
	street.material_override = asphalt
	add_child(street)

	# Mão direita: cada cabeça fica antes do cruzamento, do lado direito de
	# quem chega, virada para esse motorista.
	var ax := STREET_HALF_WIDTH + 1.5
	var az := AVENUE_HALF_WIDTH + 1.0
	# Grupo A — avenida (eixo X).
	heads_a.append(_mount(Variant.AVENUE, 0, c + Vector3(-ax, 0.0, az), -PI * 0.5, "JunctionA_West"))
	heads_a.append(_mount(Variant.AVENUE, 0, c + Vector3(ax, 0.0, -az), PI * 0.5, "JunctionA_East"))
	# Grupo B — rua (eixo Z).
	var bx := STREET_HALF_WIDTH + 0.8
	var bz := AVENUE_HALF_WIDTH + 1.0
	heads_b.append(_mount(Variant.STREET, 1, c + Vector3(-bx, 0.0, -bz), PI, "JunctionB_North"))
	heads_b.append(_mount(Variant.STREET, 1, c + Vector3(bx, 0.0, bz), 0.0, "JunctionB_South"))


func _build_cameras() -> void:
	var c := JUNCTION_CENTER
	_add_camera("modelos", Vector3(0.45, 2.45, 3.6), Vector3(0.45, 2.75, 0.0), 45.0)
	_add_camera("cruzamento de cima", c + Vector3(10.0, 11.0, 10.0), c + Vector3(0.0, 1.0, 0.0), 55.0)
	_add_camera("motorista na avenida", c + Vector3(-16.0, 1.3, 2.0), c + Vector3(0.0, 2.4, 3.0), 45.0)
	_add_camera("motorista na rua", c + Vector3(-1.5, 1.3, -16.0), c + Vector3(-2.0, 2.4, 0.0), 45.0)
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


## Cabeça montada num poste provisório. `ground` = ponto no chão sob a cabeça,
## `yaw` = rotação em Y (0 = olhando para +Z).
func _mount(variant: int, group: int, ground: Vector3, yaw: float, node_name: String) -> TrafficSignalHead:
	var head := TrafficSignalHead.new()
	head.name = node_name
	head.variant = variant
	head.group = group
	head.position = ground + Vector3(0.0, HEAD_HEIGHT, 0.0)
	head.rotation.y = yaw
	add_child(head)
	head.build()
	controller.register_head(head, group)

	# Poste: na avenida, atrás da coluna; na rua, na ponta do toco de braço.
	var local_post: Vector3
	var top: float
	if variant == Variant.AVENUE:
		local_post = Vector3(0.0, 0.0, -TrafficSignalHead.FRONT_Z - POST_RADIUS - 0.01)
		top = HEAD_HEIGHT + TrafficSignalHead.LENS_PITCH * 1.5
	else:
		var arm_end := TrafficSignalHead.STREET_HOUSING.x * 0.5 + TrafficSignalHead.BRACKET_GAP \
				+ TrafficSignalHead.TIMER_SIZE.x + TrafficSignalHead.ARM_LENGTH
		local_post = Vector3(arm_end + POST_RADIUS, 0.0, 0.0)
		top = HEAD_HEIGHT + TrafficSignalHead.BRACKET_Y + TrafficSignalHead.ARM_SECTION.x
	var p := ground + Basis(Vector3.UP, yaw) * local_post
	var post := MeshInstance3D.new()
	post.name = node_name + "_Post"
	var cyl := CylinderMesh.new()
	cyl.top_radius = POST_RADIUS
	cyl.bottom_radius = POST_RADIUS
	cyl.height = top
	cyl.radial_segments = 12
	post.mesh = cyl
	post.position = Vector3(p.x, top * 0.5, p.z)
	post.material_override = TrafficSignalKit.metal_material()
	add_child(post)
	return head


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
