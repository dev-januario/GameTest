extends SceneTree
## Sondagens pontuais de defeitos (execução rápida, sem sessão longa).

func _initialize() -> void:
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	var city := main.get_node("World/CityWorld") as CityWorld
	var player := main.get_node("Player") as CharacterBody3D

	print("== Sondagens ==")
	await _probe_walk_on_water(city, player)
	await _probe_beach_slope(city, player)
	await _probe_sea_wall(city, player)
	await _probe_river_collision(city, player)
	await _probe_gps_cross_river(city, player)
	await _probe_minimap_water(city)
	await _probe_poi_markers(city)
	quit(0)


func _probe_walk_on_water(city: CityWorld, player: CharacterBody3D) -> void:
	# Coloca o jogador no meio do mar e tenta andar.
	var sea: Rect2 = city.data.coast["sea_rect"]
	var p := sea.get_center() + Vector2(0, 0)
	player.global_position = Vector3(p.x, 3.0, p.y)
	player.velocity = Vector3.ZERO
	for i in 90:
		await physics_frame
	var on_floor := player.is_on_floor()
	var y := player.global_position.y
	# Afundado no leito (y < -1) é comportamento correto de "vadeando";
	# ficar em y >= -0.5 significa andar sobre a superfície da água.
	var standing_on_water := on_floor and y > -0.5
	print("[ÁGUA] Jogador no mar: y=%.2f on_floor=%s · andando_sobre_a_agua=%s"
		% [y, on_floor, standing_on_water])
	if standing_on_water:
		print("  [BUG] O jogador anda sobre a superfície do mar")

	# Tenta atravessar o mar andando.
	var before := player.global_position
	Input.action_press("move_forward")
	for i in 120:
		await physics_frame
	Input.action_release("move_forward")
	var moved := player.global_position.distance_to(before)
	print("[ÁGUA] Deslocamento andando sobre o mar: %.1f m" % moved)


func _probe_beach_slope(city: CityWorld, player: CharacterBody3D) -> void:
	# Anda da areia em direção ao mar para ver se entra na água.
	var beach: Rect2 = city.data.coast["beach_rect"]
	var start := Vector3(beach.position.x + 20.0, 2.0, beach.get_center().y)
	player.global_position = start
	player.velocity = Vector3.ZERO
	for i in 60:
		await physics_frame
	# Orienta para leste (mar).
	_aim(player, Vector3(1, 0, 0))
	Input.action_press("move_forward")
	for i in 300:
		await physics_frame
	Input.action_release("move_forward")
	var end := player.global_position
	var in_sea := city.data.is_water(Vector2(end.x, end.z))
	print("[PRAIA] Após andar 5 s para o mar: x=%.1f (mar começa em %.1f) dentro_do_mar=%s"
		% [end.x, beach.end.x, in_sea])
	if in_sea and player.is_on_floor():
		print("  [BUG] Caminhou para dentro do mar e continua em pé")


func _probe_sea_wall(city: CityWorld, player: CharacterBody3D) -> void:
	# Confirma que o limite do fim do mar bloqueia.
	var wall: Rect2 = city.data.coast["wall_rect"]
	player.global_position = Vector3(wall.position.x - 40.0, 2.0, wall.get_center().y)
	player.velocity = Vector3.ZERO
	for i in 60:
		await physics_frame
	_aim(player, Vector3(1, 0, 0))
	Input.action_press("move_forward")
	for i in 400:
		await physics_frame
	Input.action_release("move_forward")
	var x := player.global_position.x
	var limit := wall.position.x + wall.size.x
	print("[LIMITE] x final=%.1f · limite=%.1f · bloqueado=%s" % [x, limit, x < limit + 1.0])
	if x > limit + 1.0:
		print("  [BUG] Atravessou o limite do mar")


func _probe_river_collision(city: CityWorld, player: CharacterBody3D) -> void:
	# Coloca o jogador no leito do rio (fora de ponte).
	var rects: Array = city.data.river.get("water_rects", [])
	if rects.is_empty():
		return
	var mid: Rect2 = rects[rects.size() / 2]
	var p := mid.get_center()
	player.global_position = Vector3(p.x, 5.0, p.y)
	player.velocity = Vector3.ZERO
	for i in 120:
		await physics_frame
	var y := player.global_position.y
	print("[RIO] Jogador no leito do rio: y=%.2f on_floor=%s" % [y, player.is_on_floor()])
	# Água na cintura é o esperado; só é bug andar na superfície (y ~ 0).
	if player.is_on_floor() and y > -0.1:
		print("  [BUG] Fica em pé sobre a superfície do rio (não afunda)")
	# Consegue sair da água? (não pode ficar preso no leito)
	# O rio tem ~110 m: anda até 60 s e acompanha a subida.
	_aim(player, Vector3(-1, 0, 0))
	Input.action_press("move_forward")
	var start_x := player.global_position.x
	for i in 3600:
		await physics_frame
		if i % 600 == 0:
			print("  [RIO] t=%.0fs x=%.1f y=%.2f" % [
				float(i) / 60.0, player.global_position.x, player.global_position.y])
		if player.global_position.y > -0.05:
			break
	Input.action_release("move_forward")
	print("  [RIO] percorrido %.1f m" % absf(player.global_position.x - start_x))
	var out_y := player.global_position.y
	print("[RIO] Ao tentar sair do rio: y=%.2f (saiu=%s)" % [out_y, out_y > -0.1])
	if out_y < -0.1:
		print("  [BUG] Ficou preso no leito do rio, sem conseguir sair")


func _probe_gps_cross_river(city: CityWorld, player: CharacterBody3D) -> void:
	var router := GpsRouter.new()
	router.setup(city.road_graph)
	var reg := city.poi_registry
	# POI de um lado e outro do rio.
	var river_x := 0.0
	if not city.data.river.is_empty():
		var line: Array = city.data.river.get("centerline", [])
		if line.size() > 0:
			river_x = (line[0] as Vector2).x
	var left_poi: Dictionary = {}
	var right_poi: Dictionary = {}
	for poi in reg.all():
		var p: Vector3 = poi["pos"]
		if p.x < river_x - 400.0 and left_poi.is_empty():
			left_poi = poi
		elif p.x > river_x + 400.0 and right_poi.is_empty():
			right_poi = poi
	if left_poi.is_empty() or right_poi.is_empty():
		return
	var r := router.set_destination(left_poi["pos"], right_poi)
	var points: PackedVector2Array = r.get("points", PackedVector2Array())
	# Verifica se algum segmento da rota cruza o leito do rio fora de ponte.
	var wet := 0
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var steps := maxi(2, int(a.distance_to(b) / 15.0))
		for s in steps + 1:
			var q := a.lerp(b, float(s) / float(steps))
			if city.data.is_water(q):
				wet += 1
	print("[GPS] Rota cruzando o rio: %d amostras sobre a água de %d pontos" % [wet, points.size()])
	if wet > 0:
		print("  [BUG] A rota do GPS atravessa a água (segmento reto fora da malha viária)")


func _probe_minimap_water(city: CityWorld) -> void:
	# A maquete do minimapa precisa conter a água e a praia.
	var hud := root.get_node("Main/HUD") if root.has_node("Main/HUD") else null
	print("[MINIMAPA] litoral no mapa de dados: %s" % (not city.data.coast.is_empty()))


func _probe_poi_markers(city: CityWorld) -> void:
	# Conta POIs totais vs POIs com marcador visível no mundo.
	var total := city.poi_registry.count()
	var detailed := 0
	for idx in city.region_manager.active_indices():
		var chunk := city.region_manager.get_node("Chunks").get_node_or_null("Chunk_%d_%d" % [idx.x, idx.y])
		if chunk != null and chunk.detailed:
			detailed += 1
	print("[POIs] total=%d · chunks detalhados ativos=%d (marcadores só neles)" % [total, detailed])


## Orienta a CÂMERA (de onde o movimento é relativo) e o visual na direção
## desejada. `face_direction` sozinho só gira o modelo, não o movimento.
func _aim(player: CharacterBody3D, dir: Vector3) -> void:
	var arm := player.get_node_or_null("SpringArm") as Node3D
	if arm != null:
		arm.rotation.y = atan2(-dir.x, -dir.z)
	player.face_direction(dir)
