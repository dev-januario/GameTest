extends Node3D
## Arena de testes de movimentação (sem preocupação estética).
##
## Toda a geometria é criada por código para garantir colisões funcionais e
## manter o arquivo .tscn enxuto. Inclui piso, rampas, escadas, obstáculos
## baixo/médio/alto, paredes, teto baixo e barreira não escalável.
##
## Também expõe referências nomeadas (`get_landmark`) para os testes
## automatizados se posicionarem sem depender de coordenadas mágicas.

@export var build_on_ready: bool = true

## Marcadores nomeados para testes e teleporte de depuração.
var landmarks: Dictionary = {}

var _world_material: StandardMaterial3D
var _obstacle_material: StandardMaterial3D
var _ramp_material: StandardMaterial3D
var _fence_material: StandardMaterial3D


func _ready() -> void:
	if build_on_ready:
		build()


func build() -> void:
	for child in get_children():
		child.queue_free()
	landmarks.clear()

	_world_material = _make_material(Color(0.44, 0.47, 0.4))
	_obstacle_material = _make_material(Color(0.62, 0.5, 0.36))
	_ramp_material = _make_material(Color(0.4, 0.42, 0.5))
	_fence_material = _make_metal_material()

	_build_ground()
	_build_ramp(Vector3(-8, 0, 6), 30.0)
	# Escada principal: MUITOS degraus e pisos (treads) mais fundos que o
	# diâmetro da cápsula (0,60 m). Assim cada pé consegue apoiar num degrau
	# individual, permitindo subida E descida progressivas, degrau por degrau,
	# inclusive correndo (sem a cápsula "pontear" entre degraus).
	_build_stairs("Stairs", Vector3(4, 0, 8), 10, 0.20, 0.75)
	# Escada secundária estreita/íngreme, para estresse de detecção.
	_build_stairs("StairsNarrow", Vector3(-11, 0, -7), 6, 0.24, 0.55)
	# Calçadas/guia de alturas diferentes (desníveis baixos, subida automática).
	_build_curb("CurbLow", "curb_low", Vector3(-11.5, 0, 10), 0.15, 2.0, 2.0)
	_build_curb("CurbHigh", "curb_high", Vector3(-11.5, 0, 2), 0.28, 2.0, 2.0)
	# Calçada longa para testar subida/descida correndo sem perder velocidade.
	# Posicionada em área livre (longe do ledge/obstáculos) para não sobrepor.
	_build_curb("Sidewalk", "sidewalk", Vector3(10, 0, -9), 0.18, 2.0, 8.0)
	# Obstáculo de 0,50 m: acima do step_height, exige parkour (não sobe andando).
	_build_curb("LedgeMedium", "ledge_medium", Vector3(10, 0, 6), 0.50, 2.0, 2.0)
	# Dimensões dimensionadas para um personagem de 1,80 m:
	# baixo ~0,55 m · médio ~1,00 m · alto ~2,40 m (alto o bastante para
	# pendurar na borda com os pés fora do chão).
	_build_low_obstacle(Vector3(0, 0, -4), 0.55)
	_build_medium_obstacle(Vector3(3, 0, -4), 1.00)
	_build_high_obstacle(Vector3(6, 0, -4), 2.70)
	_build_unscalable_wall(Vector3(-3, 0, -4))
	_build_low_ceiling(Vector3(-6, 0, -2))
	_build_walls()


func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "ArenaGround"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	plane.material = _world_material
	mesh.mesh = plane
	body.add_child(mesh)


func _build_ramp(pos: Vector3, angle_deg: float) -> void:
	# Rampa inclinada com a extremidade baixa apoiada no chão.
	var body := StaticBody3D.new()
	body.name = "Ramp"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var length := 6.0
	var thickness := 0.3
	var th := deg_to_rad(angle_deg)
	var center_y := sin(th) * length * 0.5
	body.position = Vector3(pos.x, center_y, pos.z)

	var box := BoxShape3D.new()
	box.size = Vector3(3, thickness, length)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.rotation.x = th
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var boxmesh := BoxMesh.new()
	boxmesh.size = Vector3(3, thickness, length)
	boxmesh.material = _ramp_material
	mesh.mesh = boxmesh
	mesh.rotation.x = th
	body.add_child(mesh)

	var run := cos(th) * length * 0.5
	landmarks["ramp_base"] = Vector3(pos.x, 0.1, pos.z + run + 1.2)
	landmarks["ramp_top"] = Vector3(pos.x, sin(th) * length + 0.5, pos.z - run - 0.8)


func _build_stairs(node_name: String, pos: Vector3, steps: int, rise: float, run: float) -> void:
	var parent := Node3D.new()
	parent.name = node_name
	parent.position = pos
	add_child(parent)
	for i in steps:
		var body := StaticBody3D.new()
		body.name = "Step%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		# Cada degrau é um bloco sólido cujo TOPO está em rise*(i+1) e que
		# ocupa apenas a sua própria profundidade (run). Assim o desnível entre
		# degraus é exatamente `rise` (dentro do step_height), e a face frontal
		# de cada degrau é vertical — condição da subida automática.
		var height := rise * (i + 1)
		body.position = Vector3(0, height * 0.5, -run * i)
		parent.add_child(body)

		var box := BoxShape3D.new()
		box.size = Vector3(3, height, run)
		var shape := CollisionShape3D.new()
		shape.shape = box
		body.add_child(shape)

		var mesh := MeshInstance3D.new()
		var boxmesh := BoxMesh.new()
		boxmesh.size = Vector3(3, height, run)
		boxmesh.material = _world_material
		mesh.mesh = boxmesh
		body.add_child(mesh)

	# Patamar no topo: superfície plana na altura do último degrau para o
	# personagem terminar a subida apoiado (e poder descer de volta).
	var top_y := rise * steps
	var landing_depth := 3.0
	var landing := StaticBody3D.new()
	landing.name = "StairsLanding"
	landing.collision_layer = 1
	landing.collision_mask = 0
	landing.position = Vector3(0, top_y * 0.5, -run * (steps - 1) - landing_depth * 0.5)
	parent.add_child(landing)
	var lbox := BoxShape3D.new()
	lbox.size = Vector3(3, top_y, landing_depth)
	var lshape := CollisionShape3D.new()
	lshape.shape = lbox
	landing.add_child(lshape)
	var lmesh := MeshInstance3D.new()
	var lboxmesh := BoxMesh.new()
	lboxmesh.size = Vector3(3, top_y, landing_depth)
	lboxmesh.material = _world_material
	lmesh.mesh = lboxmesh
	landing.add_child(lmesh)

	landmarks["stairs_base"] = pos + Vector3(0, 0.1, 1.8)
	landmarks["stairs_top"] = pos + Vector3(0, top_y + 0.1, -run * steps - 1.0)
	# Chaves específicas por escada (a primeira usa as chaves genéricas acima
	# por compatibilidade com os testes existentes).
	var prefix := "stairs" if node_name == "Stairs" else node_name.to_snake_case()
	landmarks[prefix + "_base"] = pos + Vector3(0, 0.1, 1.8)
	landmarks[prefix + "_top"] = pos + Vector3(0, top_y + 0.1, -run * steps - 1.0)


## Calçada/guia elevada: um bloco com face vertical e topo caminhável.
func _build_curb(node_name: String, key: String, pos: Vector3, height: float, width: float, depth: float) -> void:
	_box_body(node_name, pos + Vector3(0, height * 0.5, 0), Vector3(width, height, depth), _world_material)
	landmarks[key] = pos + Vector3(0, height, 0)
	# Ponto de aproximação no chão, de frente para a face (+Z).
	landmarks[key + "_front"] = pos + Vector3(0, 0.1, depth * 0.5 + 1.2)


func _build_low_obstacle(pos: Vector3, height: float) -> void:
	var body := _box_body("LowObstacle", pos + Vector3(0, height * 0.5, 0), Vector3(3.0, height, 0.6), _obstacle_material)
	landmarks["low_obstacle"] = pos
	landmarks["low_obstacle_front"] = pos + Vector3(0, 0.1, 1.05)


func _build_medium_obstacle(pos: Vector3, height: float) -> void:
	_box_body("MediumObstacle", pos + Vector3(0, height * 0.5, 0), Vector3(3.0, height, 0.7), _obstacle_material)
	landmarks["medium_obstacle"] = pos
	landmarks["medium_obstacle_front"] = pos + Vector3(0, 0.1, 1.10)


func _build_high_obstacle(pos: Vector3, height: float) -> void:
	# CERCA METÁLICA alta (grade vertical estreita). A colisão é um volume fino
	# e sólido (para o personagem não atravessar e para a detecção ler a face e
	# a borda superior onde se agarra); o visual é uma grade de barras.
	var thickness := 0.12
	var width := 3.0
	var body := _box_body("HighObstacle", pos + Vector3(0, height * 0.5, 0), Vector3(width, height, thickness), _fence_material)
	# Remove a mesh única do volume e desenha a grade por cima.
	for child in body.get_children():
		if child is MeshInstance3D:
			child.queue_free()

	# Trilhos horizontais (topo e base) e postes verticais.
	_fence_bar(body, Vector3(0, height * 0.5 - 0.03, 0), Vector3(width, 0.08, thickness * 1.4))  # topo
	_fence_bar(body, Vector3(0, -height * 0.5 + 0.06, 0), Vector3(width, 0.10, thickness * 1.4))  # base
	_fence_bar(body, Vector3(0, height * 0.5 - 0.55, 0), Vector3(width, 0.05, thickness * 1.2))    # trilho médio
	# Barras verticais (grade).
	var bars := 11
	for i in bars:
		var bx := -width * 0.5 + width * float(i) / float(bars - 1)
		_fence_bar(body, Vector3(bx, 0.0, 0), Vector3(0.045, height - 0.06, thickness * 0.7))
	# Postes grossos nas pontas.
	_fence_bar(body, Vector3(-width * 0.5, 0.0, 0), Vector3(0.09, height, thickness * 1.5))
	_fence_bar(body, Vector3(width * 0.5, 0.0, 0), Vector3(0.09, height, thickness * 1.5))

	landmarks["high_obstacle"] = pos
	landmarks["high_obstacle_front"] = pos + Vector3(0, 0.1, 0.75)


## Barra de grade (mesh apenas visual; a colisão é do volume do corpo).
func _fence_bar(parent: Node3D, local_pos: Vector3, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _fence_material
	mi.mesh = box
	mi.position = local_pos
	parent.add_child(mi)


func _build_unscalable_wall(pos: Vector3) -> void:
	var height := 3.2
	_box_body("UnscalableWall", pos + Vector3(0, height * 0.5, 0), Vector3(3.0, height, 0.8), _obstacle_material)
	landmarks["unscalable_wall"] = pos
	landmarks["unscalable_wall_front"] = pos + Vector3(0, 0.1, 1.2)


func _build_low_ceiling(pos: Vector3) -> void:
	# Teto a 1.45 m do chão: cabe agachado (cápsula 1,15 m), não em pé (1,80 m).
	var ceiling_height := 1.45
	_box_body("LowCeiling", pos + Vector3(0, ceiling_height + 0.15, 0), Vector3(4.0, 0.3, 4.0), _world_material)
	# Pilares para sustentar visualmente.
	_box_body("LowCeilingPillarL", pos + Vector3(-1.8, ceiling_height * 0.5, 0), Vector3(0.3, ceiling_height, 0.3), _world_material)
	_box_body("LowCeilingPillarR", pos + Vector3(1.8, ceiling_height * 0.5, 0), Vector3(0.3, ceiling_height, 0.3), _world_material)
	landmarks["low_ceiling"] = pos
	landmarks["low_ceiling_front"] = pos + Vector3(0, 0.1, 2.6)


func _build_walls() -> void:
	# Quatro paredes delimitando a arena (não escaláveis).
	_box_body("WallN", Vector3(0, 1.5, -14), Vector3(30, 3, 0.6), _obstacle_material)
	_box_body("WallS", Vector3(0, 1.5, 14), Vector3(30, 3, 0.6), _obstacle_material)
	_box_body("WallE", Vector3(14, 1.5, 0), Vector3(0.6, 3, 30), _obstacle_material)
	_box_body("WallW", Vector3(-14, 1.5, 0), Vector3(0.6, 3, 30), _obstacle_material)


func _box_body(node_name: String, pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	add_child(body)

	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var boxmesh := BoxMesh.new()
	boxmesh.size = size
	boxmesh.material = mat
	mesh.mesh = boxmesh
	body.add_child(mesh)
	return body


func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	return mat


func _make_metal_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.57, 0.6)
	mat.metallic = 0.75
	mat.roughness = 0.45
	return mat


## Retorna a posição de um marcador (Vector3.ZERO se não existir).
func get_landmark(marker: String) -> Vector3:
	return landmarks.get(marker, Vector3.ZERO)


## Lista de marcadores disponíveis (útil para debug).
func landmark_names() -> Array:
	return landmarks.keys()