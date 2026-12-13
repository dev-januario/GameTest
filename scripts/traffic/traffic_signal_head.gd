extends Node3D
class_name TrafficSignalHead
## Cabeça de semáforo (grupo focal) com temporizador — modelos do desenho (D6).
##
##   AVENUE  "T": dois vermelhos lado a lado em cima, amarelo e verde embaixo,
##           temporizador à direita num suporte curto.
##   STREET  vertical vermelho / amarelo / verde, temporizador à direita num
##           suporte. O braço até o poste vem de `emit_mount()`.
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

# --- Medidas (vêm de TrafficSignalGeometry, a fonte única) -------------------
const LENS_PITCH := TrafficSignalGeometry.LENS_PITCH
const HOUSING_DEPTH := TrafficSignalGeometry.HOUSING_DEPTH
const FRONT_Z := TrafficSignalGeometry.FRONT_Z
const STREET_HOUSING := TrafficSignalGeometry.STREET_HOUSING
const AVENUE_TOP := TrafficSignalGeometry.AVENUE_TOP
const AVENUE_COLUMN := TrafficSignalGeometry.AVENUE_COLUMN
const VISOR_RADIUS := TrafficSignalGeometry.VISOR_RADIUS
const VISOR_DEPTH_TOP := TrafficSignalGeometry.VISOR_DEPTH_TOP
const VISOR_DEPTH_SIDE := TrafficSignalGeometry.VISOR_DEPTH_SIDE
const VISOR_SEGMENTS := TrafficSignalGeometry.VISOR_SEGMENTS
const TIMER_SIZE := TrafficSignalGeometry.TIMER_SIZE
const TIMER_SCREEN := TrafficSignalGeometry.TIMER_SCREEN
const TIMER_CENTER_Y := TrafficSignalGeometry.TIMER_CENTER_Y
const BRACKET_GAP := TrafficSignalGeometry.BRACKET_GAP
const BRACKET_Y := TrafficSignalGeometry.BRACKET_Y
const BRACKET_SECTION := TrafficSignalGeometry.BRACKET_SECTION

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
	var timer := ScenarioMesh.new()
	var bracket := ScenarioMesh.new()
	_visors = TrafficSignalGeometry.emit_head(variant, Transform3D.IDENTITY, {
		"housing": housing, "timer": timer, "metal": bracket, "lens": _add_lens,
	})
	_add_mesh("Housing", housing.commit(), TrafficSignalKit.housing_material())
	_add_mesh("Timer", timer.commit(), TrafficSignalKit.housing_material())
	_add_mesh("Bracket", bracket.commit(), TrafficSignalKit.metal_material())

	# Tela do temporizador: quad na face frontal da caixa.
	var quad := QuadMesh.new()
	quad.size = TIMER_SCREEN
	_display = MeshInstance3D.new()
	_display.name = "TimerDisplay"
	_display.mesh = quad
	_display.position = TrafficSignalGeometry.screen_center(variant)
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

func _add_lens(lens_aspect: int, face_center: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Lens%d" % _lenses.size()
	mi.mesh = TrafficSignalKit.lens_mesh()
	mi.position = face_center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_lenses.append({"aspect": lens_aspect, "position": mi.position, "node": mi})


func _add_mesh(node_name: String, mesh: ArrayMesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	return mi
