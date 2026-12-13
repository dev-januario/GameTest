extends Node3D
class_name TrafficSignalJunction
## Todos os semáforos de UM cruzamento mesclados em poucas malhas (D5).
##
## Em vez de um `TrafficSignalHead` por cabeça (vários nós cada), o cruzamento
## desenha todas as cabeças, braços e postes com `TrafficSignalGeometry` e junta
## tudo por material:
##
##   SignalDark                carcaças, palas e caixas dos temporizadores
##   SignalMetal               suportes, braços, cotovelos, postes e placas
##   SignalLens_g<G>_<aspecto> lentes do grupo G de um aspecto (3 por grupo)
##   SignalDisplay_g<G>        telas do temporizador do grupo G
##
## O número de malhas é fixo por cruzamento: mais cabeças só somam triângulos.
## Para o `TrafficSignalController`, cada grupo é um `GroupProxy` com a mesma
## interface da cabeça (`apply_aspect`, `set_countdown_material`).
##
## Placement (Dictionary):
##   variant  `TrafficSignalGeometry.AVENUE` / `STREET`
##   group    índice do grupo no controlador
##   head     Vector2 (x, z) do centro da cabeça
##   facing   Vector3 horizontal para onde as lentes olham (para quem chega)
##   pole     Vector2 (x, z) do eixo do poste, no +X local da cabeça
##   ground_y altura do piso sob o poste

const G := preload("res://scripts/traffic/traffic_signal_geometry.gd")

const ASPECT_NAMES := ["red", "amber", "green"]
## Modo mesclado: menos segmentos que a vitrine (D5).
const LENS_SEGMENTS := 16
const VISOR_SEGMENTS := 8
const MOUNT_SEGMENTS := 8


## Interface de "cabeça" de um grupo para o controlador.
class GroupProxy extends RefCounted:
	var lenses: Array[MeshInstance3D] = []  # por aspecto (null se o grupo não tem)
	var display: MeshInstance3D
	var aspect: int = -1

	func apply_aspect(new_aspect: int) -> void:
		aspect = new_aspect
		for a in lenses.size():
			if lenses[a] != null:
				lenses[a].material_override = TrafficSignalKit.lens_material(a, a == new_aspect)

	func set_countdown_material(material: ShaderMaterial) -> void:
		if display != null:
			display.material_override = material


var placements: Array = []
var _proxies: Array[GroupProxy] = []
var _poles: Array[Vector3] = []
var _head_xforms: Array[Transform3D] = []
var _pole_tops: PackedFloat64Array = PackedFloat64Array()


## Desenha o cruzamento e registra os grupos no controlador.
func build(new_placements: Array, controller: TrafficSignalController, road_y: float) -> void:
	placements = new_placements
	var groups := 0
	for p in placements:
		groups = maxi(groups, int(p["group"]) + 1)
	if controller != null:
		groups = maxi(groups, controller.get_plan().group_count())

	var dark := ScenarioMesh.new()
	var metal := ScenarioMesh.new()
	var lens_meshes := []  # [g][aspect] -> ScenarioMesh
	var displays := []     # [g] -> Array de Transform3D da tela
	for g in groups:
		lens_meshes.append([ScenarioMesh.new(), ScenarioMesh.new(), ScenarioMesh.new()])
		displays.append([])

	for p in placements:
		var variant: int = p["variant"]
		var g: int = p["group"]
		var xf := head_transform(p, road_y)
		_head_xforms.append(xf)
		var lens_sms: Array = lens_meshes[g]
		G.emit_head(variant, xf, {
			"housing": dark, "metal": metal, "visor_segments": VISOR_SEGMENTS,
			"lens": func(a: int, face: Vector3) -> void:
				G.emit_lens_disc(lens_sms[a], xf, face, LENS_SEGMENTS),
		})
		var head: Vector2 = p["head"]
		var pole: Vector2 = p["pole"]
		var ground: float = p["ground_y"]
		var to_pole := Vector3(pole.x - head.x, 0.0, pole.y - head.y)
		if to_pole.normalized().dot(xf.basis.x) < 0.999:
			push_warning("TrafficSignalJunction: poste fora do +X local da cabeça em %s" % str(head))
		var mount := G.emit_mount(variant, xf, to_pole.length(), ground,
				{"metal": metal, "mount_segments": MOUNT_SEGMENTS})
		_pole_tops.append((mount["pole_top"] as Vector3).y)
		_poles.append(Vector3(pole.x, ground, pole.y))
		displays[g].append(xf * Transform3D(Basis.IDENTITY, G.screen_center(variant)))

	_add_mesh("SignalDark", dark.commit(), TrafficSignalKit.housing_material(), true)
	_add_mesh("SignalMetal", metal.commit(), TrafficSignalKit.metal_material(), true)
	for g in groups:
		var proxy := GroupProxy.new()
		for a in 3:
			var sm: ScenarioMesh = lens_meshes[g][a]
			if sm.is_empty():
				proxy.lenses.append(null)
				continue
			proxy.lenses.append(_add_mesh("SignalLens_g%d_%s" % [g, ASPECT_NAMES[a]], sm.commit(),
					TrafficSignalKit.lens_material(a, false), false))
		if not displays[g].is_empty():
			var idle := TrafficSignalKit.new_countdown_material()
			idle.set_shader_parameter("lit", false)
			proxy.display = _add_mesh("SignalDisplay_g%d" % g, _display_mesh(displays[g]), idle, false)
		_proxies.append(proxy)
		if controller != null and (proxy.display != null or proxy.lenses.any(func(l): return l != null)):
			controller.register_head(proxy, g)


## Transform da cabeça: lentes (+Z local) para `facing`, base a 5,50 m.
static func head_transform(p: Dictionary, road_y: float) -> Transform3D:
	var facing: Vector3 = p["facing"]
	var head: Vector2 = p["head"]
	var yaw := atan2(facing.x, facing.z)
	var y := G.head_center_y(p["variant"], road_y)
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(head.x, y, head.y))


func group_proxy(group: int) -> GroupProxy:
	return _proxies[group]


## Base de cada poste (x, piso, z), na ordem dos placements.
func pole_positions() -> Array[Vector3]:
	return _poles


## Altura do topo do poste `i` (onde começa o cotovelo).
func pole_top_y(i: int) -> float:
	return _pole_tops[i]


func head_transforms() -> Array[Transform3D]:
	return _head_xforms


# ------------------------------------------------------------- Interno ----

## Telas do grupo: os quads do `QuadMesh` (UV 0–1, que o shader exige),
## levados para cada cabeça.
func _display_mesh(xforms: Array) -> ArrayMesh:
	var quad := QuadMesh.new()
	quad.size = G.TIMER_SCREEN
	var src := quad.get_mesh_arrays()
	var sv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var su: PackedVector2Array = src[Mesh.ARRAY_TEX_UV]
	var si: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for xf: Transform3D in xforms:
		var base := verts.size()
		for i in sv.size():
			verts.append(xf * sv[i])
			normals.append((xf.basis * sn[i]).normalized())
			uvs.append(su[i])
		for i in si:
			indices.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


func _add_mesh(node_name: String, mesh: ArrayMesh, material: Material, shadows: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
