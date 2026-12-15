extends SceneTree
## Capturas do MINIMAPA e do MAPA COMPLETO (change `redesign-minimap-and-world-map`).
##
##   mini_avenida_leste   no leito da avenida, olhando para leste
##   mini_avenida_norte   no mesmo ponto, olhando para norte (−Z)
##   mini_cruzamento      no cruzamento central, olhando para norte
##   mini_borda           perto da borda oeste do cenário, olhando para oeste
##   mini_rota_parado     rota até a Praça Norte, parado no início
##   mini_rota_andando    rota ativa, 12 m adiante no caminho
##   mini_rota_correndo   rota ativa, com a velocidade de corrida (zoom maior)
##   mapa_sem_rota        mapa completo (M) sem destino
##   mapa_com_rota        mapa completo com a rota até a Praça Norte
##
## Cada quadro do minimapa salva a tela inteira (`*_tela.png`) e o recorte do
## minimapa ampliado 2× (`*.png`). O jogador fica parado (sem física) e uma
## câmera própria imita a câmera do jogo atrás dele.
##
## Uso (precisa de display; não funciona em --headless):
##   godot --path . --script tools/capture_maps.gd -- --out=docs/capturas/mapas/depois/

var _out := "docs/capturas/mapas/depois/"
var _world: ScenarioWorld
var _hud: Node
var _player: Node3D
var _cam: Camera3D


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
	_hud = main.get_node_or_null("HUD")
	# Espera a HUD ligar minimapa/GPS ao mundo.
	guard = 0
	while guard < 300 and not bool(_hud.get("_map_ready")):
		await process_frame
		guard += 1
	_player = root.get_tree().get_first_node_in_group("player") as Node3D
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_world.atmosphere.set_manual(true)
	_world.atmosphere.set_weather("clear", true)
	_world.day_night.set_hour(11.0)
	for i in 60:
		await process_frame
	_world.atmosphere.apply_now()

	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.near = 0.05
	_cam.far = 500.0
	root.add_child(_cam)

	var east := -PI * 0.5
	var north := 0.0
	var west := PI * 0.5
	await _mini(Vector3(-25.0, 0.1, -6.0), east, "mini_avenida_leste")
	await _mini(Vector3(-25.0, 0.1, -6.0), north, "mini_avenida_norte")
	await _mini(Vector3(-2.5, 0.1, 2.5), north, "mini_cruzamento")
	await _mini(Vector3(-42.0, 0.1, -6.0), west, "mini_borda")

	# Rota até a Praça Norte (fim da rua em +Z).
	var poi := _find_poi("Praça Norte")
	var start := Vector3(-16.0, 0.1, 6.0)
	_place(start, east)
	for i in 5:
		await process_frame
	var gps: GpsRouter = _hud.get("_gps")
	if gps != null and not poi.is_empty():
		gps.set_destination(_player.global_position, poi)
	await _mini(start, east, "mini_rota_parado")
	await _mini(Vector3(-4.0, 0.1, 6.0), east, "mini_rota_andando")
	var minimap := _hud.get_node_or_null("Root/Minimap")
	if minimap != null and "speed_override" in minimap:
		minimap.set("speed_override", 6.5)
		for i in 150:
			await process_frame
	await _mini(Vector3(-4.0, 0.1, 6.0), east, "mini_rota_correndo")
	if minimap != null and "speed_override" in minimap:
		minimap.set("speed_override", -1.0)

	# Mapa completo.
	var full_map = _hud.get("_full_map")
	if full_map != null:
		full_map.call("open")
		for i in 20:
			await process_frame
		await _save_full("mapa_com_rota")
		full_map.call("close")
		if gps != null:
			gps.clear()
		for i in 5:
			await process_frame
		full_map.call("open")
		for i in 20:
			await process_frame
		await _save_full("mapa_sem_rota")
		# Cartão do lugar (zoom alto) e destino livre.
		var praca := _find_poi("Praça Norte")
		if not praca.is_empty():
			var pp: Vector3 = praca["pos"]
			full_map.call("_zoom_by", 4.0)
			full_map.call("finish_zoom")
			full_map.set("_view_center", Vector2(pp.x, pp.z))
			full_map.call("_pan_screen", Vector2.ZERO)
			full_map.call("select_poi", praca)
			for i in 6:
				await process_frame
			await _save_full("mapa_cartao")
			full_map.call("confirm_destination")
			for i in 6:
				await process_frame
			await _save_full("mapa_destino_cartao")
			full_map.call("handle_key", KEY_HOME)
			full_map.call("mark_free_destination", Vector2(-30.0, -20.0))
			for i in 6:
				await process_frame
			await _save_full("mapa_destino_livre")
			# Curva à esquerda a partir da faixa externa: troca de faixa e curva na pista.
			var gps2: GpsRouter = _hud.get("_gps")
			gps2.set_destination(Vector3(-40.0, 0.1, 12.1), {"name": "Teste", "pos": Vector3(0.0, 0.0, -42.0)})
			for i in 6:
				await process_frame
			await _save_full("mapa_rota_esquerda")
			# LUGARES: busca filtrando a lista (sem acento/caixa).
			var search := full_map.find_child("PlacesSearch", true, false) as LineEdit
			if search != null:
				search.text = "praca n"
				search.text_changed.emit(search.text)
				for i in 4:
					await process_frame
				await _save_full("mapa_lugares_busca")
				search.text = ""
				search.text_changed.emit(search.text)
			# Janela pequena (coluna estreita) e muito pequena (faixa inferior).
			for sz in [Vector2(800, 480), Vector2(600, 520)]:
				full_map.size = sz
				full_map.call("_recompute_layout")
				for i in 6:
					await process_frame
				await _save_full("mapa_%dx%d" % [int(sz.x), int(sz.y)])
			full_map.size = get_root().get_visible_rect().size
			full_map.call("_recompute_layout")
		full_map.call("close")
	quit(0)


func _find_poi(poi_name: String) -> Dictionary:
	for poi in _world.data.pois:
		if String(poi.get("name", "")) == poi_name:
			return poi
	return {}


## Põe o jogador em `pos` virado para `yaw` (frente = −Z girado) e a câmera
## atrás dele olhando para a mesma direção.
func _place(pos: Vector3, yaw: float) -> void:
	_player.global_position = pos
	var visual := _player.get_node_or_null("Visual") as Node3D
	if visual != null:
		visual.global_rotation = Vector3(0.0, yaw, 0.0)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	_cam.global_position = pos - fwd * 4.0 + Vector3(0.0, 2.2, 0.0)
	_cam.look_at(pos + fwd * 6.0 + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_cam.make_current()


func _mini(pos: Vector3, yaw: float, shot: String) -> void:
	_place(pos, yaw)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(_out + shot + "_tela.png")
	var minimap := _hud.get_node_or_null("Root/Minimap") as Control
	if minimap == null:
		return
	var scale := Vector2(img.get_size()) / root.get_visible_rect().size
	var r := minimap.get_global_rect()
	var pad := 14.0
	var crop := Rect2i(Vector2i((r.position - Vector2(pad, pad)) * scale),
		Vector2i((r.size + Vector2(pad, pad) * 2.0) * scale))
	crop = crop.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var sub := img.get_region(crop)
	sub.resize(sub.get_width() * 2, sub.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	var path := _out + shot + ".png"
	print("shot: ", path, " err=", sub.save_png(path))


func _save_full(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out + shot + ".png"
	print("shot: ", path, " err=", img.save_png(path))
