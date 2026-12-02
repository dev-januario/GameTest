extends Node3D
class_name RegionManager
## Streaming de regiões (chunks) conforme a proximidade do jogador.
##
## Comportamento:
##  - carrega os chunks dentro de `load_radius_chunks` do chunk do jogador;
##  - descarrega os que passam de `load_radius + unload_margin` (histerese,
##    evitando vai-e-vem na borda);
##  - cria no máximo N nós por frame (orçamento), espalhando o custo;
##  - mantém só o chunk do jogador e vizinhos com colisão ativa;
##  - aplica HLOD: chunks distantes são construídos sem detalhe.
##
## Nunca carrega a cidade inteira: 10000 x 8000 m viram 1280 chunks e apenas
## 9 ficam ativos por padrão.

signal chunk_loaded(index: Vector2i)
signal chunk_unloaded(index: Vector2i)
signal streaming_stats_changed(active: int, total: int)

@export var config: CityConfig
@export var auto_start: bool = true

var data: CityMapData
var kit: CityKit

var _player: Node3D
var _active: Dictionary = {}          # Vector2i -> CityChunk
var _queue: Array[Vector2i] = []
var _last_center: Vector2i = Vector2i(-9999, -9999)
var _chunks_root: Node3D
var _collision_radius: int = 1
var _hlod_distance: float = 900.0


func setup(city_data: CityMapData, city_config: CityConfig) -> void:
	data = city_data
	config = city_config
	_collision_radius = config.collision_radius_chunks
	_hlod_distance = config.hlod_distance
	kit = CityKit.new()
	kit.ensure_built()
	if _chunks_root == null:
		_chunks_root = Node3D.new()
		_chunks_root.name = "Chunks"
		add_child(_chunks_root)


func _ready() -> void:
	if auto_start:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		set_process(true)


func _process(_delta: float) -> void:
	_tick()


## Executa um passo de streaming (chamado por frame; também usável em testes).
func _tick() -> void:
	if data == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return

	var center := data.chunk_index_at(Vector2(_player.global_position.x, _player.global_position.z))
	if center != _last_center:
		_last_center = center
		_recompute_desired(center)

	_process_queue()
	_update_collision_radius(center)


## Calcula quais chunks deveriam estar ativos e descarrega os excedentes.
func _recompute_desired(center: Vector2i) -> void:
	var radius := config.load_radius_chunks
	var wanted := {}
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var idx := center + Vector2i(dx, dz)
			if idx.x < 0 or idx.y < 0 or idx.x >= data.chunks_x() or idx.y >= data.chunks_z():
				continue
			wanted[idx] = true

	# Descarrega com margem de histerese.
	var keep_radius := radius + config.unload_margin_chunks
	var to_unload: Array[Vector2i] = []
	for idx in _active.keys():
		var dist := maxi(absi(int(idx.x) - center.x), absi(int(idx.y) - center.y))
		if dist > keep_radius:
			to_unload.append(idx)
	for idx in to_unload:
		_unload_chunk(idx)

	# Enfileira os que faltam, do mais próximo para o mais distante.
	_queue.clear()
	for idx in wanted.keys():
		if _active.has(idx):
			continue
		_queue.append(idx)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())

	# Respeita o teto de chunks ativos.
	while _active.size() + _queue.size() > config.max_active_chunks and _queue.size() > 0:
		_queue.pop_back()


func _process_queue() -> void:
	if _queue.is_empty():
		return
	var center := _last_center
	# Carrega até 2 chunks por frame: o custo de gerar geometria é espalhado.
	var loaded_now := 0
	while not _queue.is_empty() and loaded_now < 2:
		var idx: Vector2i = _queue.pop_front()
		if _active.has(idx):
			continue
		_load_chunk(idx, center)
		loaded_now += 1


func _load_chunk(idx: Vector2i, center: Vector2i) -> void:
	var dist := maxi(absi(idx.x - center.x), absi(idx.y - center.y))
	# HLOD: só o chunk do jogador e vizinhos recebem detalhe.
	var want_detail := dist <= 1
	var chunk := CityChunk.new()
	_chunks_root.add_child(chunk)
	chunk.build(data, idx, kit, want_detail)
	_active[idx] = chunk
	chunk_loaded.emit(idx)
	streaming_stats_changed.emit(_active.size(), data.chunk_count())


func _unload_chunk(idx: Vector2i) -> void:
	var chunk: CityChunk = _active.get(idx)
	if chunk == null:
		return
	_active.erase(idx)
	chunk.queue_free()
	chunk_unloaded.emit(idx)
	streaming_stats_changed.emit(_active.size(), data.chunk_count())


## Liga/desliga a colisão conforme a distância ao jogador.
func _update_collision_radius(center: Vector2i) -> void:
	for idx in _active.keys():
		var chunk: CityChunk = _active[idx]
		var dist := maxi(absi(int(idx.x) - center.x), absi(int(idx.y) - center.y))
		var want := dist <= _collision_radius
		var body: Node = chunk.get_node_or_null("Collision")
		if body != null:
			body.process_mode = Node.PROCESS_MODE_INHERIT
			(body as CollisionObject3D).collision_layer = 1 if want else 0


# ------------------------------------------------------------- API -------

func active_count() -> int:
	return _active.size()


func total_chunks() -> int:
	return data.chunk_count() if data != null else 0


func active_indices() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for idx in _active.keys():
		out.append(idx)
	return out


func is_loaded(idx: Vector2i) -> bool:
	return _active.has(idx)


## Força a atualização imediata (usado em testes e teleporte de depuração).
func force_update() -> void:
	if data == null or _player == null:
		return
	var center := data.chunk_index_at(Vector2(_player.global_position.x, _player.global_position.z))
	_last_center = center
	_recompute_desired(center)
	_process_queue()
	_update_collision_radius(center)


## Carrega tudo o que está na fila (para testes determinísticos).
func flush() -> void:
	var guard := 0
	while not _queue.is_empty() and guard < 500:
		_process_queue()
		guard += 1


func stats() -> Dictionary:
	var buildings := 0
	var collisions := 0
	for idx in _active.keys():
		var s: Dictionary = (_active[idx] as CityChunk).stats()
		buildings += int(s.get("buildings", 0))
		collisions += int(s.get("collisions", 0))
	return {
		"active": _active.size(),
		"total": total_chunks(),
		"queued": _queue.size(),
		"buildings": buildings,
		"collisions": collisions,
	}