extends Node3D
class_name CityWorld
## Raiz do mundo urbano.
##
## Gera os dados da cidade uma única vez, monta o streaming e expõe o grafo
## viário e o registro de POIs para o minimapa e o GPS. Preserva a API que o
## resto do projeto espera de um "mundo": ambiente, luz e chão com colisão.

signal city_ready(data: CityMapData)

signal generation_progress(value: float, status: String)

@export var config: CityConfig
## Escala de tempo central (2 s reais = 1 min de jogo). Se vazio, usa o
## recurso padrão ou `TimeConfig.default()`.
@export var time_config: TimeConfig
@export var generate_on_ready: bool = true

var data: CityMapData
var road_graph: RoadGraph
var poi_registry: PoiRegistry
var region_manager: RegionManager
var traffic: TrafficSystem
var pedestrians: PedestrianSystem
var day_night: DayNightCycle
var street_furniture: StreetFurniture
var terrain: TerrainFeatures

var _occluder: OccluderInstance3D


func _ready() -> void:
	if generate_on_ready:
		generate()


func generate() -> void:
	if config == null:
		config = CityConfig.default()

	# Progresso real por etapa (a tela de carregamento consome isto).
	_report(0.05, "Gerando malha viária…")
	await get_tree().process_frame

	var data_local := CityMapData.new()
	data_local.city_name = config.city_name
	data_local.city_seed = config.seed_value
	data_local.extent_x = config.extent_x
	data_local.extent_z = config.extent_z
	data_local.chunk_size = config.chunk_size

	_report(0.15, "Esculpindo litoral e rio…")
	await get_tree().process_frame
	WaterBuilder.new().build(config, data_local)

	_report(0.22, "Modelando a ilha…")
	await get_tree().process_frame
	IslandBuilder.build(config, data_local)
	IslandBuilder.clip_river_to_island(data_local)

	_report(0.28, "Esculpindo o relevo…")
	await get_tree().process_frame
	data_local.terrain = TerrainHeightfield.build(config, data_local)

	_report(0.35, "Abrindo avenidas e ruas…")
	await get_tree().process_frame
	RoadNetworkBuilder.new().build(config, data_local)

	_report(0.55, "Zoneando bairros…")
	await get_tree().process_frame
	DistrictPlanner.new().plan(config, data_local)

	_report(0.72, "Erguendo construções…")
	await get_tree().process_frame
	BuildingGenerator.new().build(config, data_local)

	_report(0.86, "Instalando estabelecimentos…")
	await get_tree().process_frame
	PoiPlacer.new().place(config, data_local)
	CityGenerator._relocate_spawn_to_urban_core(data_local)

	_report(0.94, "Calculando rotas…")
	await get_tree().process_frame
	data = data_local
	road_graph = RoadGraph.new()
	road_graph.build(data)

	poi_registry = PoiRegistry.new()
	poi_registry.build(data)

	# Índices espaciais: com 25 km² e centenas de chunks, cada chunk precisa
	# consultar só os prédios/quadras/POIs da sua célula, não a cidade inteira.
	data.build_spatial_index()

	region_manager = RegionManager.new()
	region_manager.name = "RegionManager"
	add_child(region_manager)
	region_manager.setup(data, config)

	_build_ground()
	_build_boundaries()
	_build_occluders()
	_build_ambient_life()

	# O jogador consulta a profundidade da água (natação) e nasce no ponto
	# calculado pelo gerador — a cena não deve fixar coordenadas.
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_method("set_water_source"):
			player.call("set_water_source", data)
		if player is Node3D:
			(player as Node3D).global_position = data.spawn_point + Vector3(0, 0.6, 0)

	_report(1.0, "Pronto")
	city_ready.emit(data)


func _report(value: float, status: String) -> void:
	generation_progress.emit(value, status)


## Chão de terra firme. A colisão cobre SOMENTE a terra: se cobrisse o mapa
## inteiro, o jogador andaria sobre o mar e sobre o rio. A água tem leito
## próprio (mais baixo), gerado por chunk.
func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	add_child(ground)

	# Com a ilha, o chão segue o contorno irregular (não pode ser um retângulo:
	# o jogador andaria sobre o mar). Monta faixas horizontais de terra a partir
	# da grade da ilha, descontando o rio, e gera colisão + malha por faixa.
	if not data.island.is_empty():
		_build_island_ground(ground)
		return

	var land := WaterBuilder.new().land_rect(data)
	_build_ground_collision(ground, land)

	# Malha do chão apenas em terra firme (a água tem superfície própria).
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = land.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.42, 0.28)
	mat.roughness = 0.98
	mat.albedo_texture = TextureFactory.grass()
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	plane.material = mat
	mesh.mesh = plane
	mesh.position = Vector3(land.get_center().x, 0.01, land.get_center().y)
	mesh.name = "GroundMesh"
	add_child(mesh)


## Chão da ilha: percorre a grade, funde células de terra em faixas por linha
## (descontando o rio) e cria colisão + malha única (ArrayMesh).
##
## PROMPT 04: a malha e a colisão agora SEGUEM O RELEVO. Cada célula vira dois
## triângulos com a altitude do heightfield nas quinas, então o chão sobe e
## desce como o terreno — sem isso, ruas e prédios "flutuariam".
func _build_island_ground(ground: StaticBody3D) -> void:
	var island: Dictionary = data.island
	var origin: Vector2 = island.get("grid_origin", Vector2.ZERO)
	var cell: float = float(island.get("grid_cell", 12.5))
	var gw: int = int(island.get("grid_w", 0))
	var gh: int = int(island.get("grid_h", 0))
	var grid: PackedByteArray = island["grid"]
	if gw <= 0 or gh <= 0:
		return

	# Terreno: grama/terra com granulação procedural (antes era cor chapada).
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.42, 0.28)
	mat.roughness = 0.98
	mat.albedo_texture = TextureFactory.grass()
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var hf: TerrainHeightfield = data.terrain

	# Malha e colisão vêm dos MESMOS triângulos, com a altitude exata do
	# heightfield nas quinas. Assim calçada, meio-fio e pista assentam no chão
	# sem flutuar nem afundar. Células de água (mar/rio) são puladas: a água
	# tem leito próprio (mais baixo), gerado por chunk.
	for cz in gh:
		var base := cz * gw
		for cxi in gw:
			if grid[base + cxi] == 0:
				continue
			var x0 := origin.x + cxi * cell
			var x1 := x0 + cell
			var z0 := origin.y + cz * cell
			var z1 := z0 + cell
			var center := Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)
			if data.is_water(center):
				continue
			var p00 := Vector2(x0, z0)
			var p10 := Vector2(x1, z0)
			var p11 := Vector2(x1, z1)
			var p01 := Vector2(x0, z1)
			var y00 := hf.height_at(p00) if hf != null else 0.0
			var y10 := hf.height_at(p10) if hf != null else 0.0
			var y11 := hf.height_at(p11) if hf != null else 0.0
			var y01 := hf.height_at(p01) if hf != null else 0.0
			var vi := verts.size()
			verts.append(Vector3(p00.x, y00, p00.y))
			verts.append(Vector3(p10.x, y10, p10.y))
			verts.append(Vector3(p11.x, y11, p11.y))
			verts.append(Vector3(p01.x, y01, p01.y))
			# Normais suaves aproximadas (média dos gradientes das quinas).
			var n00 := hf.normal_at(p00) if hf != null else Vector3.UP
			var n10 := hf.normal_at(p10) if hf != null else Vector3.UP
			var n11 := hf.normal_at(p11) if hf != null else Vector3.UP
			var n01 := hf.normal_at(p01) if hf != null else Vector3.UP
			normals.append(n00)
			normals.append(n10)
			normals.append(n11)
			normals.append(n01)
			indices.append(vi)
			indices.append(vi + 1)
			indices.append(vi + 2)
			indices.append(vi)
			indices.append(vi + 2)
			indices.append(vi + 3)

	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, mat)
	var mesh := MeshInstance3D.new()
	mesh.name = "GroundMesh"
	mesh.mesh = am
	add_child(mesh)

	# Colisão: trimesh côncavo dos MESMOS triângulos (exato, sem degraus).
	var faces := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		faces.append(verts[indices[i]])
		faces.append(verts[indices[i + 1]])
		faces.append(verts[indices[i + 2]])
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var tri := ConcavePolygonShape3D.new()
	tri.set_faces(faces)
	shape.shape = tri
	ground.add_child(shape)


## Divide uma faixa [x0,x1] (numa linha z) removendo os trechos de rio.
## Devolve pares Vector2(início, fim) em X.
##
## As bordas do chão AVANÇAM ~1,5 m sobre o leito do rio (BANK_OVERLAP): a
## grade de terra e a de água são amostradas em resoluções diferentes, então
## sem essa sobreposição sobrava uma fresta sem colisão na margem e o jogador
## ficava preso ao tentar subir do leito para a rua. O rio (60 m) continua
## fundo no centro; só a margem ganha um degrau sólido.
func _split_run_around_river(x0: float, x1: float, z: float) -> Array[Vector2]:
	const BANK_OVERLAP := 1.5
	var out: Array[Vector2] = []
	if data.river.is_empty() or not bool(data.river.get("enabled", false)):
		out.append(Vector2(x0, x1))
		return out
	var cut: Array[Vector2] = []
	for water in data.river.get("water_rects", []):
		var r: Rect2 = water
		if z >= r.position.y - 0.5 and z <= r.end.y + 0.5:
			cut.append(Vector2(r.position.x, r.end.x))
	cut.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var cursor := x0
	for c in cut:
		if c.x > cursor + 0.5:
			out.append(Vector2(cursor, minf(c.x + BANK_OVERLAP, x1)))
		cursor = maxf(cursor, c.y - BANK_OVERLAP)
	if x1 > cursor + 0.5:
		out.append(Vector2(cursor, x1))
	return out


## Colisão do chão em terra firme, EXCLUINDO o leito do rio.
##
## O rio corta a terra: um único bloco de colisão faria o jogador andar sobre
## a água. Como os trechos do rio já vêm como retângulos contíguos ao longo de
## Z, o chão é montado como pares de blocos (esquerda/direita do rio) por
## trecho, mais um bloco cheio nas faixas sem rio.
func _build_ground_collision(ground: StaticBody3D, land: Rect2) -> void:
	var river_rects: Array = []
	if not data.river.is_empty() and bool(data.river.get("enabled", false)):
		river_rects = data.river.get("water_rects", [])

	if river_rects.is_empty():
		_add_ground_box(ground, land)
		return

	# Ordena os trechos do rio por Z e monta o chão dos dois lados.
	var sorted := river_rects.duplicate()
	sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.y < b.position.y)

	var cursor := land.position.y
	for i in sorted.size():
		var r: Rect2 = sorted[i]
		var band_top: float = maxf(land.position.y, r.position.y)
		var band_bottom: float = minf(land.end.y, r.end.y)
		# Faixa de terra antes do rio (se houver).
		if band_top > cursor + 0.5:
			_add_ground_box(ground, Rect2(
				Vector2(land.position.x, cursor),
				Vector2(land.size.x, band_top - cursor)))
		if band_bottom <= band_top:
			continue
		# Esquerda do rio.
		var left_w := r.position.x - land.position.x
		if left_w > 0.5:
			_add_ground_box(ground, Rect2(
				Vector2(land.position.x, band_top),
				Vector2(left_w, band_bottom - band_top)))
		# Direita do rio.
		var right_x := r.end.x
		var right_w := land.end.x - right_x
		if right_w > 0.5:
			_add_ground_box(ground, Rect2(
				Vector2(right_x, band_top),
				Vector2(right_w, band_bottom - band_top)))
		cursor = maxf(cursor, band_bottom)

	# Faixa final depois do último trecho do rio.
	if land.end.y > cursor + 0.5:
		_add_ground_box(ground, Rect2(
			Vector2(land.position.x, cursor),
			Vector2(land.size.x, land.end.y - cursor)))


func _add_ground_box(ground: StaticBody3D, rect: Rect2, top_y: float = 0.0) -> void:
	if rect.size.x <= 0.1 or rect.size.y <= 0.1:
		return
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(rect.size.x, 1.0, rect.size.y)
	shape.shape = box
	shape.position = Vector3(rect.get_center().x, top_y - 0.5, rect.get_center().y)
	ground.add_child(shape)


## Barreiras físicas invisíveis nas QUATRO bordas do mapa.
##
## A cidade tem 5 km de lado; sem contenção o jogador atravessaria a borda e
## cairia no vazio. Cada lado recebe um muro alto e espesso, alinhado com o
## limite jogável (a borda da área de terra, não o fim do mar — o mar já tem
## sua própria parede). Não têm geometria visível: a contenção é física, e o
## cenário (serra, orla, terreno) continua sendo o limite visual.
func _build_boundaries() -> void:
	var bounds := data.bounds()
	var h: float = maxf(40.0, config.boundary_height if config != null else 120.0)
	var t := 4.0
	var body := StaticBody3D.new()
	body.name = "WorldBoundaries"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var w := bounds.size.x
	var d := bounds.size.y
	# Norte (-Z) e Sul (+Z).
	_add_boundary_box(body, Vector3(bounds.get_center().x, h * 0.5, bounds.position.y - t * 0.5),
		Vector3(w + t * 2.0, h, t))
	_add_boundary_box(body, Vector3(bounds.get_center().x, h * 0.5, bounds.end.y + t * 0.5),
		Vector3(w + t * 2.0, h, t))
	# Oeste (-X) e Leste (+X).
	_add_boundary_box(body, Vector3(bounds.position.x - t * 0.5, h * 0.5, bounds.get_center().y),
		Vector3(t, h, d + t * 2.0))
	_add_boundary_box(body, Vector3(bounds.end.x + t * 0.5, h * 0.5, bounds.get_center().y),
		Vector3(t, h, d + t * 2.0))


func _add_boundary_box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)


## Occluders estáticos do miolo urbano, criados UMA vez e nunca movidos.
## No renderer Compatibility o debug de oclusão não é exibido, mas o
## OccluderInstance3D é honrado pelo engine; o ganho principal continua sendo
## o streaming + HLOD.
func _build_occluders() -> void:
	_occluder = OccluderInstance3D.new()
	_occluder.name = "CityOccluders"
	add_child(_occluder)
	var boxes := BoxOccluder3D.new()
	var points := PackedVector3Array()
	# Uma caixa por prédio alto perto do centro (as torres que mais ocluem).
	var center := data.bounds().get_center()
	var count := 0
	for b in data.buildings:
		if float(b["height"]) < 18.0:
			continue
		var r: Rect2 = b["rect"]
		if r.get_center().distance_to(center) > 400.0:
			continue
		_add_box_triangles(points, r, float(b["height"]))
		count += 1
		if count >= 120:
			break
	if points.is_empty():
		return
	var array_occ := ArrayOccluder3D.new()
	array_occ.set_vertices(points)
	_occluder.occluder = array_occ


func _add_box_triangles(points: PackedVector3Array, rect: Rect2, height: float) -> void:
	var x0 := rect.position.x
	var z0 := rect.position.y
	var x1 := rect.end.x
	var z1 := rect.end.y
	var y0 := 0.0
	var y1 := height
	var v := [
		Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
		Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
	]
	# Faces: baixo, topo, e as quatro laterais (12 triângulos).
	var faces := [
		[0, 2, 1], [0, 3, 2],
		[4, 5, 6], [4, 6, 7],
		[0, 1, 5], [0, 5, 4],
		[1, 2, 6], [1, 6, 5],
		[2, 3, 7], [2, 7, 6],
		[3, 0, 4], [3, 4, 7],
	]
	for f in faces:
		points.append(v[f[0]])
		points.append(v[f[1]])
		points.append(v[f[2]])


## Tráfego, pedestres e ciclo dia/noite (ambientação viva).
func _build_ambient_life() -> void:
	traffic = TrafficSystem.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(data, region_manager.kit)

	pedestrians = PedestrianSystem.new()
	pedestrians.name = "Pedestrians"
	add_child(pedestrians)
	pedestrians.setup(data, region_manager.kit)

	# Mobiliário urbano e relevo são gerados POR CHUNK (dentro do streaming),
	# não de uma vez para os 10x8 km. Antes, 48 mil instâncias eram criadas na
	# inicialização inteira; agora cada chunk carrega só o seu quarteirão.

	day_night = DayNightCycle.new()
	day_night.name = "DayNight"
	if time_config == null:
		time_config = load("res://resources/time_config.tres") as TimeConfig
	if time_config != null:
		day_night.config = time_config
	add_child(day_night)
	# O Sol e o WorldEnvironment são IRMÃOS do CityWorld: resolvemos pelo pai
	# e injetamos as referências (mais robusto que NodePath relativo).
	var sun := get_node_or_null("../Sun") as DirectionalLight3D
	var we := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	day_night.bind(sun, we.environment if we != null else null)


## Recuperação de segurança: se o jogador cair abaixo do mundo (teleporte
## para o mar profundo, erro de física, geometria ausente), ele é devolvido
## ao spawn em vez de cair para sempre.
const KILL_PLANE_Y: float = -60.0

var _recovery_timer: float = 0.0


func _physics_process(delta: float) -> void:
	if data == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	if player.global_position.y < KILL_PLANE_Y:
		_recover_player(player)
		return
	# Com natação implementada, água funda não é mais um caso de resgate:
	# o jogador nada. A recuperação fica apenas para queda real no vazio.
	# Recuperação por tempo: se ficar muito tempo fora da área jogável.
	_recovery_timer += delta
	if _recovery_timer > 2.0:
		_recovery_timer = 0.0
		var b := data.bounds()
		var p := Vector2(player.global_position.x, player.global_position.z)
		if not b.grow(200.0).has_point(p):
			_recover_player(player)


func _recover_player(player: Node3D) -> void:
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	player.global_position = spawn_point() + Vector3(0.0, 1.0, 0.0)
	if player.has_method("reset_movement_state"):
		player.reset_movement_state()
	print("[CityWorld] jogador recuperado (fora dos limites) para o spawn")


## Ponto de nascimento do jogador (calculado pelo gerador).
func spawn_point() -> Vector3:
	return data.spawn_point if data != null else Vector3(0, 0.2, 0)


func active_chunk_count() -> int:
	return region_manager.active_count() if region_manager != null else 0


func vehicle_count() -> int:
	return traffic.vehicle_count() if traffic != null else 0


func pedestrian_count() -> int:
	return pedestrians.pedestrian_count() if pedestrians != null else 0


func time_of_day_label() -> String:
	if day_night == null:
		return ""
	return "%s · %s" % [day_night.clock_text(), day_night.phase_name()]
