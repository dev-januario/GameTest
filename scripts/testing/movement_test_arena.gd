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

	_build_ground()
	_build_ramp(Vector3(-8, 0, 6), 30.0)
	_build_stairs(Vector3(4, 0, 8), 6, 0.22, 0.34)
	_build_low_obstacle(Vector3(0, 0, -4), 0.55)
	_build_medium_obstacle(Vector3(3, 0, -4), 0.95)
	_build_high_obstacle(Vector3(6, 0, -4), 1.6)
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


func _build_stairs(pos: Vector3, steps: int, rise: float, run: float) -> void:
	var parent := Node3D.new()
	parent.name = "Stairs"
	parent.position = pos
	add_child(parent)
	for i in steps:
		var body := StaticBody3D.new()
		body.name = "Step%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(0, rise * (i + 0.5), -run * i)
		parent.add_child(body)

		var box := BoxShape3D.new()
		box.size = Vector3(3, rise * (i + 1), run)
		var shape := CollisionShape3D.new()
		shape.shape = box
		body.add_child(shape)

		var mesh := MeshInstance3D.new()
		var boxmesh := BoxMesh.new()
		boxmesh.size = Vector3(3, rise * (i + 1), run)
		boxmesh.material = _world_material
		mesh.mesh = boxmesh
		body.add_child(mesh)
	landmarks["stairs_base"] = pos + Vector3(0, 0.1, 1.8)
	landmarks["stairs_top"] = pos + Vector3(0, rise * steps + 0.6, -run * steps - 1.0)


func _build_low_obstacle(pos: Vector3, height: float) -> void:
	var body := _box_body("LowObstacle", pos + Vector3(0, height * 0.5, 0), Vector3(2.4, height, 0.5), _obstacle_material)
	landmarks["low_obstacle"] = pos
	landmarks["low_obstacle_front"] = pos + Vector3(0, 0.1, 0.95)


func _build_medium_obstacle(pos: Vector3, height: float) -> void:
	_box_body("MediumObstacle", pos + Vector3(0, height * 0.5, 0), Vector3(2.4, height, 0.6), _obstacle_material)
	landmarks["medium_obstacle"] = pos
	landmarks["medium_obstacle_front"] = pos + Vector3(0, 0.1, 1.0)


func _build_high_obstacle(pos: Vector3, height: float) -> void:
	_box_body("HighObstacle", pos + Vector3(0, height * 0.5, 0), Vector3(2.4, height, 0.7), _obstacle_material)
	landmarks["high_obstacle"] = pos
	landmarks["high_obstacle_front"] = pos + Vector3(0, 0.1, 1.05)


func _build_unscalable_wall(pos: Vector3) -> void:
	var height := 3.2
	_box_body("UnscalableWall", pos + Vector3(0, height * 0.5, 0), Vector3(3.0, height, 0.8), _obstacle_material)
	landmarks["unscalable_wall"] = pos
	landmarks["unscalable_wall_front"] = pos + Vector3(0, 0.1, 1.1)


func _build_low_ceiling(pos: Vector3) -> void:
	# Teto a 1.35 m do chão: dá para andar agachado, não em pé.
	var ceiling_height := 1.35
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


## Retorna a posição de um marcador (Vector3.ZERO se não existir).
func get_landmark(marker: String) -> Vector3:
	return landmarks.get(marker, Vector3.ZERO)


## Lista de marcadores disponíveis (útil para debug).
func landmark_names() -> Array:
	return landmarks.keys()