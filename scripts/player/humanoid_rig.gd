extends Node3D
class_name HumanoidRig
## Rig humanoide articulado (1,80 m), construído por código.
##
## Aparência inspirada em manequins de aplicativos de academia: membros com
## volume muscular (cilindros cônicos + esferas nas articulações), tronco
## arredondado (peito, abdômen e pelve), pescoço, mãos e pés proporcionais.
## Sem rosto detalhado e sem partes íntimas.
##
## Hierarquia de pivôs articulados (equivalente a Skeleton3D para um rig
## provisório): cada articulação é um Node3D cuja rotação move a parte
## correspondente. O AnimationController anima as articulações de verdade e a
## estrutura aceita trocar por Skeleton3D/AnimationPlayer definitivo mantendo
## a API (get_joint/reset_pose/joint_height).
##
## Alturas de referência (mundo, em pé, pés em y=0):
##   tornozelo 0.09 · joelho 0.48 · quadril 0.92 · ombro 1.45 ·
##   pescoço 1.48 · cabeça (centro) 1.67 · topo 1.80.

const TOTAL_HEIGHT: float = 1.80

# Articulações (pivôs).
var pelvis: Node3D
var spine: Node3D
var neck: Node3D
var head: Node3D
var shoulder_l: Node3D
var elbow_l: Node3D
var wrist_l: Node3D
var shoulder_r: Node3D
var elbow_r: Node3D
var wrist_r: Node3D
var hip_l: Node3D
var knee_l: Node3D
var ankle_l: Node3D
var hip_r: Node3D
var knee_r: Node3D
var ankle_r: Node3D

var _built: bool = false
var _mat_shirt: StandardMaterial3D
var _mat_pants: StandardMaterial3D
var _mat_skin: StandardMaterial3D
var _mat_shoe: StandardMaterial3D


func _ready() -> void:
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_make_materials()
	_build_body()


func _make_materials() -> void:
	# Paleta neutra tipo "manequim de app de academia", com leve variação.
	_mat_shirt = _material(Color(0.30, 0.40, 0.55), 0.72)
	_mat_pants = _material(Color(0.17, 0.19, 0.24), 0.82)
	_mat_skin = _material(Color(0.78, 0.62, 0.50), 0.68)
	_mat_shoe = _material(Color(0.09, 0.09, 0.11), 0.75)


func _build_body() -> void:
	# --- Pelve / glúteos ---
	pelvis = _pivot(self, "Pelvis", Vector3(0, 0.92, 0))
	var glutes := _sphere(pelvis, 0.155, 0.24, Vector3(0, -0.02, 0.02), _mat_pants)
	glutes.scale = Vector3(1.16, 0.80, 0.96)

	# --- Tronco (coluna) em três volumes: abdômen, peito, trapézio ---
	spine = _pivot(pelvis, "Spine", Vector3(0, 0, 0))
	var abdomen := _sphere(spine, 0.145, 0.30, Vector3(0, 0.13, 0), _mat_shirt)
	abdomen.scale = Vector3(1.02, 0.95, 0.74)
	var chest := _sphere(spine, 0.19, 0.36, Vector3(0, 0.36, -0.005), _mat_shirt)
	chest.scale = Vector3(1.08, 0.86, 0.74)
	var traps := _sphere(spine, 0.15, 0.20, Vector3(0, 0.50, 0), _mat_shirt)
	traps.scale = Vector3(1.15, 0.55, 0.75)

	# --- Pescoço e cabeça ---
	neck = _pivot(spine, "Neck", Vector3(0, 0.56, 0))
	_cyl(neck, 0.052, 0.058, 0.13, Vector3(0, 0.06, 0), _mat_skin)
	head = _pivot(neck, "Head", Vector3(0, 0.19, 0))
	var skull := _sphere(head, 0.105, 0.26, Vector3(0, 0.0, 0.0), _mat_skin)
	skull.scale = Vector3(0.90, 1.0, 0.96)
	# Mandíbula/queixo sutil (dá leitura de cabeça humana, sem rosto).
	var jaw := _sphere(head, 0.075, 0.12, Vector3(0, -0.075, -0.03), _mat_skin)
	jaw.scale = Vector3(0.9, 0.85, 0.9)

	# --- Braços (ombro → cotovelo → pulso) ---
	shoulder_l = _pivot(spine, "ShoulderL", Vector3(-0.195, 0.50, 0))
	shoulder_l.rotation.z = deg_to_rad(8.0)
	_arm(shoulder_l, true)
	shoulder_r = _pivot(spine, "ShoulderR", Vector3(0.195, 0.50, 0))
	shoulder_r.rotation.z = deg_to_rad(-8.0)
	_arm(shoulder_r, false)

	# --- Pernas (quadril → joelho → tornozelo) ---
	hip_l = _pivot(pelvis, "HipL", Vector3(-0.095, -0.02, 0))
	_leg(hip_l, true)
	hip_r = _pivot(pelvis, "HipR", Vector3(0.095, -0.02, 0))
	_leg(hip_r, false)


func _arm(shoulder: Node3D, is_left: bool) -> void:
	# Deltóide arredondado.
	var delt := _sphere(shoulder, 0.078, 0.15, Vector3(0, 0.01, 0), _mat_shirt)
	delt.scale = Vector3(1.0, 0.95, 1.0)
	# Bíceps/tríceps (cilindro cônico).
	_cyl(shoulder, 0.062, 0.048, 0.30, Vector3(0, -0.15, 0), _mat_shirt)
	var elbow := _pivot(shoulder, "Elbow", Vector3(0, -0.30, 0))
	_sphere(elbow, 0.05, 0.10, Vector3.ZERO, _mat_skin)
	# Antebraço (mais fino no pulso).
	_cyl(elbow, 0.05, 0.035, 0.27, Vector3(0, -0.135, 0), _mat_skin)
	var wrist := _pivot(elbow, "Wrist", Vector3(0, -0.27, 0))
	_sphere(wrist, 0.04, 0.08, Vector3.ZERO, _mat_skin)
	# Mão: palma achatada e alongada.
	var hand := _sphere(wrist, 0.045, 0.115, Vector3(0, -0.06, -0.005), _mat_skin)
	hand.scale = Vector3(0.8, 1.15, 0.5)
	if is_left:
		elbow_l = elbow
		wrist_l = wrist
	else:
		elbow_r = elbow
		wrist_r = wrist


func _leg(hip: Node3D, is_left: bool) -> void:
	# Coxa (quadríceps) cônica, mais grossa em cima.
	_cyl(hip, 0.10, 0.068, 0.44, Vector3(0, -0.22, 0), _mat_pants)
	var knee := _pivot(hip, "Knee", Vector3(0, -0.44, 0))
	_sphere(knee, 0.068, 0.13, Vector3.ZERO, _mat_pants)
	# Panturrilha cônica.
	_cyl(knee, 0.068, 0.042, 0.39, Vector3(0, -0.195, 0), _mat_pants)
	var ankle := _pivot(knee, "Ankle", Vector3(0, -0.39, 0))
	_sphere(ankle, 0.048, 0.096, Vector3.ZERO, _mat_shoe)
	# Pé alongado para frente (-Z), sola no chão.
	var foot := _box(ankle, Vector3(0.095, 0.085, 0.25), Vector3(0, -0.045, -0.055), _mat_shoe)
	foot.scale = Vector3(1.0, 1.0, 1.0)
	if is_left:
		knee_l = knee
		ankle_l = ankle
	else:
		knee_r = knee
		ankle_r = ankle


# ------------------------------------------------------------- Helpers -----

func _pivot(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n


## Cilindro cônico (topo/base com raios diferentes) para membros com volume.
func _cyl(parent: Node3D, top_r: float, bot_r: float, length: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = length
	mesh.radial_segments = 14
	mesh.rings = 2
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


# ------------------------------------------------------------- API ---------

func total_height() -> float:
	return TOTAL_HEIGHT


## Altura medida a partir das meshes (topo - base), em metros.
func measured_height() -> float:
	ensure_built()
	var bounds := _mesh_bounds(self, [INF, -INF])
	var lo: float = bounds[0]
	var hi: float = bounds[1]
	return 0.0 if lo == INF else (hi - lo)


func _mesh_bounds(node: Node, acc: Array) -> Array:
	var lo: float = acc[0]
	var hi: float = acc[1]
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb: AABB = mi.mesh.get_aabb()
			var corners: Array[Vector3] = [
				aabb.position,
				aabb.position + Vector3(aabb.size.x, 0, 0),
				aabb.position + Vector3(0, aabb.size.y, 0),
				aabb.position + Vector3(0, 0, aabb.size.z),
				aabb.position + Vector3(aabb.size.x, aabb.size.y, 0),
				aabb.position + Vector3(aabb.size.x, 0, aabb.size.z),
				aabb.position + Vector3(0, aabb.size.y, aabb.size.z),
				aabb.position + aabb.size,
			]
			for c in corners:
				var world: Vector3 = mi.global_transform * c
				lo = minf(lo, world.y)
				hi = maxf(hi, world.y)
	for child in node.get_children():
		var res := _mesh_bounds(child, [lo, hi])
		lo = res[0]
		hi = res[1]
	return [lo, hi]


func get_joint(joint_name: String) -> Node3D:
	ensure_built()
	match joint_name:
		"pelvis": return pelvis
		"spine": return spine
		"neck": return neck
		"head": return head
		"shoulder_l": return shoulder_l
		"elbow_l": return elbow_l
		"wrist_l": return wrist_l
		"shoulder_r": return shoulder_r
		"elbow_r": return elbow_r
		"wrist_r": return wrist_r
		"hip_l": return hip_l
		"knee_l": return knee_l
		"ankle_l": return ankle_l
		"hip_r": return hip_r
		"knee_r": return knee_r
		"ankle_r": return ankle_r
		_: return null


func joint_names() -> Array:
	return [
		"pelvis", "spine", "neck", "head",
		"shoulder_l", "elbow_l", "wrist_l",
		"shoulder_r", "elbow_r", "wrist_r",
		"hip_l", "knee_l", "ankle_l",
		"hip_r", "knee_r", "ankle_r",
	]


func joint_height(joint_name: String) -> float:
	var j := get_joint(joint_name)
	if j == null:
		return -1.0
	return (global_transform.affine_inverse() * j.global_position).y


func reset_pose() -> void:
	ensure_built()
	pelvis.position.y = 0.92
	spine.rotation = Vector3.ZERO
	neck.rotation = Vector3.ZERO
	head.rotation = Vector3.ZERO
	shoulder_l.rotation = Vector3(0.0, 0.0, deg_to_rad(8.0))
	shoulder_r.rotation = Vector3(0.0, 0.0, deg_to_rad(-8.0))
	for e in [elbow_l, elbow_r]:
		e.rotation = Vector3(0.22, 0.0, 0.0)
	for w in [wrist_l, wrist_r]:
		w.rotation = Vector3.ZERO
	for h in [hip_l, hip_r]:
		h.rotation = Vector3.ZERO
	for k in [knee_l, knee_r]:
		k.rotation = Vector3.ZERO
	for a in [ankle_l, ankle_r]:
		a.rotation = Vector3.ZERO
