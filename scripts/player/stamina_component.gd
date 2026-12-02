extends Node
class_name StaminaComponent
## Resistência física independente (stamina).
##
## Só é responsável por guardar o valor, consumir, regenerar e avisar quando
## esgota/recupera. Não conhece estados de movimentação — quem chama decide
## quando consumir ou regenerar.

signal stamina_changed(current: float, maximum: float)
signal exhausted()
signal recovered()

## Resistência máxima. O PlayerController ajusta conforme o condicionamento.
@export var max_stamina: float = 100.0
## Recuperação por segundo em repouso.
@export var regen_rest: float = 7.0
## Recuperação por segundo caminhando.
@export var regen_walk: float = 3.0
## Atraso (s) após gastar resistência antes de começar a regenerar.
@export var regen_delay: float = 2.0
## Fração de resistência considerada "recuperado" para sair da exaustão.
@export var recover_threshold_ratio: float = 0.15

var current: float = 100.0
var _time_since_spend: float = 0.0
var _is_exhausted: bool = false


func _ready() -> void:
	current = max_stamina


## Define o máximo (chamado quando o condicionamento muda).
func set_max(value: float) -> void:
	var new_max := maxf(1.0, value)
	if is_equal_approx(new_max, max_stamina):
		return
	max_stamina = new_max
	if current > max_stamina:
		current = max_stamina
	stamina_changed.emit(current, max_stamina)


## Força o valor atual (usado em testes e eventos de jogo).
func set_current(value: float) -> void:
	var clamped := clampf(value, 0.0, max_stamina)
	if is_equal_approx(clamped, current):
		return
	current = clamped
	if current <= 0.0:
		_mark_exhausted()
	elif _is_exhausted and current / max_stamina >= recover_threshold_ratio:
		_mark_recovered()
	stamina_changed.emit(current, max_stamina)


## Consome resistência. Retorna o quanto foi realmente consumido.
func consume(amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var before := current
	current = clampf(current - amount, 0.0, max_stamina)
	_time_since_spend = 0.0
	if current <= 0.0 and not _is_exhausted:
		_mark_exhausted()
	if not is_equal_approx(before, current):
		stamina_changed.emit(current, max_stamina)
	return before - current


## Sinaliza atividade física sem consumir (mantém o atraso de regeneração).
func notify_activity() -> void:
	_time_since_spend = 0.0


## Regenera se o atraso já passou. `multiplier` vem do condicionamento.
func regen(delta: float, walking: bool, multiplier: float = 1.0) -> void:
	_time_since_spend += delta
	if _time_since_spend < regen_delay:
		return
	if current >= max_stamina:
		return
	var rate := (regen_walk if walking else regen_rest) * maxf(0.0, multiplier)
	var before := current
	current = clampf(current + rate * delta, 0.0, max_stamina)
	if not is_equal_approx(before, current):
		stamina_changed.emit(current, max_stamina)
	if _is_exhausted and current / max_stamina >= recover_threshold_ratio:
		_mark_recovered()


## Fração atual (0..1).
func ratio() -> float:
	return clampf(current / maxf(max_stamina, 0.001), 0.0, 1.0)


func is_exhausted() -> bool:
	return _is_exhausted


## True se há resistência suficiente para o custo informado.
func can_afford(cost: float) -> bool:
	return current >= cost


func _mark_exhausted() -> void:
	_is_exhausted = true
	exhausted.emit()


func _mark_recovered() -> void:
	_is_exhausted = false
	recovered.emit()