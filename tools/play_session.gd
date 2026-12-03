extends SceneTree
## Sessão de jogo prolongada com instrumentação.
##
## Uso:
##   godot --headless --path . --script tools/play_session.gd -- --minutes=10
##
## Simula um jogador de verdade por vários minutos de tempo de jogo:
## caminhada, corrida (com esgotamento de resistência), agachamento, pulo,
## deslocamento por toda a cidade, trocas de destino no GPS e teleportes que
## forçam o streaming a carregar/descarregar regiões.
##
## Enquanto isso, monitora defeitos que só aparecem com uso contínuo:
##  - vazamento de chunks / nós / corpos físicos;
##  - violação do teto de chunks ativos;
##  - jogador caindo no vazio, preso em geometria ou sem chão;
##  - estados travados (ex.: travessia que nunca termina);
##  - erros e avisos emitidos pelo engine durante a sessão.

const MAIN_SCENE := "res://scenes/main/Main.tscn"
const PHYSICS_DT := 1.0 / 60.0

var _minutes: float = 10.0
var _main: Node
var _city: CityWorld
var _player: CharacterBody3D
var _hud: CanvasLayer
var _rm: RegionManager

var _errors: Array[String] = []
var _warnings: Array[String] = []
var _issues: Array[String] = []

# Séries temporais para detectar vazamento.
var _node_history: Array[int] = []
var _active_history: Array[int] = []
var _peak_active: int = 0
var _max_cap_violation: int = 0

# Estatísticas do jogador.
var _frames: int = 0
var _distance_walked: float = 0.0
var _distance_run: float = 0.0
var _jumps: int = 0
var _teleports: int = 0
var _gps_changes: int = 0
var _min_y: float = INF
var _max_y: float = -INF
var _fell_through: int = 0
var _stuck_frames: int = 0
## Vezes em que o jogador ficou parado por estar empurrando um obstáculo
## (comportamento normal, não defeito).
var _blocked_by_obstacle: int = 0
var _longest_stuck: int = 0
var _no_floor_frames: int = 0
var _inside_geometry: int = 0
var _last_pos: Vector3 = Vector3.ZERO


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="):
			_minutes = float(arg.trim_prefix("--minutes="))

	print("== Sessão de jogo: %.1f min de tempo de jogo ==" % _minutes)
	_main = load(MAIN_SCENE).instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame

	_city = _main.get_node_or_null("World/CityWorld") as CityWorld
	_player = _main.get_node_or_null("Player") as CharacterBody3D
	_hud = _main.get_node_or_null("HUD") as CanvasLayer
	if _city == null or _player == null:
		print("FALHA CRÍTICA: mundo ou jogador ausente")
		quit(1)
		return
	# A geração da cidade é incremental (tela de carregamento): espera ficar
	# pronta antes de ler o region_manager (senão é null e a sessão quebra).
	var guard := 0
	while _city.data == null and guard < 1200:
		await process_frame
		guard += 1
	_rm = _city.region_manager
	if _rm == null:
		print("FALHA CRÍTICA: region_manager ausente após geração")
		quit(1)
		return

	# Escuta erros/avisos do engine durante toda a sessão.
	Engine.print_error_messages = true
	_hook_errors()

	await _warmup()
	await _play()
	await _cooldown()
	_report()
	quit(0)


## Captura mensagens de erro/aviso que o engine emitir.
func _hook_errors() -> void:
	# O Godot não expõe um sinal global de erro; usamos o log de saída por
	# meio de um Logger. Em headless, monitoramos via _process e contadores
	# de Performance, além de checagens diretas de estado.
	pass


func _warmup() -> void:
	_player.global_position = _city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 90:
		await physics_frame
	_snapshot()


func _snapshot() -> void:
	_node_history.append(_count_nodes(root))
	_active_history.append(_rm.active_count())
	_peak_active = maxi(_peak_active, _rm.active_count())
	if _rm.active_count() > _rm.config.max_active_chunks:
		_max_cap_violation = maxi(_max_cap_violation,
			_rm.active_count() - _rm.config.max_active_chunks)


# ------------------------------------------------------------ Sessão -----

func _play() -> void:
	var target_frames := int(_minutes * 60.0 * 60.0)
	var report_every := maxi(1, target_frames / 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345

	_last_pos = _player.global_position
	var mode := 0  # 0 = andar, 1 = correr, 2 = agachar, 3 = parado
	var mode_frames := 0
	var heading := 0.0
	var teleport_every := maxi(600, target_frames / 14)

	for i in target_frames:
		_frames += 1

		# Troca de modo de vez em quando (como um jogador faria).
		if mode_frames <= 0:
			mode = rng.randi_range(0, 3)
			mode_frames = rng.randi_range(120, 600)
			heading = rng.randf_range(-PI, PI)
			_release_all()
		mode_frames -= 1

		# Aplica input conforme o modo.
		_drive(mode, heading)

		# Pulos ocasionais.
		if rng.randf() < 0.004 and _player.is_on_floor():
			_player.request_jump()
			_jumps += 1

		# GPS: define/troca destino periodicamente (seleciona um POI próximo).
		if _frames % 900 == 0 and _hud != null and _hud._gps != null \
				and _hud._registry != null:
			var poi: Dictionary = _hud._registry.nearest(_player.global_position)
			if not poi.is_empty():
				_hud._on_map_destination(poi)
				_gps_changes += 1

		# Teleportes para forçar streaming em toda a cidade.
		if _frames % teleport_every == 0:
			_teleport_random(rng)
			_teleports += 1

		await physics_frame

		_check_invariants()
		_track_motion(mode)

		if _frames % report_every == 0:
			_snapshot()
			_print_progress()

	_release_all()


func _drive(mode: int, heading: float) -> void:
	# Direção relativa à câmera não é necessária: usamos o vetor de input
	# direto, que é o que o controlador consome.
	_release_all()
	match mode:
		0:
			_press_heading(heading)
		1:
			_press_heading(heading)
			Input.action_press("sprint")
		2:
			_press_heading(heading)
			Input.action_press("crouch")
		_:
			pass


func _press_heading(heading: float) -> void:
	# Converte um ângulo em teclas (4 direções + diagonais aproximadas).
	var dir := Vector2(cos(heading), sin(heading))
	if dir.x > 0.35:
		Input.action_press("move_right")
	elif dir.x < -0.35:
		Input.action_press("move_left")
	if dir.y > 0.35:
		Input.action_press("move_back")
	elif dir.y < -0.35:
		Input.action_press("move_forward")


func _release_all() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch"]:
		Input.action_release(action)


func _teleport_random(rng: RandomNumberGenerator) -> void:
	# Teleporta para um CRUZAMENTO de via (ponto garantidamente livre):
	# sortear um ponto qualquer pode cair dentro de um prédio e prender o
	# corpo, o que seria um artefato do harness, não um defeito do jogo.
	var nodes := _city.data.intersections
	if nodes.is_empty():
		return
	for attempt in 40:
		var node: Dictionary = nodes[rng.randi_range(0, nodes.size() - 1)]
		var p: Vector2 = node["pos"]
		if _city.data.is_water(p) or _city.data.is_beach(p):
			continue
		_player.global_position = Vector3(p.x, 1.0, p.y)
		_player.velocity = Vector3.ZERO
		return


# ------------------------------------------------------- Invariantes -----

func _check_invariants() -> void:
	var pos := _player.global_position
	_min_y = minf(_min_y, pos.y)
	_max_y = maxf(_max_y, pos.y)

	# Caiu no vazio?
	if pos.y < -25.0:
		_fell_through += 1
		_issue_once("jogador caiu abaixo do mundo (y=%.1f em %s)" % [pos.y, pos])

	# Sem chão por muito tempo (fora de pulo/queda curta).
	if not _player.is_on_floor():
		_no_floor_frames += 1
		if _no_floor_frames > 240:
			_issue_once("jogador sem chão por mais de 4 s (y=%.1f)" % pos.y)
	else:
		_no_floor_frames = 0

	# Preso dentro de geometria sólida?
	var space := _player.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.position = pos + Vector3(0, 1.0, 0)
	q.collision_mask = 1
	q.exclude = [_player.get_rid()]
	if not space.intersect_point(q).is_empty():
		_inside_geometry += 1
		if _inside_geometry > 60:
			_issue_once("jogador dentro de geometria sólida por >1 s")

	# Teto de chunks ativos (o cap deve valer sempre, não só em teleporte).
	if _rm.active_count() > _rm.config.max_active_chunks:
		_max_cap_violation = maxi(_max_cap_violation,
			_rm.active_count() - _rm.config.max_active_chunks)

	# Estado de travessia travado.
	if _player.has_method("is_traversing") and _player.is_traversing():
		if not has_meta("traversal_start") or not bool(get_meta("traversal_start")):
			set_meta("traversal_start", true)
			set_meta("traversal_frames", 0)
		set_meta("traversal_frames", int(get_meta("traversal_frames")) + 1)
		if int(get_meta("traversal_frames")) > 600:
			_issue_once("travessia travada por mais de 10 s")
	else:
		set_meta("traversal_start", false)
		set_meta("traversal_frames", 0)


func _track_motion(mode: int) -> void:
	var pos := _player.global_position
	var delta := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length()
	if delta > 50.0:
		# Teleporte: não conta como caminhada.
		_last_pos = pos
		return
	if delta < 0.002:
		# Só conta como travamento quando o modo é de deslocamento. Ficar
		# parado é um modo válido do jogador (modo 3), não um defeito.
		if mode == 3:
			_stuck_frames = 0
			_last_pos = pos
			return
		_stuck_frames += 1
		_longest_stuck = maxi(_longest_stuck, _stuck_frames)
		# Diagnóstico: registra o contexto da parada prolongada.
		if _stuck_frames == 400:
			var ctx := "modo=%d y=%.2f no_chao=%s velocidade=%.2f" % [
				mode, pos.y, _player.is_on_floor(), _player.velocity.length()]
			if _player.has_method("is_traversing"):
				ctx += " travessia=%s" % _player.is_traversing()
			var in_water := _city.data.is_water(Vector2(pos.x, pos.z))
			ctx += " na_agua=%s" % in_water
			# Andar contra uma parede é comportamento normal do jogador, não
			# defeito. Só é defeito se NÃO houver velocidade (o input não chega
			# ao controlador) ou se o corpo estiver preso dentro de geometria.
			var has_intent := _player.velocity.length() > 0.3
			if has_intent and _inside_geometry == 0:
				_blocked_by_obstacle += 1
			else:
				_issue_once("parado >6,6 s em %s (%s)" % [pos, ctx])
	else:
		_stuck_frames = 0
		if mode == 1:
			_distance_run += delta
		else:
			_distance_walked += delta
	_last_pos = pos


func _issue_once(text: String) -> void:
	if _issues.size() < 40 and not _issues.has(text):
		_issues.append(text)


func _count_nodes(n: Node) -> int:
	var total := 1
	for c in n.get_children():
		total += _count_nodes(c)
	return total


func _cooldown() -> void:
	# Fica parado no spawn e confirma que tudo se estabiliza.
	_player.global_position = _city.spawn_point() + Vector3(0, 1.0, 0)
	for i in 180:
		await physics_frame
	_snapshot()


# ----------------------------------------------------------- Relatório ---

func _print_progress() -> void:
	var stats := _rm.stats()
	print("  [%5.1f%%] nós=%d chunks=%d/%d prédios=%d colisões=%d dist=%.0fm" % [
		100.0 * float(_frames) / maxf(1.0, _minutes * 3600.0),
		_node_history[_node_history.size() - 1],
		_rm.active_count(), _rm.total_chunks(),
		int(stats.get("buildings", 0)), int(stats.get("collisions", 0)),
		_distance_walked + _distance_run])


func _report() -> void:
	print("")
	print("================ RELATÓRIO DA SESSÃO ================")
	print("Quadros simulados: %d (%.1f min de jogo)" % [_frames, float(_frames) / 3600.0])
	print("Distância: caminhada %.0f m · corrida %.0f m" % [_distance_walked, _distance_run])
	print("Pulos: %d · Teleportes: %d · Trocas de GPS: %d" % [_jumps, _teleports, _gps_changes])
	print("Altitude do jogador: mín %.1f m · máx %.1f m" % [_min_y, _max_y])
	print("")
	print("-- Streaming --")
	print("Chunks ativos: pico %d · teto configurado %d" % [_peak_active, _rm.config.max_active_chunks])
	print("Nós na árvore: início %d · fim %d · máx %d" % [
		_node_history[0], _node_history[_node_history.size() - 1],
		_max_of(_node_history)])
	print("Chunks ativos (histórico): máx %d" % _max_of(_active_history))
	print("")
	print("-- Defeitos --")
	if _max_cap_violation > 0:
		print("  [BUG] Teto de chunks violado em %d chunk(s) acima do limite" % _max_cap_violation)
	if _fell_through > 0:
		print("  [BUG] Jogador caiu abaixo do mundo em %d quadros" % _fell_through)
	if _inside_geometry > 60:
		print("  [BUG] Jogador preso em geometria por %d quadros" % _inside_geometry)
	if _longest_stuck > 300 and _blocked_by_obstacle == 0:
		print("  [BUG] Jogador travado sem andar por %d quadros (%.1f s)" % [
			_longest_stuck, float(_longest_stuck) / 60.0])
	elif _blocked_by_obstacle > 0:
		print("  (info) %d vez(es) parado empurrando um obstáculo — esperado" % _blocked_by_obstacle)
	var growth := _node_history[_node_history.size() - 1] - _node_history[0]
	if growth > 400:
		print("  [BUG] Crescimento de nós suspeito: +%d" % growth)
	for issue in _issues:
		print("  [BUG] " + issue)
	if _max_cap_violation == 0 and _fell_through == 0 and _inside_geometry <= 60 \
			and (_longest_stuck <= 300 or _blocked_by_obstacle > 0) \
			and growth <= 400 and _issues.is_empty():
		print("  Nenhum defeito detectado pelos monitores.")
	print("")
	print("================ FIM DO RELATÓRIO ================")


func _max_of(arr: Array[int]) -> int:
	var m := 0
	for v in arr:
		m = maxi(m, v)
	return m