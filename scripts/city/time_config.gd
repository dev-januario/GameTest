extends Resource
class_name TimeConfig
## Configuração central da escala de tempo do jogo.
##
## Ponto único de verdade para a passagem do tempo. A conversão atual é:
##
##   2 s reais = 1 minuto de jogo
##   12 s reais = 6 minutos de jogo
##   2 min reais = 1 hora de jogo
##   48 min reais = 24 h de jogo (dia completo)
##
## Nenhum outro módulo deve definir a velocidade do relógio: todos leem
## `hours_per_real_second()` / `game_minutes_per_real_second()` daqui.
##
## Crie uma instância com `TimeConfig.default()` ou use o recurso
## `res://resources/time_config.tres` (atribuído ao CityWorld).

@export_group("Escala")
## Segundos reais necessários para avançar 1 minuto dentro do jogo.
@export var real_seconds_per_game_minute: float = 2.0
## Horas de jogo em um dia completo (24 h => ciclo dia/noite padrão).
@export var day_hours: float = 24.0

@export_group("Início")
## Hora do dia (0..24) em que o relógio começa.
@export var start_hour: float = 9.0
## Se o relógio avança sozinho ao iniciar. A tecla N alterna em tempo real.
@export var auto_advance: bool = true

@export_group("Robustez")
## Maior passo de tempo aceito em um único frame, em segundos reais.
##
## Evita saltos grandes de horário após o jogo ficar suspenso, perder o foco
## ou sofrer uma travada longa. Não afeta o comportamento normal (60 FPS usa
## passos de ~0,016 s). `advance_real_seconds()` ignora este limite, pois é
## usado por testes e por restauração determinística.
@export var max_frame_step_seconds: float = 1.0


## Minutos de jogo que passam a cada segundo real.
func game_minutes_per_real_second() -> float:
	return 1.0 / maxf(0.001, real_seconds_per_game_minute)


## Horas de jogo que passam a cada segundo real.
func hours_per_real_second() -> float:
	return 1.0 / maxf(0.001, real_seconds_per_game_minute * 60.0)


## Duração de um dia completo em segundos reais (24 h de jogo => 2.880 s).
func day_length_real_seconds() -> float:
	return maxf(0.001, day_hours) * 60.0 * maxf(0.001, real_seconds_per_game_minute)


static func default() -> TimeConfig:
	return TimeConfig.new()
