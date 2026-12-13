extends Node
class_name TrafficSignalController
## Controlador de UM cruzamento: o único relógio de todos os seus semáforos.
##
## As cabeças (`TrafficSignalHead`) não têm timer próprio: registram-se aqui
## com o seu grupo e recebem o aspecto calculado pelo `TrafficSignalPlan` a
## partir de `time`. Duas cabeças do mesmo grupo, portanto, mostram sempre a
## mesma cor e o mesmo número, e grupos conflitantes nunca abrem juntos.
##
## Base de tempo (D4): segundos REAIS (`_process`), multiplicados por `speed`.
## Não usa o relógio do jogo (lá 30 s de jogo = 1 s real).

signal aspect_changed(group: int, aspect: int)
## Emitido quando o número do temporizador de um grupo muda.
signal countdown_changed(group: int, value: int)

@export var green_seconds: float = TrafficSignalPlan.DEFAULT_GREEN
@export var amber_seconds: float = TrafficSignalPlan.DEFAULT_AMBER
@export var all_red_seconds: float = TrafficSignalPlan.DEFAULT_ALL_RED
@export_range(2, 4) var group_count: int = 2
## Verde de cada grupo, na ordem dos estágios (ex.: `[30, 20, 20]` = avenida,
## rua norte, rua sul). Quando definido, substitui `green_seconds × group_count`.
@export var group_greens: PackedFloat64Array = PackedFloat64Array():
	set(value):
		group_greens = value
		if plan != null:
			configure(_build_plan())
## Multiplicador do tempo (vitrine: 1×, 5×, 20×).
@export var speed: float = 1.0
@export var paused: bool = false
## No amarelo, mostra a contagem em dígitos âmbar (padrão da spec). Falso =
## temporizador apagado no amarelo, como em alguns aparelhos reais.
@export var show_amber_countdown: bool = true

var plan: TrafficSignalPlan
## Segundos do controlador desde o início do ciclo.
var time: float = 0.0

## Cabeças registradas, por grupo.
var _heads: Array = []
var _aspect := PackedInt32Array()
var _display := PackedInt32Array()
## Material do mostrador, um por grupo (D8): todas as cabeças do grupo apontam
## para ele, então o número é atualizado uma vez por grupo.
var _countdown: Array[ShaderMaterial] = []


## O plano é criado sob demanda (no `_ready` ou na primeira consulta), depois
## que os `@export` da cena já foram aplicados.
func _ready() -> void:
	_ensure_plan()


func _process(delta: float) -> void:
	advance(delta)


## Troca o plano (ex.: tempos diferentes por cruzamento) e reaplica o estado.
func configure(new_plan: TrafficSignalPlan) -> void:
	plan = new_plan
	_resize_groups()
	_refresh(true)


## Avança `real_delta` segundos reais (× `speed`), exceto se pausado.
func advance(real_delta: float) -> void:
	_ensure_plan()
	if paused:
		return
	time += real_delta * speed
	_refresh(false)


## Põe o relógio num instante qualquer (testes, capturas). Como o estado é
## função do tempo, pular para frente ou para trás nunca deixa nada "no meio".
func set_time(t: float) -> void:
	_ensure_plan()
	time = t
	_refresh(false)


func aspect(group: int) -> int:
	_ensure_plan()
	return plan.state_at(time, group)["aspect"]


func remaining(group: int) -> float:
	_ensure_plan()
	return plan.state_at(time, group)["remaining"]


## Número do temporizador do grupo (segundos restantes, arredondados para cima).
func display_value(group: int) -> int:
	return plan.display_seconds(remaining(group))


## Plano em uso (criado na hora se ainda não existir).
func get_plan() -> TrafficSignalPlan:
	_ensure_plan()
	return plan


## Posição dentro do ciclo, em segundos (para a HUD).
func cycle_time() -> float:
	_ensure_plan()
	return fposmod(time - plan.offset, plan.cycle_length())


func register_head(head: Object, group: int) -> void:
	_ensure_plan()
	group = clampi(group, 0, plan.group_count() - 1)
	if not _heads[group].has(head):
		_heads[group].append(head)
	head.set_countdown_material(_countdown[group])
	head.apply_aspect(aspect(group))


## Material do temporizador do grupo (compartilhado pelas cabeças do grupo).
func countdown_material(group: int) -> ShaderMaterial:
	_ensure_plan()
	return _countdown[group]


func unregister_head(head: Object) -> void:
	for list in _heads:
		list.erase(head)


func heads_in_group(group: int) -> Array:
	_ensure_plan()
	return _heads[group]


func _ensure_plan() -> void:
	if plan == null:
		plan = _build_plan()
		_resize_groups()
		_refresh(true)


func _build_plan() -> TrafficSignalPlan:
	var greens := []
	if group_greens.size() >= 2:
		for g in group_greens:
			greens.append(g)
	else:
		for g in group_count:
			greens.append(green_seconds)
	return TrafficSignalPlan.new().configure(greens, amber_seconds, all_red_seconds)


func _resize_groups() -> void:
	var n := plan.group_count()
	while _heads.size() < n:
		_heads.append([])
	_heads.resize(n)
	_aspect.resize(n)
	_display.resize(n)
	while _countdown.size() < n:
		_countdown.append(TrafficSignalKit.new_countdown_material())
	_countdown.resize(n)


## Atualiza só o que mudou: cor (cabeças) e número do temporizador.
func _refresh(force: bool) -> void:
	for g in plan.group_count():
		var st := plan.state_at(time, g)
		var a: int = st["aspect"]
		var shown := plan.display_seconds(st["remaining"])
		if force or a != _aspect[g]:
			_aspect[g] = a
			for head in _heads[g]:
				head.apply_aspect(a)
			var mat := _countdown[g]
			mat.set_shader_parameter("digit_color", TrafficSignalKit.digit_color(a))
			mat.set_shader_parameter("lit",
					show_amber_countdown or a != TrafficSignalPlan.Aspect.AMBER)
			if not force:
				aspect_changed.emit(g, a)
		if force or shown != _display[g]:
			_display[g] = shown
			_countdown[g].set_shader_parameter("value", shown)
			if not force:
				countdown_changed.emit(g, shown)
