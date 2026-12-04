extends RefCounted
class_name MeshBuilder
## Acumulador de geometria: monta UMA ArrayMesh a partir de vários primitivos.
##
## Usado para dar anatomia a elementos que precisam continuar sendo UMA
## draw call (pedestres em MultiMesh, carros, etc.): em vez de um box unitário
## esticado, o mesh resultante tem pernas, tronco, braços e cabeça.
##
## Tudo é gerado em espaço LOCAL do objeto, com Y para cima, -Z para frente.

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _indices := PackedInt32Array()


## Superfície de revolução com anéis elípticos empilhados em Y.
## `offset` desloca o primitivo inteiro (ex.: perna esquerda/direita).
func loft(rings: Array, segments: int, offset: Vector3 = Vector3.ZERO) -> void:
	var ring_count := rings.size()
	if ring_count < 2:
		return
	var base := _verts.size()
	for r in ring_count:
		var ring: Dictionary = rings[r]
		var y := float(ring.get("y", 0.0))
		var rx := float(ring.get("rx", 0.1))
		var rz := float(ring.get("rz", 0.1))
		var cx := float(ring.get("cx", 0.0))
		var cz := float(ring.get("cz", 0.0))
		for s in segments:
			var a := TAU * float(s) / float(segments)
			_verts.append(offset + Vector3(cx + cos(a) * rx, y, cz + sin(a) * rz))
	for r in range(ring_count - 1):
		var b0 := base + r * segments
		var b1 := base + (r + 1) * segments
		for s in segments:
			var s2 := (s + 1) % segments
			_indices.append(b0 + s)
			_indices.append(b1 + s)
			_indices.append(b1 + s2)
			_indices.append(b0 + s)
			_indices.append(b1 + s2)
			_indices.append(b0 + s2)
	_add_smooth_normals(base)


## Esfera achatada (cabeça, ombros, volumes).
func sphere(radius: float, center: Vector3, height: float = -1.0) -> void:
	var h := height if height > 0.0 else radius * 2.0
	sphere_scaled(radius, center, Vector3(1.0, h / (radius * 2.0), 1.0))


## Esfera com escala por eixo.
func sphere_scaled(radius: float, center: Vector3, scale: Vector3,
		segments: int = 10, rings: int = 6) -> void:
	var base := _verts.size()
	for r in range(rings + 1):
		var v := float(r) / float(rings)
		var phi := v * PI
		var ry := cos(phi)
		var rr := sin(phi)
		for s in segments:
			var a := TAU * float(s) / float(segments)
			var p := Vector3(cos(a) * rr, ry, sin(a) * rr) * radius
			_verts.append(center + Vector3(p.x * scale.x, p.y * scale.y, p.z * scale.z))
	for r in rings:
		var b0 := base + r * segments
		var b1 := base + (r + 1) * segments
		for s in segments:
			var s2 := (s + 1) % segments
			_indices.append(b0 + s)
			_indices.append(b1 + s)
			_indices.append(b1 + s2)
			_indices.append(b0 + s)
			_indices.append(b1 + s2)
			_indices.append(b0 + s2)
	_add_smooth_normals(base)


## Telhado de duas águas (prisma triangular) — usado nas casas/sobrados.
##
## `size` = (largura em X, altura do beiral ao cume, comprimento em Z).
## A base fica em y = -size.y*0.5 (encaixa no topo da parede).
func gable_roof(size: Vector3, center: Vector3, overhang: float = 0.0) -> void:
	var hx := size.x * 0.5 + overhang
	var hz := size.z * 0.5 + overhang
	var hy := size.y * 0.5
	var base := _verts.size()
	# 6 vértices: 4 da base + 2 do cume.
	_verts.append(center + Vector3(-hx, -hy, -hz))   # 0
	_verts.append(center + Vector3(hx, -hy, -hz))    # 1
	_verts.append(center + Vector3(hx, -hy, hz))     # 2
	_verts.append(center + Vector3(-hx, -hy, hz))    # 3
	_verts.append(center + Vector3(0, hy, -hz))      # 4 (cume -Z)
	_verts.append(center + Vector3(0, hy, hz))       # 5 (cume +Z)
	for i in 6:
		_normals.append(Vector3.ZERO)
	var tris := [
		[0, 4, 5], [0, 5, 3],      # água esquerda
		[1, 2, 5], [1, 5, 4],      # água direita
		[0, 1, 4],                 # empena -Z
		[3, 5, 2],                 # empena +Z
		[0, 3, 2], [0, 2, 1],      # fundo (fecha a caixa)
	]
	for t in tris:
		_indices.append(base + t[0])
		_indices.append(base + t[1])
		_indices.append(base + t[2])
	# Normais por face (telhado precisa de facetas nítidas).
	var tri_start := _indices.size() - 24
	for i in range(tri_start, tri_start + 24, 3):
		var ia := _indices[i]
		var ib := _indices[i + 1]
		var ic := _indices[i + 2]
		var n := (_verts[ib] - _verts[ia]).cross(_verts[ic] - _verts[ia])
		n = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP
		_normals[ia] = n
		_normals[ib] = n
		_normals[ic] = n


## Cilindro com EIXO EM X (roda de carro), gerado explicitamente.
##
## Não depende de CylinderMesh.get_mesh_arrays(): a roda é uma malha própria,
## com tampas, para garantir geometria válida no MultiMesh.
## `radius`/`half_width` em metros; centro em `center`.
func cylinder_x(radius: float, half_width: float, center: Vector3,
		segments: int = 12) -> void:
	var base := _verts.size()
	# Dois anéis (x = -w e +w) + centro de cada tampa.
	for side in [-1.0, 1.0]:
		for s in segments:
			var a := TAU * float(s) / float(segments)
			_verts.append(center + Vector3(half_width * side,
				cos(a) * radius, sin(a) * radius))
	for i in segments * 2:
		_normals.append(Vector3.ZERO)
	# Lateral.
	for s in segments:
		var s2 := (s + 1) % segments
		# anel 0 = x-, anel 1 = x+
		var a0 := base + s
		var a1 := base + s2
		var b0 := base + segments + s
		var b1 := base + segments + s2
		# Ordem anti-horária vista de FORA (cull_back): sem isso a lateral da
		# roda ficava invisível (faces descartadas por winding invertido).
		_indices.append(a0); _indices.append(b1); _indices.append(b0)
		_indices.append(a0); _indices.append(a1); _indices.append(b1)
	# Tampas (leque).
	var cap_a := _verts.size()
	_verts.append(center + Vector3(-half_width, 0, 0))
	_normals.append(Vector3(-1, 0, 0))
	for s in segments:
		var s2 := (s + 1) % segments
		_indices.append(cap_a); _indices.append(base + s); _indices.append(base + s2)
	var cap_b := _verts.size()
	_verts.append(center + Vector3(half_width, 0, 0))
	_normals.append(Vector3(1, 0, 0))
	for s in segments:
		var s2 := (s + 1) % segments
		_indices.append(cap_b); _indices.append(base + segments + s2)
		_indices.append(base + segments + s)
	# Normais da lateral (radial, no plano YZ).
	for s in segments:
		var a := TAU * float(s) / float(segments)
		var n := Vector3(0, cos(a), sin(a))
		_normals[base + s] = n
		_normals[base + segments + s] = n


## Quad (4 vértices em ordem) — usado para vidros e painéis.
func add_quad(points: PackedVector3Array) -> void:
	if points.size() < 4:
		return
	var base := _verts.size()
	for p in points:
		_verts.append(p)
	_indices.append(base)
	_indices.append(base + 1)
	_indices.append(base + 2)
	_indices.append(base)
	_indices.append(base + 2)
	_indices.append(base + 3)
	for i in 4:
		_normals.append(Vector3.ZERO)
	var n := (points[1] - points[0]).cross(points[3] - points[0])
	n = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP
	for i in range(base, base + 4):
		_normals[i] = n


## Incorpora arrays de uma malha pronta (CylinderMesh, SphereMesh...) com
## transformação opcional. Mantém o custo de autoria baixo e evita duplicar
## geração de primitivas.
func add_arrays(arrays: Array, xform: Transform3D = Transform3D.IDENTITY) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var base := _verts.size()
	for v in verts:
		_verts.append(xform * v)
	for n in norms:
		_normals.append((xform.basis * n).normalized())
	while _normals.size() < _verts.size():
		_normals.append(Vector3.UP)
	if idx.is_empty():
		for i in verts.size():
			_indices.append(base + i)
	else:
		for i in idx:
			_indices.append(base + i)


## Caixa (sapatos, mãos, detalhes).
func box(size: Vector3, center: Vector3) -> void:
	var base := _verts.size()
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var corners := [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz),
		Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz),
		Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz),
		Vector3(hx, hy, hz), Vector3(-hx, hy, hz),
	]
	for c in corners:
		_verts.append(center + c)
	# 6 faces × 2 triângulos.
	var faces := [
		[0, 1, 2, 3], [5, 4, 7, 6],   # -Z / +Z
		[4, 0, 3, 7], [1, 5, 6, 2],   # -X / +X
		[3, 2, 6, 7], [4, 5, 1, 0],   # +Y / -Y
	]
	for f in faces:
		_indices.append(base + f[0])
		_indices.append(base + f[1])
		_indices.append(base + f[2])
		_indices.append(base + f[0])
		_indices.append(base + f[2])
		_indices.append(base + f[3])
	for i in range(base, _verts.size()):
		_normals.append(Vector3.ZERO)
	_add_flat_normals(base)


## Finaliza a malha e devolve a ArrayMesh pronta para MultiMesh/MeshInstance.
func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_INDEX] = _indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


# ------------------------------------------------------------ Internos ---

func _add_smooth_normals(from_index: int) -> void:
	while _normals.size() < _verts.size():
		_normals.append(Vector3.ZERO)
	for i in range(0, _indices.size(), 3):
		var ia := _indices[i]
		if ia < from_index:
			continue
		var ib := _indices[i + 1]
		var ic := _indices[i + 2]
		var n := (_verts[ib] - _verts[ia]).cross(_verts[ic] - _verts[ia])
		_normals[ia] += n
		_normals[ib] += n
		_normals[ic] += n
	for i in range(from_index, _normals.size()):
		var n := _normals[i]
		_normals[i] = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP


func _add_flat_normals(from_index: int) -> void:
	for i in range(from_index, _normals.size(), 4):
		# Normais por face da caixa (4 vértices por face).
		if i + 2 >= _normals.size():
			break
		var n := (_verts[i + 1] - _verts[i]).cross(_verts[i + 2] - _verts[i])
		n = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP
		_normals[i] = n
		_normals[i + 1] = n
		_normals[i + 2] = n
		_normals[i + 3] = n