extends SceneTree
## Capturas das ÁRVORES do cenário (change `improve-urban-trees`, D9).
##
##   rua_*        na calçada da rua residencial, altura dos olhos (1,7 m)
##   canteiro_*   na calçada central do canteiro da avenida
##   sob_copa     debaixo de uma árvore do canteiro, olhando para cima
##   quintal_*    de frente para casas (porta, garagem e árvore do quintal)
##   parque       dentro de um dos parques dos quadrantes
##   praca        na praça de encerramento da rua
##   retrato_*    de perto: uma fênix e uma árvore de cada espécie de copa
##   topo         o mapa inteiro de cima (ortográfica)
##   noite_*      canteiro e rua à noite
##   vento_a/b    mesmo quadro com 0,6 s de diferença, vento de tempestade
##   vento_diff   diferença absoluta (×4) entre vento_a e vento_b
##
## Também imprime o custo real das malhas de árvore (triângulos de verdade,
## contando índices quando a malha é indexada).
##
## Uso (precisa de display; não funciona em --headless):
##   godot --path . --script tools/capture_trees.gd -- --out=docs/capturas/arvores/depois/

var _out := "docs/capturas/arvores/depois/"
var _world: ScenarioWorld


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if not _out.ends_with("/"):
		_out += "/"
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	var guard := 0
	while guard < 1200:
		await process_frame
		guard += 1
		_world = main.get_node_or_null("World/CityWorld") as ScenarioWorld
		if _world != null and _world.data != null and _world.atmosphere != null \
				and _world.day_night != null:
			break
	if _world == null or _world.atmosphere == null:
		printerr("Mundo/atmosfera não prontos")
		quit(1)
		return
	var loading := main.get_node_or_null("LoadingScreen")
	if loading != null and loading.has_method("force_finish"):
		loading.call("force_finish")
	var hud := main.get_node_or_null("HUD")
	if hud != null:
		hud.visible = false
	# O jogador some das fotos (fica fora do mapa, sem física).
	var player := root.get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.global_position = Vector3(0, -50, 0)
	_world.atmosphere.set_manual(true)
	_print_cost()

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.02
	cam.far = 500.0
	root.add_child(cam)

	await _weather("clear", 10.0)
	await _shot(cam, Vector3(-3.0, 1.7, 18.5), Vector3(5.0, 3.2, 40.0), "rua_leste")
	await _shot(cam, Vector3(3.0, 1.7, -18.5), Vector3(-5.0, 3.2, -40.0), "rua_oeste")
	await _shot(cam, Vector3(9.0, 1.85, 0.0), Vector3(40.0, 3.5, 0.0), "canteiro_leste")
	await _shot(cam, Vector3(-9.0, 1.85, 0.0), Vector3(-40.0, 3.5, 0.0), "canteiro_oeste")
	await _shot(cam, Vector3(19.4, 1.7, -0.3), Vector3(21.0, 6.0, -2.1), "sob_copa")
	var n := 0
	for lot in ScenarioPlan.lot_layout():
		if String(lot["kind"]) != "house" or n >= 4:
			continue
		var edge: Vector2 = lot["front_edge"]
		var front: Vector2 = (lot["front"] as Vector2).normalized()
		var eye := edge + front * 5.0
		var target := edge - front * 4.0
		await _shot(cam, Vector3(eye.x, 1.7, eye.y), Vector3(target.x, 2.4, target.y),
			"quintal_lote_%02d" % int(lot["index"]))
		n += 1
	await _shot(cam, Vector3(24.0, 2.2, 31.5), Vector3(42.0, 3.5, 45.0), "parque")
	await _shot(cam, Vector3(0.0, 1.7, 41.0), Vector3(0.0, 4.0, 50.0), "praca")
	# Retratos: a primeira fênix e a primeira árvore de copa de parque, vistas
	# do lado do centro do mapa (longe do paredão).
	for want in [TreeGenerator.PALM_SHORT, TreeGenerator.YELLOW, TreeGenerator.PINK,
			TreeGenerator.ROUNDED]:
		for t in _world.builder._tree_specs:
			if String(t["species"]) != want or String(t["context"]) != "park":
				continue
			var tp: Vector2 = t["pos"]
			var th := float(t["height"])
			var dist := th * (1.05 if want == TreeGenerator.PALM_SHORT else 1.35)
			# Primeiro lado (a partir do centro do mapa) com o olho fora de prédios.
			var e2 := tp + (-tp).normalized() * dist
			for k in 12:
				var cand := tp + (-tp).normalized().rotated(TAU * float(k) / 12.0) * dist
				var clear_of_trees := true
				for o in _world.builder._tree_specs:
					if o != t and (o["pos"] as Vector2).distance_to(cand) \
							< float(o["crown_radius"]) + 0.8:
						clear_of_trees = false
				if clear_of_trees and _world.builder._building_distance(cand) > 1.5 \
						and absf(cand.x) < ScenarioPlan.HALF - 1.0 \
						and absf(cand.y) < ScenarioPlan.HALF - 1.0:
					e2 = cand
					break
			var gy := float(t["ground_y"])
			await _shot(cam, Vector3(e2.x, gy + 1.7, e2.y), Vector3(tp.x, gy + th * 0.48, tp.y),
				"retrato_%s" % want)
			break
	await _top(cam, "topo")

	# Vento: mesmo quadro, 0,6 s de diferença, com o vento de tempestade nas
	# árvores e o céu limpo (a chuva poluiria a diferença).
	if _world.builder.has_method("set_tree_wind"):
		_world.builder.call("set_tree_wind", 0.8)
	_world.atmosphere.set_wind_override(0.0)
	var a := await _shot(cam, Vector3(17.5, 2.0, 5.0), Vector3(21.0, 5.5, -2.1), "vento_a")
	for i in 36:
		await process_frame
	var b := await _shot(cam, Vector3(17.5, 2.0, 5.0), Vector3(21.0, 5.5, -2.1), "vento_b")
	_save_diff(a, b, "vento_diff")
	_world.atmosphere.set_wind_override(-1.0)

	await _weather("night_clear", 22.0)
	await _shot(cam, Vector3(9.0, 1.85, 0.0), Vector3(40.0, 3.5, 0.0), "noite_canteiro")
	await _shot(cam, Vector3(-3.0, 1.7, 18.5), Vector3(5.0, 3.2, 40.0), "noite_rua")
	quit(0)


func _print_cost() -> void:
	var veg := _world.scenario_root.get_node_or_null("Vegetation")
	if veg == null:
		print("custo: nó Vegetation ausente")
		return
	var total := 0
	for c in veg.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var tri := (c as MeshInstance3D).mesh.get_faces().size() / 3
			total += tri
			print("custo: %s = %d triângulos" % [c.name, tri])
	var per := {}
	for t in _world.builder._tree_specs:
		var key := "%s/%s" % [t["context"], t["species"]]
		per[key] = int(per.get(key, 0)) + 1
	var keys := per.keys()
	keys.sort()
	for k in keys:
		print("contagem: %s = %d" % [k, per[k]])
	print("custo: árvores = %d, malhas = %d, total = %d triângulos" % [
		_world.builder.stats.get("trees", 0), veg.get_child_count(), total])


func _weather(id: String, hour: float) -> void:
	_world.atmosphere.set_weather(id, true)
	_world.day_night.set_hour(hour)
	for i in 150:
		await process_frame
	_world.atmosphere.apply_now()


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, shot: String) -> Image:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for i in 10:
		await process_frame
	return await _save(shot)


func _top(cam: Camera3D, shot: String) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 104.0
	cam.global_position = Vector3(0.0, 60.0, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.make_current()
	for i in 10:
		await process_frame
	await _save(shot)


func _save(shot: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out + shot + ".png"
	print("shot: ", path, " err=", img.save_png(path))
	return img


func _save_diff(a: Image, b: Image, shot: String) -> void:
	if a == null or b == null or a.get_size() != b.get_size():
		return
	var w := a.get_width()
	var h := a.get_height()
	var d := Image.create(w, h, false, Image.FORMAT_RGB8)
	var changed := 0
	for y in range(0, h):
		for x in range(0, w):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var dv := (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			if dv > 0.02:
				changed += 1
			d.set_pixel(x, y, Color(dv * 4.0, dv * 4.0, dv * 4.0))
	var path := _out + shot + ".png"
	print("shot: ", path, " err=", d.save_png(path), " pixels alterados=", changed)
