extends SceneTree
## Capturas de inspeção VISUAL em close-up (personagem, rua, fachada).
##
## Uso:
##   godot --path . --script tools/capture_visual_check.gd -- --out=/tmp/vis

var _prefix: String = "/tmp/vis"
var _main: Node


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_prefix = arg.trim_prefix("--out=")

	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	for i in 90:
		await process_frame

	var city := _main.get_node("World/CityWorld") as CityWorld
	var player := _main.get_node("Player") as CharacterBody3D

	# 1) Close-up frontal do personagem (câmera própria, luz de preenchimento).
	player.global_position = city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 60:
		await physics_frame

	var cam := Camera3D.new()
	cam.fov = 45.0
	cam.far = 6000.0
	root.add_child(cam)
	cam.current = true

	var pp := player.global_position
	cam.global_position = pp + Vector3(0.0, 1.35, 3.2)
	cam.look_at(pp + Vector3(0.0, 1.15, 0.0), Vector3.UP)
	for i in 20:
		await process_frame
	await _shot("_player_front.png")

	# Perfil.
	cam.global_position = pp + Vector3(3.0, 1.35, 0.6)
	cam.look_at(pp + Vector3(0.0, 1.15, 0.0), Vector3.UP)
	for i in 20:
		await process_frame
	await _shot("_player_side.png")

	# 2) Rua: jogador em pé numa via arterial, tráfego e pedestres por perto.
	var road := _pick_road(city)
	if road.size() > 0:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var dir := (b - a).normalized()
		var mid := a + dir * minf(40.0, a.distance_to(b) * 0.5)
		var y := city.data.height_at(mid)
		player.global_position = Vector3(mid.x, y + 1.0, mid.y)
		for i in 30:
			await physics_frame
		# Força o povoamento perto do jogador (determinístico para a captura).
		for i in 40:
			if city.traffic != null:
				city.traffic._try_spawn(player.global_position)
			if city.pedestrians != null:
				city.pedestrians._try_spawn(player.global_position)
			for j in 4:
				await physics_frame
		# Câmera livre olhando a rua: enquadra carros e pedestres próximos.
		var look := _nearest_vehicle(city, Vector3(mid.x, y, mid.y))
		var target := Vector3(mid.x, y + 1.2, mid.y)
		if look != Vector3.ZERO:
			target = look
		cam.global_position = target + Vector3(-9.0, 4.2, -9.0)
		cam.look_at(target, Vector3.UP)
		for i in 10:
			await process_frame
		await _shot("_street.png")

		# Close do carro.
		if look != Vector3.ZERO:
			cam.global_position = look + Vector3(-4.2, 1.5, -4.2)
			cam.look_at(look + Vector3(0, 0.7, 0), Vector3.UP)
			for i in 10:
				await process_frame
			await _shot("_car_close.png")

		# Pedestre próximo (close).
		var ped := _nearest_pedestrian(city, Vector3(mid.x, y, mid.y))
		if ped != Vector3.ZERO:
			cam.global_position = ped + Vector3(-2.0, 1.2, -2.0)
			cam.look_at(ped + Vector3(0, 0.9, 0), Vector3.UP)
			for i in 10:
				await process_frame
			await _shot("_ped_close.png")

	# 3) Fachada: câmera na altura da rua olhando um prédio próximo.
	var bpos := _pick_building(city)
	if bpos.size() > 0:
		var center: Vector2 = (bpos["rect"] as Rect2).get_center()
		var h := float(bpos["height"])
		var base := float(bpos.get("base_y", 0.0))
		var front: Vector2 = bpos["front"]
		var dist := 26.0
		var eye := center - front * dist
		var gy := city.data.height_at(eye)
		cam.global_position = Vector3(eye.x, gy + 2.2, eye.y)
		cam.look_at(Vector3(center.x, base + h * 0.35, center.y), Vector3.UP)
		for i in 30:
			await process_frame
		await _shot("_facade.png")

	print("Capturas visuais geradas: ", _prefix)
	quit(0)


func _nearest_vehicle(city: CityWorld, from: Vector3) -> Vector3:
	var t := city.traffic
	if t == null:
		return Vector3.ZERO
	var best := Vector3.ZERO
	var best_d := 1e20
	for car in t._cars:
		var p: Vector2 = car["pos"]
		var v := Vector3(p.x, city.data.height_at(p), p.y)
		var d := v.distance_to(from)
		if d < best_d:
			best_d = d
			best = v
	return best


func _nearest_pedestrian(city: CityWorld, from: Vector3) -> Vector3:
	var ps := city.pedestrians
	if ps == null:
		return Vector3.ZERO
	var best := Vector3.ZERO
	var best_d := 1e20
	for ped in ps._peds:
		var p: Vector2 = ped["pos"]
		var v := Vector3(p.x, city.data.height_at(p), p.y)
		var d := v.distance_to(from)
		if d < best_d:
			best_d = d
			best = v
	return best


func _pick_road(city: CityWorld) -> Dictionary:
	for road in city.data.roads:
		if bool(road.get("elevated", false)) or bool(road.get("bridge", false)):
			continue
		if int(road.get("class", 0)) > CityTypes.RoadClass.AVENUE:
			continue
		if (road["a"] as Vector2).distance_to(road["b"] as Vector2) < 60.0:
			continue
		return road
	return {}


func _pick_building(city: CityWorld) -> Dictionary:
	# Prédio de bairro (não a torre toda de vidro) para ver fachada detalhada.
	var best: Dictionary = {}
	for b in city.data.buildings:
		var style := String(b.get("style", ""))
		if style == "shopfront" or style == "house" or style == "terrace":
			return b
	for b in city.data.buildings:
		if float(b["height"]) > 8.0:
			return b
	return {}


func _shot(suffix: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path := _prefix + suffix
	var err := image.save_png(path)
	print("  -> %s (%dx%d) err=%d" % [path, image.get_width(), image.get_height(), err])