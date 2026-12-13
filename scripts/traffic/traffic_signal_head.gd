extends Node3D
class_name TrafficSignalHead
## Cabeça de semáforo (grupo focal) com temporizador — modelos do desenho (D6).
##
##   AVENUE  "T": dois vermelhos lado a lado em cima, amarelo e verde embaixo,
##           temporizador à direita num suporte curto.
##   STREET  vertical vermelho / amarelo / verde, temporizador à direita num
##           suporte e um toco de braço continuando para a direita.
##
## Espaço local: a cabeça olha para +Z (as lentes ficam na face +Z), +X é a
## DIREITA de quem olha o semáforo de frente, e a origem é o centro da carcaça
## (o centro da lente amarela). Altura, poste e posição na via ficam para a
## change de posicionamento.
##
## A cabeça NÃO tem relógio: o `TrafficSignalController` chama
## `apply_aspect()` e entrega o material do temporizador do grupo.

enum Variant { AVENUE, STREET }

const Aspect := TrafficSignalPlan.Aspect

# --- Medidas (D6), em metros --------------------------------------------------
## Distância entre centros de lentes (módulo do foco de 200 mm).
const LENS_PITCH := 0.30
const HOUSING_DEPTH := 0.22
const FRONT_Z := HOUSING_DEPTH * 0.5
## Rua: carcaça única 0,30 × 0,90.
const STREET_HOUSING := Vector3(0.30, 0.90, HOUSING_DEPTH)
## Avenida: linha de cima 0,60 × 0,30 (dois vermelhos) e coluna 0,30 × 0,60.
const AVENUE_TOP := Vector3(0.60, 0.30, HOUSING_DEPTH)
const AVENUE_COLUMN := Vector3(0.30, 0.60, HOUSING_DEPTH)
## Pala (visor): casca sobre a metade de cima da lente, mais funda no topo.
const VISOR_RADIUS := 0.118
const VISOR_DEPTH_TOP := 0.20
const VISOR_DEPTH_SIDE := 0.10
const VISOR_SEGMENTS := 12
const VISOR_OVERHANG := 0.35  # rad abaixo da horizontal, de cada lado
## Temporizador: caixa e tela.
const TIMER_SIZE := Vector3(0.46, 0.40, 0.12)
const TIMER_SCREEN := Vector2(0.38, 0.30)
## Topo do temporizador alinhado ao topo da carcaça.
const TIMER_CENTER_Y := 0.25
## Vão entre a carcaça e o temporizador (comprimento visível do suporte).
const BRACKET_GAP := 0.10
const BRACKET_Y := 0.30
const BRACKET_SECTION := Vector2(0.06, 0.06)
## Toco de braço da rua (para fixar no poste depois).
const ARM_LENGTH := 0.40
const ARM_SECTION := Vector2(0.08, 0.08)

@export var variant: Variant = Variant.STREET
## Grupo semafórico no controlador (0 = A, 1 = B, ...).
@export var group: int = 0
## Controlador opcional: se definido, a cabeça se registra no `_ready`.
@export var controller_path: NodePath

var aspect: int = -1

var _built := false
var _lenses: Array[Dictionary] = []
var _visors := 0
var _display: MeshInstance3D


func _ready() -> void:
	build()
	if not controller_path.is_empty():
		var ctl := get_node_or_null(controller_path) as TrafficSignalController
		if ctl != null:
			ctl.register_head(self, group)


## Constrói a geometria (idempotente).
func build() -> void:
	if _built:
		return
	_built = true
	var housing := ScenarioMesh.new()
	var housing_right: float
	if variant == Variant.AVENUE:
		housing.box(Vector3(0.0, LENS_PITCH, 0.0), AVENUE_TOP)
		housing.box(Vector3(0.0, -LENS_PITCH * 0.5, 0.0), AVENUE_COLUMN)
		housing_right = AVENUE_TOP.x * 0.5
		_add_lens(housing, Aspect.RED, Vector2(-LENS_PITCH * 0.5, LENS_PITCH))
		_add_lens(housing, Aspect.RED, Vector2(LENS_PITCH * 0.5, LENS_PITCH))
	else:
		housing.box(Vector3.ZERO, STREET_HOUSING)
		housing_right = STREET_HOUSING.x * 0.5
		_add_lens(housing, Aspect.RED, Vector2(0.0, LENS_PITCH))
	_add_lens(housing, Aspect.AMBER, Vector2(0.0, 0.0))
	_add_lens(housing, Aspect.GREEN, Vector2(0.0, -LENS_PITCH))
	_add_mesh("Housing", housing.commit(), TrafficSignalKit.housing_material())

	# Temporizador à direita, preso por um suporte.
	var timer_left := housing_right + BRACKET_GAP
	var timer_center := Vector3(timer_left + TIMER_SIZE.x * 0.5, TIMER_CENTER_Y, 0.0)
	var timer := ScenarioMesh.new()
	timer.box(timer_center, TIMER_SIZE)
	_add_mesh("Timer", timer.commit(), TrafficSignalKit.housing_material())

	var bracket := ScenarioMesh.new()
	# Entra 1 cm em cada caixa para não deixar fresta.
	bracket.box(Vector3(housing_right + BRACKET_GAP * 0.5, BRACKET_Y, 0.0),
			Vector3(BRACKET_GAP + 0.02, BRACKET_SECTION.x, BRACKET_SECTION.y))
	_add_mesh("Bracket", bracket.commit(), TrafficSignalKit.metal_material())

	if variant == Variant.STREET:
		var arm := ScenarioMesh.new()
		var arm_left := timer_left + TIMER_SIZE.x - 0.005
		arm.box(Vector3(arm_left + ARM_LENGTH * 0.5, BRACKET_Y, 0.0),
				Vector3(ARM_LENGTH, ARM_SECTION.x, ARM_SECTION.y))
		_add_mesh("ArmStub", arm.commit(), TrafficSignalKit.metal_material())

	# Tela do temporizador: quad na face frontal da caixa.
	var quad := QuadMesh.new()
	quad.size = TIMER_SCREEN
	_display = MeshInstance3D.new()
	_display.name = "TimerDisplay"
	_display.mesh = quad
	_display.position = Vector3(timer_center.x, timer_center.y, TIMER_SIZE.z * 0.5 + 0.003)
	_display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_display)
	# Sem controlador, o mostrador fica apagado.
	var idle := TrafficSignalKit.new_countdown_material()
	idle.set_shader_parameter("lit", false)
	_display.material_override = idle

	apply_aspect(aspect if aspect >= 0 else Aspect.RED)


## Acende só as lentes do aspecto (na avenida, os dois vermelhos juntos).
func apply_aspect(new_aspect: int) -> void:
	aspect = new_aspect
	for info in _lenses:
		var mi: MeshInstance3D = info["node"]
		mi.material_override = TrafficSignalKit.lens_material(info["aspect"], info["aspect"] == aspect)


func set_countdown_material(material: ShaderMaterial) -> void:
	build()
	_display.material_override = material


## Lentes construídas: `{aspect, position (local), node}`.
func lens_info() -> Array[Dictionary]:
	return _lenses


func visor_count() -> int:
	return _visors


func countdown_display() -> MeshInstance3D:
	return _display


# ------------------------------------------------------------- Interno ----

func _add_lens(housing: ScenarioMesh, lens_aspect: int, center: Vector2) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Lens%d" % _lenses.size()
	mi.mesh = TrafficSignalKit.lens_mesh()
	# A face da lente fica 3 mm à frente da carcaça.
	mi.position = Vector3(center.x, center.y, FRONT_Z + 0.003)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_lenses.append({"aspect": lens_aspect, "position": mi.position, "node": mi})
	_add_visor(housing, center)


## Pala: casca em arco sobre a lente, do lado de cima, mais funda no topo
## (protege do sol e dá a silhueta "de boné" das fotos de referência).
func _add_visor(housing: ScenarioMesh, center: Vector2) -> void:
	var a_start := -VISOR_OVERHANG
	var a_end := PI + VISOR_OVERHANG
	for i in VISOR_SEGMENTS:
		var a0 := lerpf(a_start, a_end, float(i) / float(VISOR_SEGMENTS))
		var a1 := lerpf(a_start, a_end, float(i + 1) / float(VISOR_SEGMENTS))
		var p0 := center + Vector2(cos(a0), sin(a0)) * VISOR_RADIUS
		var p1 := center + Vector2(cos(a1), sin(a1)) * VISOR_RADIUS
		var d0 := lerpf(VISOR_DEPTH_SIDE, VISOR_DEPTH_TOP, maxf(sin(a0), 0.0))
		var d1 := lerpf(VISOR_DEPTH_SIDE, VISOR_DEPTH_TOP, maxf(sin(a1), 0.0))
		housing.quad(
				Vector3(p0.x, p0.y, FRONT_Z), Vector3(p1.x, p1.y, FRONT_Z),
				Vector3(p1.x, p1.y, FRONT_Z + d1), Vector3(p0.x, p0.y, FRONT_Z + d0))
	_visors += 1


func _add_mesh(node_name: String, mesh: ArrayMesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	return mi
