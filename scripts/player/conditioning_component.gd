extends Node
class_name ConditioningComponent
## Condicionamento físico permanente (0..100).
##
## Evolui com atividade física real. Usa retornos decrescentes para que o
## valor máximo seja alcançado muito lentamente. Expõe uma API simples para
## futuras atividades (academia, exercícios, missões).

signal conditioning_changed(value: float)

## Valor atual, de 0 a 100.
@export_range(0.0, 100.0, 0.1) var conditioning: float = 0.0
## Ganho base por segundo de atividade plena.
@export var gain_rate: float = 1.1
## Expoente dos retornos decrescentes (quanto maior, mais devagar no topo).
@export var diminishing_exponent: float = 1.4

## Bônus de resistência máxima no condicionamento 100.
@export var stamina_bonus: float = 50.0
## Bônus de recuperação no condicionamento 100 (fração).
@export var regen_bonus: float = 0.5
## Bônus de velocidade de corrida no condicionamento 100 (fração).
@export var run_speed_bonus: float = 0.12
## Desconto no custo de escalada no condicionamento 100 (fração).
@export var climb_discount_amount: float = 0.30


## Registra atividade física contínua.
## `activity` é o equivalente em segundos de esforço pleno (normalmente delta).
## `weight` escala a intensidade (ex.: correr pesa mais que caminhar).
func add_activity(activity: float, weight: float = 1.0) -> void:
	if activity <= 0.0 or weight <= 0.0:
		return
	if conditioning >= 100.0:
		return
	var room := clampf(1.0 - conditioning / 100.0, 0.0, 1.0)
	var factor := pow(room, diminishing_exponent)
	var gain := gain_rate * weight * activity * factor
	if gain <= 0.0:
		return
	_set_conditioning(conditioning + gain)


## API para atividades pontuais (academia, exercícios, missões).
## `points` é a quantidade de progresso bruto a somar.
func add_exercise(points: float) -> void:
	if points <= 0.0:
		return
	add_activity(points / maxf(gain_rate, 0.001), 1.0)


## Define o condicionamento (usado em testes e saves).
func set_conditioning(value: float) -> void:
	_set_conditioning(clampf(value, 0.0, 100.0))


func stamina_max_bonus() -> float:
	return stamina_bonus * (conditioning / 100.0)


func regen_multiplier() -> float:
	return 1.0 + regen_bonus * (conditioning / 100.0)


func run_speed_multiplier() -> float:
	return 1.0 + run_speed_bonus * (conditioning / 100.0)


func climb_cost_discount() -> float:
	return climb_discount_amount * (conditioning / 100.0)


func _set_conditioning(value: float) -> void:
	var clamped := clampf(value, 0.0, 100.0)
	if is_equal_approx(clamped, conditioning):
		return
	conditioning = clamped
	conditioning_changed.emit(conditioning)