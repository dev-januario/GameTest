extends SceneTree
## Validação de runtime do módulo urbano.
##
## Uso:
##   godot --headless --path . --script tools/validate_city_runtime.gd
##
## Testa o que só existe em tempo de execução: streaming real por teleporte,
## colisão dos chunks ativos, minimapa (SubViewport, POIs e rota) e GPS
## (rota por ruas, não em linha reta).

const MAIN_SCENE := "res://scenes/main/Main.tscn"

var _failures: int = 0
var _checks: int = 0
var _city: CityWorld
var _player: CharacterBody3D
var _hud: CanvasLayer
var _minimap: Minimap


func _initialize() -> void:
	print("== Validação de runtime do módulo urbano ==")
	var main: Node = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await process_frame

	_city = main.get_node_or_null("World/CityWorld") as CityWorld
	_player = main.get_node_or_null("Player") as CharacterBody3D
	_hud = main.get_node_or_null("HUD") as CanvasLayer
	_minimap = _hud.get_node_or_null("Root/Minimap") as Minimap if _hud != null else null

	_check(_city != null, "CityWorld instanciado")
	_check(_player != null, "Player instanciado")
	_check(_minimap != null, "Minimapa instanciado")
	if _city == null or _player == null:
		_finish()
		return

	await _test_streaming_load()
	await _test_streaming_teleport()
	await _test_chunk_collision()
	await _test_sidewalk_step_up()
	await _test_minimap()
	await _test_water()
	await _test_out_of_bounds()
	await _test_ambient_life()
	await _test_day_night()
	await _test_boundaries()
	await _test_poi_distribution()
	await _test_full_map()
	await _test_gps()

	_finish()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  [OK]   ", label)
	else:
		_failures += 1
		print("  [FAIL] ", label)


# ------------------------------------------------------- Streaming -------

func _test_streaming_load() -> void:
	_player.global_position = _city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 90:
		await physics_frame
	var rm := _city.region_manager
	_check(rm.active_count() > 0, "1. Chunks carregados perto do spawn (%d)" % rm.active_count())
	_check(rm.active_count() <= rm.config.max_active_chunks,
		"1b. Respeita o teto de chunks ativos (%d ≤ %d)"
		% [rm.active_count(), rm.config.max_active_chunks])
	_check(rm.active_count() < rm.total_chunks(),
		"1c. Não carrega a cidade inteira (%d de %d)"
		% [rm.active_count(), rm.total_chunks()])
	var stats := rm.stats()
	_check(int(stats.get("collisions", 0)) > 0,
		"1d. Chunks próximos têm colisão (%d caixas)" % int(stats.get("collisions", 0)))


func _test_streaming_teleport() -> void:
	var rm := _city.region_manager
	var data := _city.data
	# Teleporta para os quatro cantos de terra firme.
	var b := data.bounds()
	var corners := [
		Vector2(b.position.x + 300.0, b.position.y + 300.0),
		Vector2(b.end.x - 300.0, b.position.y + 300.0),
		Vector2(b.position.x + 300.0, b.end.y - 300.0),
		Vector2(b.end.x - 300.0, b.end.y - 300.0),
	]
	var max_seen := 0
	var ok := true
	for corner in corners:
		if data.is_water(corner):
			continue
		_player.global_position = Vector3(corner.x, 1.0, corner.y)
		for i in 45:
			await physics_frame
		max_seen = maxi(max_seen, rm.active_count())
		if rm.active_count() == 0 or rm.active_count() > rm.config.max_active_chunks:
			ok = false
	_check(ok, "2. Streaming funciona nos quatro cantos do mapa")
	_check(max_seen <= rm.config.max_active_chunks,
		"2b. Nunca excede o teto após teleportes (máx %d)" % max_seen)

	# Volta ao spawn e confirma que os chunks distantes foram descarregados.
	_player.global_position = _city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 60:
		await physics_frame
	var spawn_chunk := data.chunk_index_at(Vector2(_city.spawn_point().x, _city.spawn_point().z))
	var far_loaded := 0
	for idx in rm.active_indices():
		if maxi(absi(idx.x - spawn_chunk.x), absi(idx.y - spawn_chunk.y)) > 3:
			far_loaded += 1
	_check(far_loaded == 0, "2c. Chunks distantes foram descarregados (%d restantes)" % far_loaded)


func _test_chunk_collision() -> void:
	# O jogador deve parar sobre uma calçada/prédio, nunca cair no vazio.
	var spawn := _city.spawn_point()
	_player.global_position = spawn + Vector3(0, 2.0, 0)
	for i in 120:
		await physics_frame
	_check(_player.is_on_floor(), "3. Jogador fica apoiado no chão do chunk")
	_check(_player.global_position.y > -2.0,
		"3b. Jogador não cai no vazio (y=%.2f)" % _player.global_position.y)


## Subida automática de calçada na CIDADE gerada (não só na arena de testes):
## posiciona o jogador no asfalto junto a uma calçada real (CURB_HEIGHT) e
## caminha até ela sem pulo. Deve terminar sobre a calçada.
func _test_sidewalk_step_up() -> void:
	if not (_player is PlayerController):
		_check(false, "3c. Player é PlayerController")
		return
	var pc := _player as PlayerController
	var data := _city.data
	var curb_h := CityTypes.CURB_HEIGHT
	var tested := false
	var ok := false
	# Procura uma via de nível e usa o EIXO real (vias agora são tortas/curvas).
	for road in data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if bool(road.get("tunnel", false)):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var mid: Vector2 = (a + b) * 0.5
		if data.is_water(mid):
			continue
		var dir := (b - a)
		if dir.length() < 30.0:
			continue
		dir = dir.normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var half_w := float(road["width"]) * 0.5
		# Ponto no ASFALTO, do lado de dentro da guia; caminha para fora até a
		# calçada (meio-fio). Antes o ponto caía 0,4 m já sobre a calçada.
		var asphalt: Vector2 = mid + nrm * (half_w - 0.6)
		var face_dir := Vector3(nrm.x, 0, nrm.y)
		if data.is_water(asphalt):
			continue
		var ground := data.height_at(asphalt)
		# Topo esperado da calçada (terreno local + meio-fio). Em terreno inclinado
		# a calçada pode estar mais BAIXA que o asfalto, então o teste compara com
		# o topo real da calçada — não com uma subida fixa de 0,15 m.
		var sw_point: Vector2 = mid + nrm * (half_w + CityTypes.SIDEWALK_WIDTH * 0.5)
		var sidewalk_top := data.height_at(sw_point) + curb_h
		_player.global_position = Vector3(asphalt.x, ground + 0.05, asphalt.y)
		var arm := pc.get_node_or_null("SpringArm") as SpringArm3D
		if arm != null:
			arm.rotation.y = atan2(-face_dir.x, -face_dir.z)
		pc.face_direction(face_dir)
		for i in 40:
			await physics_frame
		var start_y := _player.global_position.y
		Input.action_press("move_forward")
		var max_y := start_y
		for i in 90:
			await physics_frame
			max_y = maxf(max_y, _player.global_position.y)
			# Subiu o meio-fio (o referencial é a posição inicial no asfalto).
			if _player.global_position.y >= start_y + curb_h - 0.03:
				break
		Input.action_release("move_forward")
		for i in 10:
			await physics_frame
		tested = true
		# O jogador deve ter ALCANÇADO o topo da calçada durante a caminhada
		# (a calçada tem 1,6 m; depois de subir ele segue e sai do outro lado,
		# então medimos o pico, não a posição final).
		ok = max_y >= sidewalk_top - 0.08
		if not ok:
			print("     (debug: início y=%.2f, pico=%.2f, fim y=%.2f, topo calçada=%.2f)"
				% [start_y, max_y, _player.global_position.y, sidewalk_top])
		break
	_check(tested, "3c. Encontrou uma calçada real na cidade para testar")
	_check(ok, "3d. Subiu a calçada real da cidade sem pular (CURB_HEIGHT=%.2f)" % curb_h)


# --------------------------------------------------------- Minimapa ------

func _test_minimap() -> void:
	# O minimapa liga-se ao mundo de forma assíncrona: espera o mapa pronto.
	var guard := 0
	while not _hud._map_ready and guard < 240:
		await process_frame
		guard += 1
	_check(_hud._map_ready, "4. Minimapa conectado ao mundo")

	var viewport := _minimap.get_node_or_null("MinimapViewport") as SubViewport
	_check(viewport != null, "4b. SubViewport do minimapa existe")
	if viewport != null:
		_check(viewport.own_world_3d, "4c. Minimapa usa mundo 3D próprio (sem custo do mundo real)")
		_check(viewport.get_node_or_null("MinimapWorld") != null,
			"4d. Maquete simplificada construída")
		var cam := viewport.get_node_or_null("Camera3D") as Camera3D
		_check(cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL,
			"4e. Câmera ortográfica top-down")

	var surface := _minimap.get_node_or_null("Surface") as TextureRect
	_check(surface != null and surface.material is ShaderMaterial,
		"4f. Máscara circular aplicada na superfície")
	_check(_minimap.get_node_or_null("Overlay") != null,
		"4f2. Camada de POIs/rota acima do mapa")

	# Pontos de interesse em azul-claro: aproxima o jogador de um POI para
	# que ele caia dentro do raio de leitura do minimapa.
	var any_poi := _city.poi_registry.nearest(_player.global_position)
	if not any_poi.is_empty():
		var p: Vector3 = any_poi["pos"]
		_player.global_position = Vector3(p.x + 40.0, 1.0, p.z + 40.0)
	for i in 30:
		await process_frame
	_check(_minimap._poi_screen.size() > 0,
		"4g. POIs visíveis no minimapa (%d)" % _minimap._poi_screen.size())

	# O minimapa acompanha a direção do personagem (rotação).
	var visual := _player.get_node_or_null("Visual") as Node3D
	var before_heading: float = _minimap._heading
	if visual != null:
		visual.rotation.y += PI * 0.5
	for i in 5:
		await process_frame
	var changed := absf(_minimap._heading - before_heading) > 0.1
	_check(changed, "4h. Minimapa acompanha a direção do personagem")

	# O jogador se move e o centro do mapa acompanha.
	var pos_before := _minimap._player_pos
	_player.global_position += Vector3(0, 0, 30.0)
	for i in 5:
		await process_frame
	_check(_minimap._player_pos.distance_to(pos_before) > 10.0,
		"4i. Minimapa acompanha a posição do jogador")


# ------------------------------------------------------- Limites ----------

func _test_boundaries() -> void:
	var body := _city.get_node_or_null("WorldBoundaries") as StaticBody3D
	_check(body != null, "11. Barreiras de limite do mundo existem")
	if body == null:
		return
	_check(body.get_child_count() >= 4, "11b. Limites nos quatro lados (%d)" % body.get_child_count())
	# Teste físico: empurrar o jogador contra uma borda de TERRA (oeste) não
	# o deixa sair. (A borda leste é mar, com parede própria.)
	var b := _city.data.bounds()
	var probe := Vector2(b.position.x + 30.0, b.get_center().y)
	if not _city.data.is_water(probe):
		_player.global_position = Vector3(probe.x, 1.5, probe.y)
		_player.velocity = Vector3.ZERO
		for i in 60:
			await physics_frame
		_aim(Vector3(-1, 0, 0))
		Input.action_press("move_forward")
		for i in 300:
			await physics_frame
		Input.action_release("move_forward")
		_check(_player.global_position.x > b.position.x - 2.0,
			"11c. Jogador não atravessa a borda oeste (x=%.1f ≥ %.1f)" %
			[_player.global_position.x, b.position.x])
		_check(_player.global_position.y > -5.0, "11d. Jogador não cai no vazio (y=%.2f)" % _player.global_position.y)


# -------------------------------------------------------- POI dispersão ----

func _test_poi_distribution() -> void:
	var registry := _city.poi_registry
	_check(registry != null and registry.count() >= 90,
		"12. POIs suficientes na cidade (%d)" % (registry.count() if registry else 0))
	# Os POIs cobrem os quatro quadrantes do mapa (não concentrados).
	var b := _city.data.bounds()
	var center := b.get_center()
	var quads := {}
	for poi in registry.all():
		var p: Vector3 = poi["pos"]
		var qx := 1 if p.x >= center.x else 0
		var qz := 1 if p.z >= center.y else 0
		quads["%d%d" % [qx, qz]] = true
	_check(quads.size() == 4, "12b. POIs nos quatro quadrantes (%d/4)" % quads.size())
	# Cada POI tem posição de mapa normalizada 0..1 coerente.
	var bad := 0
	for poi in registry.all():
		var mp: Vector2 = poi.get("map_pos", Vector2(-1, -1))
		if mp.x < 0.0 or mp.x > 1.0 or mp.y < 0.0 or mp.y > 1.0:
			bad += 1
	_check(bad == 0, "12c. POIs com posição de mapa válida (%d inválidos)" % bad)


# -------------------------------------------------------------- GPS ------

func _test_gps() -> void:
	# Testes anteriores movem o jogador; volta ao spawn para uma rota longa.
	_player.global_position = _city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 90:
		await physics_frame
	var registry := _city.poi_registry
	_check(registry != null and registry.count() > 0, "5. Registro de POIs disponível")

	# Caminho REAL do jogador: o mapa completo (tecla M) define o destino.
	var gps: GpsRouter = _hud._gps
	_check(gps != null, "5b. GPS ligado à HUD")
	var map: FullMap = _hud._full_map
	_check(map != null, "5b2. Mapa completo instanciado na HUD")
	var near_poi := registry.nearest(_player.global_position)
	_check(not near_poi.is_empty(), "5b3. POI próximo encontrado")
	if map != null and not near_poi.is_empty():
		_hud._on_map_destination(near_poi)
	_check(gps != null and gps.is_active(), "5c. Seleção no mapa define destino do GPS")
	if gps == null or not gps.is_active():
		return
	for i in 20:
		await process_frame
	_check(_minimap._route_screen.size() >= 2,
		"5d. Rota desenhada no minimapa (%d pontos)" % _minimap._route_screen.size())

	# Rota LONGA (POI mais distante): precisa passar por vários cruzamentos e
	# ser claramente mais longa que a linha reta — a prova de que não é reta.
	var router := GpsRouter.new()
	router.setup(_city.road_graph)
	var all_pois := registry.all()
	var farthest: Dictionary = {}
	var farthest_d := -1.0
	var from := _city.spawn_point()
	for poi in all_pois:
		var p: Vector3 = poi["pos"]
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d > farthest_d:
			farthest_d = d
			farthest = poi
	_check(not farthest.is_empty(), "5e. POI mais distante encontrado")

	var route := router.set_destination(from, farthest)
	_check(bool(route.get("active", false)), "5f. Rota longa calculada")
	var target_pos: Vector3 = farthest["pos"]
	var euclid := Vector2(target_pos.x - from.x, target_pos.z - from.z).length()
	var route_len := float(route.get("distance_m", 0.0))
	_check(route_len > euclid * 1.05,
		"5g. Rota longa segue ruas (%.0f m vs reta %.0f m)" % [route_len, euclid])
	_check(int(route.get("nodes", 0)) >= 4,
		"5h. Rota longa passa por cruzamentos (%d nós)" % int(route.get("nodes", 0)))

	var points: PackedVector2Array = route["points"]
	var max_gap := 0.0
	for i in range(1, points.size()):
		max_gap = maxf(max_gap, points[i - 1].distance_to(points[i]))
	_check(max_gap < 2000.0, "5i. Rota contínua (maior salto %.0f m)" % max_gap)

	var remaining := router.remaining_distance(from)
	_check(remaining > 0.0, "5j. Distância restante calculada (%.0f m)" % remaining)
	var instruction := router.next_instruction(from)
	_check(instruction != "", "5k. Instrução de navegação (%s)" % instruction)

	# Limpar a rota cancela o destino na HUD.
	_hud._on_map_clear_route()
	_check(not gps.is_active(), "5l. Rota pode ser cancelada (limpar rota)")


# -------------------------------------------------------------- Água -----

func _test_water() -> void:
	# 1) Mar aberto: o jogador NADA (não anda sobre a água, não afunda).
	var sea: Rect2 = _city.data.coast.get("sea_rect", Rect2())
	var sea_center := sea.get_center()
	_player.global_position = Vector3(sea_center.x, 2.0, sea_center.y)
	_player.velocity = Vector3.ZERO
	var standing_on_surface := false
	var swam := false
	for i in 240:
		await physics_frame
		if _player.has_method("is_swimming") and _player.is_swimming():
			swam = true
		if _player.is_on_floor() and absf(_player.global_position.y) < 0.2:
			standing_on_surface = true
	_check(not standing_on_surface,
		"6. Jogador não anda sobre a superfície do mar")
	_check(swam, "6b. Em água funda o jogador NADA")
	_check(_player.global_position.y > -2.0,
		"6c. Nada na superfície, não afunda (y=%.2f)" % _player.global_position.y)

	# 2) Faixa rasa junto à praia: molha os pés e sai andando.
	var beach: Rect2 = _city.data.coast.get("beach_rect", Rect2())
	_player.global_position = Vector3(beach.end.x + 4.0, 1.0, beach.get_center().y)
	_player.velocity = Vector3.ZERO
	for i in 150:
		await physics_frame
	var y_wade := _player.global_position.y
	_check(y_wade < -0.1 and y_wade > -0.6,
		"6d. Faixa rasa da praia: molha os pés (y=%.2f)" % y_wade)
	_aim(Vector3(-1, 0, 0))
	Input.action_press("move_forward")
	var escaped := false
	for i in 400:
		await physics_frame
		var p := Vector2(_player.global_position.x, _player.global_position.z)
		if not _city.data.is_beach(p) and not _city.data.is_water(p) \
				and _player.is_on_floor():
			escaped = true
			break
	Input.action_release("move_forward")
	_check(escaped, "6e. Consegue sair da água rasa andando")

	# 3) Rio raso: atravessável a pé (sem nadar).
	var river_rects: Array = _city.data.river.get("water_rects", [])
	if not river_rects.is_empty():
		# Escolhe um trecho SEM ponte: sobre a ponte o jogador está
		# no tabuleiro (y ~ 0,45), não no leito do rio.
		var mid: Rect2 = river_rects[river_rects.size() / 2]
		for candidate in river_rects:
			var cr: Rect2 = candidate
			var under_bridge := false
			for br in _city.data.river.get("bridges", []):
				if absf(float(br.get("z", 0.0)) - cr.get_center().y) < cr.size.y * 0.5 + 6.0:
					under_bridge = true
					break
			if not under_bridge:
				mid = cr
				break
		var c := mid.get_center()
		_player.global_position = Vector3(c.x, 1.0, c.y)
		_player.velocity = Vector3.ZERO
		for i in 150:
			await physics_frame
		var y_river := _player.global_position.y
		_check(y_river < -0.1, "6f. Entra no leito do rio (y=%.2f)" % y_river)
		var swimming_river: bool = bool(_player.call("is_swimming"))
		_check(not swimming_river, "6g. Rio é raso: atravessa a pé, sem nadar")
		_aim(Vector3(-1, 0, 0))
		Input.action_press("move_forward")
		var crossed := false
		for i in 3600:
			await physics_frame
			if _player.global_position.y > -0.05:
				crossed = true
				break
		Input.action_release("move_forward")
		_check(crossed, "6h. Atravessa o rio e sai andando")


# ------------------------------------------------- Fora de limites --------

func _test_out_of_bounds() -> void:
	# Teleporte para fora do mapa: a rede de segurança devolve ao spawn.
	_player.global_position = Vector3(0.0, -500.0, 0.0)
	_player.velocity = Vector3.ZERO
	var recovered := false
	for i in 240:
		await physics_frame
		if _player.global_position.distance_to(_city.spawn_point()) < 30.0:
			recovered = true
			break
	_check(recovered, "7. Jogador fora dos limites é recuperado para o spawn")

	# Fica apoiado em terra firme depois da recuperação.
	for i in 60:
		await physics_frame
	_check(_player.is_on_floor() and _player.global_position.y > -1.0,
		"7b. Recuperação deixa o jogador apoiado em terra firme")


## Orienta a câmera (base do movimento relativo) e o visual.
func _aim(dir: Vector3) -> void:
	var arm := _player.get_node_or_null("SpringArm") as Node3D
	if arm != null:
		arm.rotation.y = atan2(-dir.x, -dir.z)
	if _player.has_method("face_direction"):
		_player.face_direction(dir)


# ------------------------------------------------- Ambientação viva -------

func _test_ambient_life() -> void:
	# Volta para o spawn (garantidamente urbano e sobre o terreno): com relevo e
	# malha irregular, um ponto fixo como (0,120) pode cair dentro de um prédio.
	_player.global_position = _city.spawn_point() + Vector3(0, 1.0, 0)
	_player.velocity = Vector3.ZERO
	for i in 120:
		await physics_frame
	for i in 240:
		await process_frame
	_check(_city.traffic != null, "8. Sistema de tráfego instanciado")
	_check(_city.vehicle_count() > 0,
		"8b. Veículos circulando (%d)" % _city.vehicle_count())
	_check(_city.pedestrian_count() > 0,
		"8c. Pedestres nas calçadas (%d)" % _city.pedestrian_count())

	# Limite de instâncias (desempenho): nunca acima do teto.
	_check(_city.vehicle_count() <= TrafficSystem.MAX_VEHICLES,
		"8d. Veículos dentro do teto (%d ≤ %d)"
		% [_city.vehicle_count(), TrafficSystem.MAX_VEHICLES])
	_check(_city.pedestrian_count() <= PedestrianSystem.MAX_PEDS,
		"8e. Pedestres dentro do teto (%d ≤ %d)"
		% [_city.pedestrian_count(), PedestrianSystem.MAX_PEDS])

	# Os veículos realmente se movem.
	var t := _city.traffic
	var first_before := _vehicle_position(t, 0)
	for i in 30:
		await process_frame
	var first_after := _vehicle_position(t, 0)
	_check(first_before != Vector3.INF and first_after != first_before,
		"8f. Veículos se deslocam ao longo das vias")


func _vehicle_position(t: TrafficSystem, index: int) -> Vector3:
	if t == null or t._cars.size() <= index:
		return Vector3.INF
	# Usa a posição lógica do veículo (a instância 0 do MultiMesh pode estar
	# ocupada por outro carro ou oculta).
	var car: Dictionary = t._cars[index]
	var p: Vector2 = car["pos"]
	return Vector3(p.x, 0.0, p.y)


# ----------------------------------------------------- Ciclo dia/noite ----

func _test_day_night() -> void:
	_check(_city.day_night != null, "9. Ciclo dia/noite instanciado")
	var dn := _city.day_night
	dn.auto_advance = false
	dn.set_hour(12.0)
	var sun := _city.get_node_or_null("../Sun") as DirectionalLight3D
	if sun == null:
		sun = root.find_child("Sun", true, false) as DirectionalLight3D
	_check(sun != null, "9b. Sol encontrado")
	var noon_energy := sun.light_energy if sun != null else 0.0
	dn.set_hour(1.0)
	var night_energy := sun.light_energy if sun != null else 0.0
	_check(noon_energy > night_energy * 2.0,
		"9c. Sol mais forte ao meio-dia (%.2f) que de madrugada (%.2f)"
		% [noon_energy, night_energy])
	_check(dn.phase_name() == "Noite", "9d. Fase noturna identificada (%s)" % dn.phase_name())
	dn.set_hour(12.0)
	_check(dn.phase_name() == "Dia", "9e. Fase diurna identificada (%s)" % dn.phase_name())
	# A hora avança com o tempo, na escala central (2 s reais = 1 min).
	dn.auto_advance = true
	var h0 := dn.current_hour()
	for i in 30:
		await process_frame
	_check(dn.current_hour() != h0, "9f. Hora avança automaticamente")
	dn.auto_advance = false
	# 120 s reais => 1 h de jogo (escala central).
	var h_before := dn.current_hour()
	dn.advance_real_seconds(120.0)
	_check(absf(fposmod(dn.current_hour() - h_before, 24.0) - 1.0) < 0.001,
		"9g. Escala de tempo: 2 min reais = 1 h de jogo")


# ---------------------------------------------------- Zoom do minimapa ----

func _test_full_map() -> void:
	# A tecla M abre/fecha o mapa completo e libera o cursor dentro do jogo.
	var map: FullMap = _hud._full_map
	_check(map != null, "10. Mapa completo existe")
	if map == null:
		return
	_check(not map.is_open(), "10b. Mapa inicia fechado")
	map.open()
	await process_frame
	await process_frame
	_check(map.is_open(), "10c. Mapa abre")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
		"10d. Cursor liberado ao abrir o mapa")
	# --- Composição visual (PROMPT 05): duas colunas independentes ---
	await process_frame
	await process_frame
	var vp := root.get_visible_rect().size
	var panel := map._root_panel.get_global_rect()
	var mrect := map._map_area.get_global_rect()
	var srect := map._sidebar.get_global_rect()
	_check(absf(panel.size.x / vp.x - 0.90) < 0.02
		and absf(panel.size.y / vp.y - 0.90) < 0.02,
		"10m. Painel ocupa 90%% × 90%% (%.0f×%.0f)" % [panel.size.x, panel.size.y])
	# Proporção medida sobre a LARGURA INTERNA do corpo (área disponível para as
	# duas colunas), que é a referência do requisito (70–75% mapa / 25–30% lateral).
	var inner_w := map._body_hbox.size.x
	var map_frac := mrect.size.x / inner_w
	var side_frac := srect.size.x / inner_w
	_check(map_frac >= 0.70 and map_frac <= 0.75,
		"10n. Mapa ocupa 70–75%% da largura interna (%.1f%%)" % (map_frac * 100.0))
	_check(side_frac >= 0.25 and side_frac <= 0.30,
		"10o. Coluna lateral ocupa 25–30%% (%.1f%%)" % (side_frac * 100.0))
	_check(mrect.intersection(srect).size == Vector2.ZERO,
		"10p. Mapa e coluna lateral não se sobrepõem")
	var hud_root := _hud.get_node("Root") as Control
	_check(hud_root != null and not hud_root.visible,
		"10q. HUD de gameplay oculto com o mapa aberto")
	var lrect := map._legend_box.get_global_rect()
	_check(lrect.position.x >= srect.position.x - 1.0 and lrect.position.x < srect.end.x,
		"10r. Legenda dentro da coluna lateral")
	var irect := map._info_panel.get_global_rect()
	_check(irect.position.x >= srect.position.x - 1.0 and irect.end.x <= srect.end.x + 1.0,
		"10s. Painel de informações dentro da coluna lateral")
	# O mapa é uma representação própria (não screenshot): desenha POIs.
	_check(map._draw_items.size() > 0,
		"10e. Mapa completo desenha os POIs (%d)" % map._draw_items.size())
	_check(map._registry != null and map._registry.categories_present().size() >= 30,
		"10f. Legenda cobre as categorias (%d)" %
		(map._registry.categories_present().size() if map._registry else 0))
	# Selecionar um POI habilita o destino.
	var some := map._registry.nearest(_player.global_position)
	map.select_poi(some)
	_check(not map._selected.is_empty(), "10g. POI selecionável no mapa")
	# Zoom funciona (afastar/aproximar) e restaura.
	var z0: float = map._zoom
	map._zoom_by(map.ZOOM_STEP, Vector2.INF)
	_check(map._zoom > z0, "10i. Zoom aproxima (%.2f×)" % map._zoom)
	map._reset_view()
	_check(is_equal_approx(map._zoom, map.ZOOM_MIN), "10j. Zoom restaura enquadramento")
	map.close()
	await process_frame
	_check(not map.is_open(), "10h. Mapa fecha e devolve o controle")


func _finish() -> void:
	print("")
	print("Verificações: %d · Falhas: %d" % [_checks, _failures])
	if _failures == 0:
		print("RESULTADO: TODOS OS TESTES PASSARAM")
	else:
		print("RESULTADO: %d FALHA(S)" % _failures)
	quit(1 if _failures > 0 else 0)