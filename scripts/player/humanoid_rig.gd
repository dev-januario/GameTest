extends Node3D
class_name HumanoidRig
## Rig humanoide articulado (1,80 m), construído por código.
##
## Revisão gráfica (estilo GTA San Andreas, low/medium poly):
##  - anatomia com VOLUME real: torso em "loft" (ombros largos → cintura
##    estreita), peitoral, escápulas, panturrilha, bíceps e antebraço cônicos;
##  - cabeça com crânio, mandíbula, queixo, maçãs do rosto, nariz, orelhas,
##    sobrancelhas, olhos, boca e cabelo — em vez de uma bola lisa;
##  - mãos com palma + dedos agrupados e polegar; pés com calçado, solado,
##    biqueira e cadarço;
##  - roupas: regata com gola, calça jeans com cós, cinto e barra, tênis claro;
##  - texturas procedurais (tecido, jeans, pele) em triplanar.
##
## A API (articulações, reset_pose, joint_height) é IDÊNTICA à anterior, então
## o AnimationController, o StepClimber e os testes continuam funcionando sem
## mudanças. Só a geometria e os materiais mudaram.
##
## Alturas de referência (mundo, em pé, pés em y=0):
##   tornozelo 0.09 · joelho 0.48 · quadril 0.92 · ombro 1.45 ·
##   pescoço 1.48 · cabeça (centro) 1.67 · topo 1.80.

const TOTAL_HEIGHT: float = 1.80
const SEGMENTS_LIMB: int = 12
const SEGMENTS_TORSO: int = 16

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
var _mat_shirt_dark: StandardMaterial3D
var _mat_pants: StandardMaterial3D
var _mat_skin: StandardMaterial3D
var _mat_hair: StandardMaterial3D
var _mat_shoe: StandardMaterial3D
var _mat_sole: StandardMaterial3D
var _mat_eye: StandardMaterial3D
var _mat_belt: StandardMaterial3D


func _ready() -> void:
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_make_materials()
	_build_body()


func _make_materials() -> void:
	# Protagonista no estilo GTA SA: regata clara, jeans, tênis branco.
	_mat_shirt = _material(Color(0.86, 0.86, 0.84), 0.92, TextureFactory.fabric(), 3.5)
	_mat_shirt_dark = _material(Color(0.70, 0.70, 0.68), 0.92, TextureFactory.fabric(), 3.5)
	_mat_pants = _material(Color(0.30, 0.38, 0.54), 0.94, TextureFactory.fabric(), 3.0)
	_mat_skin = _material(Color(0.76, 0.58, 0.44), 0.72, TextureFactory.skin(), 5.0)
	_mat_hair = _material(Color(0.10, 0.09, 0.09), 0.86, TextureFactory.fabric(), 4.0)
	_mat_shoe = _material(Color(0.88, 0.88, 0.86), 0.80, TextureFactory.fabric(), 4.0)
	_mat_sole = _material(Color(0.20, 0.20, 0.21), 0.90)
	_mat_eye = _material(Color(0.10, 0.10, 0.11), 0.30)
	_mat_belt = _material(Color(0.16, 0.13, 0.11), 0.80, TextureFactory.fabric(), 3.0)


# ------------------------------------------------------------ Construção ---

func _build_body() -> void:
	_build_pelvis()
	_build_torso()
	_build_head()
	_build_arm(true)
	_build_arm(false)
	_build_leg(true)
	_build_leg(false)


## Pelve: quadris com largura natural, glúteos e cós da calça.
func _build_pelvis() -> void:
	pelvis = _pivot(self, "Pelvis", Vector3(0, 0.92, 0))
	_loft(pelvis, [
		{"y": 0.075, "rx": 0.128, "rz": 0.098},
		{"y": 0.010, "rx": 0.152, "rz": 0.110},
		{"y": -0.070, "rx": 0.166, "rz": 0.116},
		{"y": -0.150, "rx": 0.140, "rz": 0.100},
		{"y": -0.185, "rx": 0.100, "rz": 0.082},
	], SEGMENTS_TORSO, _mat_pants, true)
	# Glúteos.
	var glutes := _sphere(pelvis, 0.098, 0.17, Vector3(0, -0.085, 0.052), _mat_pants)
	glutes.scale = Vector3(1.55, 0.85, 1.0)
	# Cinto e fivela.
	_torus(pelvis, 0.150, 0.020, Vector3(0, 0.055, 0), _mat_belt)
	_box(pelvis, Vector3(0.055, 0.035, 0.014), Vector3(0, 0.055, 0.108), _mat_belt)


## Tronco em três seções articuladas (abdômen, peito, trapézio) num único
## loft contínuo — dá a silhueta em V do torso humano.
func _build_torso() -> void:
	spine = _pivot(pelvis, "Spine", Vector3(0, 0, 0))
	_loft(spine, [
		{"y": 0.02, "rx": 0.135, "rz": 0.098},
		{"y": 0.10, "rx": 0.128, "rz": 0.094},
		{"y": 0.19, "rx": 0.134, "rz": 0.098},
		{"y": 0.27, "rx": 0.150, "rz": 0.104},
		{"y": 0.34, "rx": 0.170, "rz": 0.110},
		{"y": 0.41, "rx": 0.184, "rz": 0.113},
		{"y": 0.47, "rx": 0.186, "rz": 0.108},
		{"y": 0.515, "rx": 0.150, "rz": 0.092},
	], SEGMENTS_TORSO, _mat_shirt, true)
	# Peitoral (volume frontal discreto: o loft já dá a forma do torso).
	var chest := _sphere(spine, 0.062, 0.13, Vector3(0, 0.365, -0.062), _mat_shirt)
	chest.scale = Vector3(1.55, 0.90, 0.62)
	# Escápulas/ombros (massa do trapézio, sem invadir os braços).
	var traps := _sphere(spine, 0.070, 0.105, Vector3(0, 0.487, 0.012), _mat_shirt)
	traps.scale = Vector3(1.30, 0.55, 0.95)
	# Decote da regata.
	var collar := _torus(spine, 0.058, 0.012, Vector3(0, 0.512, -0.004), _mat_shirt_dark)
	collar.scale = Vector3(1.25, 1.0, 1.0)


func _build_head() -> void:
	neck = _pivot(spine, "Neck", Vector3(0, 0.56, 0))
	_loft(neck, [
		{"y": 0.005, "rx": 0.062, "rz": 0.056},
		{"y": 0.075, "rx": 0.053, "rz": 0.050},
		{"y": 0.135, "rx": 0.050, "rz": 0.048},
	], 12, _mat_skin, true)

	head = _pivot(neck, "Head", Vector3(0, 0.19, 0))
	# Crânio (levemente alongado para trás, testa mais alta).
	var skull := _sphere(head, 0.098, 0.235, Vector3(0, 0.008, 0.004), _mat_skin)
	skull.scale = Vector3(0.94, 1.0, 1.02)
	# Mandíbula + queixo (define o rosto humano).
	var jaw := _sphere(head, 0.072, 0.115, Vector3(0, -0.072, -0.022), _mat_skin)
	jaw.scale = Vector3(0.95, 0.90, 0.98)
	var chin := _sphere(head, 0.032, 0.055, Vector3(0, -0.108, -0.058), _mat_skin)
	chin.scale = Vector3(1.0, 0.85, 0.9)
	# Maçãs do rosto.
	for sx in [-1.0, 1.0]:
		var cheek := _sphere(head, 0.030, 0.055,
			Vector3(0.052 * sx, -0.030, -0.070), _mat_skin)
		cheek.scale = Vector3(1.0, 0.9, 0.8)
	# Nariz (prisma alongado).
	_box(head, Vector3(0.030, 0.052, 0.038), Vector3(0, -0.020, -0.098), _mat_skin)
	# Sobrancelhas.
	for sx in [-1.0, 1.0]:
		var brow := _box(head, Vector3(0.042, 0.011, 0.014),
			Vector3(0.036 * sx, 0.028, -0.092), _mat_hair)
		brow.rotation.z = deg_to_rad(-6.0 * sx)
	# Olhos (dão leitura de rosto mesmo à distância).
	for sx in [-1.0, 1.0]:
		var eye := _sphere(head, 0.0155, 0.031,
			Vector3(0.037 * sx, 0.004, -0.088), _mat_eye)
		eye.scale = Vector3(1.0, 0.85, 0.7)
	# Boca.
	_box(head, Vector3(0.042, 0.008, 0.012), Vector3(0, -0.062, -0.092), _mat_hair)
	# Orelhas.
	for sx in [-1.0, 1.0]:
		var ear := _sphere(head, 0.020, 0.048,
			Vector3(0.094 * sx, -0.004, 0.006), _mat_skin)
		ear.scale = Vector3(0.45, 1.0, 0.75)
	# Cabelo: calota cobrindo o topo, as têmporas e a nuca (por fora do crânio).
	var hair := _sphere(head, 0.108, 0.175, Vector3(0, 0.040, 0.010), _mat_hair)
	hair.scale = Vector3(1.00, 0.80, 1.06)
	var back_hair := _sphere(head, 0.098, 0.15, Vector3(0, -0.005, 0.040), _mat_hair)
	back_hair.scale = Vector3(0.97, 0.90, 0.80)
	# Tufo frontal (franja) para dar contorno ao rosto.
	var fringe := _box(head, Vector3(0.115, 0.030, 0.030),
		Vector3(0, 0.075, -0.078), _mat_hair)
	fringe.rotation.x = deg_to_rad(14.0)


func _build_arm(is_left: bool) -> void:
	var sx := -1.0 if is_left else 1.0
	var shoulder := _pivot(spine, "ShoulderL" if is_left else "ShoulderR",
		Vector3(0.192 * sx, 0.487, 0.0))
	shoulder.rotation.z = deg_to_rad(8.0 * -sx)

	# Deltóide coberto pela manga da camiseta.
	var delt := _sphere(shoulder, 0.058, 0.115, Vector3(0.004 * sx, 0.006, 0.0), _mat_shirt)
	delt.scale = Vector3(1.05, 1.0, 1.0)
	# Manga curta (ombro → meio do bíceps), com barra.
	_loft(shoulder, [
		{"y": 0.02, "rx": 0.056, "rz": 0.056},
		{"y": -0.045, "rx": 0.059, "rz": 0.059},
		{"y": -0.105, "rx": 0.054, "rz": 0.054},
		{"y": -0.128, "rx": 0.052, "rz": 0.052},
	], SEGMENTS_LIMB, _mat_shirt, true)
	_torus(shoulder, 0.046, 0.008, Vector3(0, -0.130, 0), _mat_shirt_dark)
	# Braço (pele): bíceps → cotovelo, volume muscular.
	_loft(shoulder, [
		{"y": -0.120, "rx": 0.047, "rz": 0.047},
		{"y": -0.165, "rx": 0.049, "rz": 0.050},
		{"y": -0.215, "rx": 0.045, "rz": 0.046},
		{"y": -0.262, "rx": 0.040, "rz": 0.041},
		{"y": -0.292, "rx": 0.038, "rz": 0.039},
	], SEGMENTS_LIMB, _mat_skin, true)

	var elbow := _pivot(shoulder, "Elbow", Vector3(0, -0.30, 0))
	var elb := _sphere(elbow, 0.037, 0.062, Vector3.ZERO, _mat_skin)
	elb.scale = Vector3(1.0, 1.0, 1.05)
	# Antebraço: mais grosso no cotovelo, afinando no punho.
	_loft(elbow, [
		{"y": 0.005, "rx": 0.040, "rz": 0.041},
		{"y": -0.065, "rx": 0.038, "rz": 0.039},
		{"y": -0.145, "rx": 0.031, "rz": 0.032},
		{"y": -0.235, "rx": 0.025, "rz": 0.026},
	], SEGMENTS_LIMB, _mat_skin, true)

	var wrist := _pivot(elbow, "Wrist", Vector3(0, -0.255, 0))
	# Palma da mão (achatada).
	_box(wrist, Vector3(0.062, 0.085, 0.032), Vector3(0, -0.048, 0), _mat_skin)
	# Dedos agrupados (dois blocos) + polegar.
	var fingers_a := _box(wrist, Vector3(0.030, 0.062, 0.024),
		Vector3(-0.014, -0.112, 0.002), _mat_skin)
	fingers_a.rotation.x = deg_to_rad(-8.0)
	var fingers_b := _box(wrist, Vector3(0.027, 0.056, 0.022),
		Vector3(0.015, -0.110, 0.004), _mat_skin)
	fingers_b.rotation.x = deg_to_rad(-12.0)
	var thumb := _box(wrist, Vector3(0.024, 0.048, 0.024),
		Vector3(-0.034 * sx, -0.058, -0.010), _mat_skin)
	thumb.rotation.z = deg_to_rad(22.0 * sx)

	if is_left:
		shoulder_l = shoulder
		elbow_l = elbow
		wrist_l = wrist
	else:
		shoulder_r = shoulder
		elbow_r = elbow
		wrist_r = wrist


func _build_leg(is_left: bool) -> void:
	var sx := -1.0 if is_left else 1.0
	var hip := _pivot(pelvis, "HipL" if is_left else "HipR", Vector3(0.092 * sx, -0.02, 0))

	# Coxa: volume do quadríceps, afinando para o joelho.
	_loft(hip, [
		{"y": 0.01, "rx": 0.098, "rz": 0.100},
		{"y": -0.09, "rx": 0.094, "rz": 0.098},
		{"y": -0.19, "rx": 0.085, "rz": 0.090},
		{"y": -0.29, "rx": 0.073, "rz": 0.078},
		{"y": -0.395, "rx": 0.060, "rz": 0.064},
		{"y": -0.435, "rx": 0.056, "rz": 0.060},
	], SEGMENTS_LIMB, _mat_pants, true)

	var knee := _pivot(hip, "Knee", Vector3(0, -0.44, 0))
	var kneecap := _sphere(knee, 0.055, 0.085, Vector3(0, 0.005, -0.012), _mat_pants)
	kneecap.scale = Vector3(1.0, 0.95, 1.0)
	# Panturrilha: gêmeos salientes na parte de trás.
	_loft(knee, [
		{"y": -0.005, "rx": 0.056, "rz": 0.060},
		{"y": -0.075, "rx": 0.058, "rz": 0.066, "cz": 0.008},
		{"y": -0.155, "rx": 0.052, "rz": 0.060, "cz": 0.006},
		{"y": -0.255, "rx": 0.040, "rz": 0.044},
		{"y": -0.345, "rx": 0.032, "rz": 0.034},
	], SEGMENTS_LIMB, _mat_pants, true)
	# Barra da calça.
	_torus(knee, 0.033, 0.008, Vector3(0, -0.348, 0), _mat_pants)

	var ankle := _pivot(knee, "Ankle", Vector3(0, -0.39, 0))
	# Calçado: cabedal em loft + solado + biqueira + cadarço.
	_loft(ankle, [
		{"y": 0.035, "rx": 0.036, "rz": 0.040},
		{"y": -0.005, "rx": 0.040, "rz": 0.046, "cz": -0.010},
		{"y": -0.048, "rx": 0.044, "rz": 0.078, "cz": -0.036},
		{"y": -0.070, "rx": 0.042, "rz": 0.092, "cz": -0.052},
	], 12, _mat_shoe, true)
	_box(ankle, Vector3(0.090, 0.024, 0.215),
		Vector3(0, -0.078, -0.045), _mat_sole)
	var toe := _sphere(ankle, 0.042, 0.055, Vector3(0, -0.052, -0.128), _mat_shoe)
	toe.scale = Vector3(0.95, 0.75, 0.9)
	var lace := _box(ankle, Vector3(0.050, 0.012, 0.060),
		Vector3(0, -0.012, -0.062), _mat_shirt_dark)
	lace.rotation.x = deg_to_rad(-18.0)

	if is_left:
		hip_l = hip
		knee_l = knee
		ankle_l = ankle
	else:
		hip_r = hip
		knee_r = knee
		ankle_r = ankle


# ------------------------------------------------------------- Helpers -----

func _pivot(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n


## Loft: superfície de revolução em anéis elípticos empilhados em Y.
##
## Cada anel é {"y", "rx", "rz", "cx"?, "cz"?}. Produz uma malha suave com
## normais calculadas pela média das faces — ideal para membros e torso com
## transições anatômicas (ombro→bíceps→cotovelo), com poucos polígonos.
func _loft(parent: Node3D, rings: Array, segments: int, mat: Material,
		cap_ends: bool = false) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var ring_count := rings.size()

	for r in ring_count:
		var ring: Dictionary = rings[r]
		var y := float(ring.get("y", 0.0))
		var rx := float(ring.get("rx", 0.1))
		var rz := float(ring.get("rz", 0.1))
		var cx := float(ring.get("cx", 0.0))
		var cz := float(ring.get("cz", 0.0))
		for s in segments:
			var a := TAU * float(s) / float(segments)
			verts.append(Vector3(cx + cos(a) * rx, y, cz + sin(a) * rz))

	for r in range(ring_count - 1):
		var base := r * segments
		var next := (r + 1) * segments
		for s in segments:
			var s2 := (s + 1) % segments
			indices.append(base + s)
			indices.append(next + s)
			indices.append(next + s2)
			indices.append(base + s)
			indices.append(next + s2)
			indices.append(base + s2)

	# Normais por acumulação de faces (smooth shading).
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in verts.size():
		normals[i] = Vector3.ZERO
	for i in range(0, indices.size(), 3):
		var ia := indices[i]
		var ib := indices[i + 1]
		var ic := indices[i + 2]
		var n := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += n
		normals[ib] += n
		normals[ic] += n
	for i in normals.size():
		var n := normals[i]
		normals[i] = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP

	if cap_ends:
		# Tampas superior e inferior (leque para o centro do anel).
		var top_ring: Dictionary = rings[ring_count - 1]
		var top_center := Vector3(float(top_ring.get("cx", 0.0)),
			float(top_ring.get("y", 0.0)), float(top_ring.get("cz", 0.0)))
		var top_idx := verts.size()
		verts.append(top_center)
		normals.append(Vector3.UP)
		var top_base := (ring_count - 1) * segments
		for s in segments:
			var s2 := (s + 1) % segments
			indices.append(top_idx)
			indices.append(top_base + s)
			indices.append(top_base + s2)
		var bot_ring: Dictionary = rings[0]
		var bot_center := Vector3(float(bot_ring.get("cx", 0.0)),
			float(bot_ring.get("y", 0.0)), float(bot_ring.get("cz", 0.0)))
		var bot_idx := verts.size()
		verts.append(bot_center)
		normals.append(Vector3.DOWN)
		for s in segments:
			var s2 := (s + 1) % segments
			indices.append(bot_idx)
			indices.append(s2)
			indices.append(s)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 6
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


func _torus(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 16
	mesh.ring_segments = 8
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _material(color: Color, roughness: float, tex: Texture2D = null,
		world_scale: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if tex != null:
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(world_scale, world_scale, world_scale)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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