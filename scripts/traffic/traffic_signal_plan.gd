extends RefCounted
class_name TrafficSignalPlan
## Plano de tempos de UM cruzamento semaforizado (função pura do tempo).
##
## Como num controlador real (MBST Vol. V — Sinalização Semafórica), todas as
## cabeças do cruzamento seguem UM ciclo. Cada GRUPO semafórico (ex.: A =
## avenida, B = rua transversal) tem seu ESTÁGIO, um depois do outro:
##
##     estágio do grupo g = verde_g + amarelo + vermelho geral
##
## Enquanto um grupo está no verde/amarelo, todos os outros estão no vermelho;
## o "vermelho geral" (todos vermelhos) separa um estágio do próximo para o
## último veículo que entrou no amarelo liberar o cruzamento. Grupos
## conflitantes, portanto, NUNCA têm verde ou amarelo juntos — por construção.
##
## O vermelho de cada grupo não é configurável: é o resto do ciclo.
## Padrão (D2): verde 30 s, amarelo 5 s, vermelho geral 2 s ->
## ciclo 74 s e vermelho de 39 s por grupo.
##
## `state_at(t, g)` depende só de `t mod ciclo`: não há estado acumulado que
## possa derivar entre cabeças.

enum Aspect { RED, AMBER, GREEN }

const DEFAULT_GREEN := 30.0
const DEFAULT_AMBER := 5.0
const DEFAULT_ALL_RED := 2.0
## O temporizador tem dois dígitos.
const MAX_DISPLAY := 99

## Verde de cada grupo (um estágio por grupo, na ordem do índice).
var greens: PackedFloat64Array = PackedFloat64Array([DEFAULT_GREEN, DEFAULT_GREEN])
var amber: float = DEFAULT_AMBER
var all_red: float = DEFAULT_ALL_RED
## Deslocamento do início do ciclo (reservado para "onda verde" entre
## cruzamentos; não usado nesta change).
var offset: float = 0.0


func configure(group_greens: Array, amber_seconds: float, all_red_seconds: float,
		cycle_offset: float = 0.0) -> TrafficSignalPlan:
	greens = PackedFloat64Array()
	for g in group_greens:
		greens.append(maxf(0.1, float(g)))
	amber = maxf(0.0, amber_seconds)
	all_red = maxf(0.0, all_red_seconds)
	offset = cycle_offset
	return self


func group_count() -> int:
	return greens.size()


func stage_length(group: int) -> float:
	return greens[group] + amber + all_red


func cycle_length() -> float:
	var total := 0.0
	for g in group_count():
		total += stage_length(g)
	return total


## Início do estágio (verde) do grupo dentro do ciclo.
func stage_start(group: int) -> float:
	var start := 0.0
	for g in group:
		start += stage_length(g)
	return start


## Duração do vermelho do grupo = tudo o que não é o seu verde + amarelo.
func red_length(group: int) -> float:
	return cycle_length() - greens[group] - amber


## Posição do grupo dentro do seu próprio ciclo (0 = início do verde).
func local_time(t: float, group: int) -> float:
	return fposmod(t - offset - stage_start(group), cycle_length())


## Estado do grupo no instante `t` (segundos do controlador):
## `{"aspect": Aspect, "remaining": segundos até trocar de aspecto}`.
## No vermelho, `remaining` é o tempo até o PRÓXIMO VERDE.
func state_at(t: float, group: int) -> Dictionary:
	var local := local_time(t, group)
	var green := greens[group]
	if local < green:
		return {"aspect": Aspect.GREEN, "remaining": green - local}
	if local < green + amber:
		return {"aspect": Aspect.AMBER, "remaining": green + amber - local}
	return {"aspect": Aspect.RED, "remaining": cycle_length() - local}


## Número mostrado no temporizador: segundos restantes arredondados para cima,
## limitado a dois dígitos.
func display_seconds(remaining: float) -> int:
	return clampi(ceili(remaining - 0.000001), 0, MAX_DISPLAY)


static func aspect_name(aspect: int) -> String:
	match aspect:
		Aspect.RED:
			return "VERMELHO"
		Aspect.AMBER:
			return "AMARELO"
		Aspect.GREEN:
			return "VERDE"
	return "?"
