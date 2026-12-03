extends Resource
class_name MovementConfig
## Configuração central de movimentação.
##
## Ponto único de verdade para velocidades, aceleração, resistência e limites
## de transposição. Nenhuma velocidade deve ficar espalhada pelo código: tudo
## que é ajustável vive aqui (ou nos componentes, que também são exportados).
##
## Crie uma instância com `MovementConfig.default()` ou deixe o
## PlayerController criar uma automaticamente quando `config` estiver vazio.

@export_group("Caminhada")
## Caminhada lenta (m/s). Reservado para analógico/uso futuro; no teclado a
## marcha lenta acessível é a furtiva (Alt), em speed_stealth.
@export var speed_walk_slow: float = 1.5
## Caminhada normal (m/s). Marcha padrão com WASD.
@export var speed_walk_normal: float = 2.5
## Caminhada rápida (m/s). Reservado para uso futuro.
@export var speed_walk_fast: float = 3.2
## Caminhada furtiva, sem agachar (m/s).
@export var speed_stealth: float = 1.0
## Caminhada agachada (m/s).
@export var speed_crouch: float = 1.8
## Caminhada agachada rápida (m/s).
@export var speed_crouch_fast: float = 2.2
## Caminhada furtiva agachada (m/s).
@export var speed_stealth_crouch: float = 0.7

@export_group("Corrida")
## Corrida leve (m/s). Reservado para uso futuro.
@export var speed_run_light: float = 4.2
## Corrida normal (m/s). Corrida padrão (Shift).
@export var speed_run_normal: float = 5.5
## Corrida intensa (m/s). Reservado para uso futuro.
@export var speed_run_intense: float = 6.5

@export_group("Aceleração")
## Quão rápido a velocidade horizontal se aproxima do alvo (m/s²).
@export var acceleration: float = 16.0
## Quão rápido a velocidade horizontal cai quando não há input (m/s²).
@export var deceleration: float = 22.0
## Fração do controle aplicada no ar (0..1).
@export var air_control: float = 0.35
## Quão rápido o personagem gira para a direção em que anda (rad/s de blend).
@export var turn_speed: float = 12.0

@export_group("Pulo")
## Altura aproximada do pulo parado (m).
@export var jump_height: float = 1.05
## Tempo de "coyote" após sair da borda em que ainda se pode pular (s).
@export var coyote_time: float = 0.10
## Tempo de buffer para o input de pulo antes de tocar o chão (s).
@export var jump_buffer_time: float = 0.12
## Queda vertical considerada "aterrissagem forte" (m/s).
@export var hard_landing_speed: float = 6.0
## Tempo de recuperação após aterrissagem forte (s).
@export var landing_recovery_time: float = 0.22

@export_group("Agachamento")
## Altura da cápsula em pé (m).
@export var stand_height: float = 1.8
## Altura da cápsula agachado (m).
@export var crouch_height: float = 1.15
## Velocidade de transição da postura (unidades/s de blend).
@export var crouch_transition_speed: float = 9.0

@export_group("Câmera")
## Altura do pivô e ponto de foco no peito/ombros durante movimentação normal (m).
@export var camera_height_stand: float = 1.42
## Altura do pivô e ponto de foco da câmera agachado (m).
@export var camera_height_crouch: float = 0.98
## Distância do braço da câmera durante movimentação normal (m).
@export var camera_distance_walk: float = 0.95
## Distância do braço da câmera durante corrida, salto ou transposição (m).
@export var camera_distance_run: float = 4.6
## Altura do ponto de foco durante corrida, salto ou transposição (m).
@export var camera_focus_height_run: float = 1.35
## Posição horizontal desejada do personagem, relativa à largura da viewport.
@export_range(0.0, 0.30, 0.01) var camera_subject_horizontal_offset: float = 0.15
## Velocidade de transição entre os perfis horizontais (fração da viewport/s).
@export var camera_profile_transition_speed: float = 0.25
## Velocidade máxima ao aproximar a câmera do personagem (m/s).
@export var camera_approach_speed: float = 8.0
## Velocidade máxima ao afastar a câmera do personagem (m/s).
@export var camera_retreat_speed: float = 3.0
## Tempo de amortecimento exponencial das transições da câmera (s).
@export var camera_transition_smoothing: float = 0.20
## Distância mínima da câmera ao pivô quando um obstáculo está muito próximo (m).
@export var camera_collision_min_distance: float = 0.45

@export_group("Física")
## Gravidade aplicada ao personagem (m/s²).
@export var gravity: float = 9.8
## Altura máxima de degrau que o personagem sobe automaticamente (m).
@export var step_height: float = 0.32
## Inclinação máxima de piso caminhável (graus).
@export var floor_max_angle_deg: float = 46.0

@export_group("Resistência")
## Resistência máxima base (antes do bônus de condicionamento).
@export var base_stamina: float = 100.0
## Consumo por segundo correndo leve.
@export var stamina_drain_light: float = 2.4
## Consumo por segundo correndo normal.
@export var stamina_drain_normal: float = 3.3
## Consumo por segundo correndo intenso.
@export var stamina_drain_intense: float = 4.6
## Consumo extra por segundo ao subir rampas/escadas em movimento.
@export var stamina_drain_uphill: float = 1.5
## Custo de um pulo.
@export var stamina_cost_jump: float = 5.0
## Fração mínima de resistência para correr normal.
@export var min_stamina_ratio_run_normal: float = 0.05
## Fração mínima de resistência para correr intenso.
@export var min_stamina_ratio_run_intense: float = 0.25

@export_group("Transposição de Obstáculos")
## Distância máxima de detecção à frente (m).
@export var probe_distance: float = 0.95
## Altura máxima de obstáculo baixo (m).
@export var obstacle_low_max: float = 0.65
## Altura máxima de obstáculo médio (m).
@export var obstacle_medium_max: float = 1.20
## Altura máxima de obstáculo alto escalável (m).
## Precisa ser bem maior que a altura do personagem para permitir PENDURAR
## na borda com os pés longe do chão. 3,0 m permite muros de ~2,7 m.
@export var obstacle_high_max: float = 3.00
## Altura mínima para o obstáculo ser considerado (m).
@export var obstacle_min_height: float = 0.12
## Inclinação mínima da superfície (normal.y) para apoiar o corpo.
@export var min_surface_normal_y: float = 0.70
## Custo de resistência para transpor obstáculo baixo.
@export var stamina_cost_vault_low: float = 4.0
## Custo de resistência para transpor obstáculo médio.
@export var stamina_cost_vault_medium: float = 8.0
## Custo de resistência para escalar obstáculo alto.
@export var stamina_cost_climb_high: float = 14.0

@export_group("Natação")
## Velocidade de natação (m/s).
@export var swim_speed: float = 2.2
## Velocidade de natação ao correr (Shift) dentro da água (m/s).
@export var swim_speed_fast: float = 3.6
## Profundidade (m) a partir da qual o personagem passa a nadar.
@export var swim_depth_threshold: float = 1.2
## Velocidade vertical ao subir/descer nadando (m/s).
@export var swim_vertical_speed: float = 2.0
## Quanto o corpo flutua: o personagem sobe sozinho até a superfície.
@export var swim_buoyancy: float = 2.2
## Consumo de resistência por segundo nadando.
@export var stamina_drain_swim: float = 4.2
## Profundidade da água em que o personagem ainda fica de pé (vadear).
@export var wade_max_depth: float = 0.65

@export_group("Ruído")
## Intensidade do ruído da caminhada furtiva.
@export var noise_stealth: int = 10
## Intensidade do ruído da caminhada normal.
@export var noise_walk: int = 25
## Intensidade do ruído da caminhada rápida.
@export var noise_fast: int = 40
## Intensidade do ruído da caminhada agachada.
@export var noise_crouch: int = 15
## Intensidade do ruído da corrida.
@export var noise_run: int = 80
## Intensidade do ruído de aterrissagem forte.
@export var noise_hard_landing: int = 90
## Comprimento médio do passo usado para cadência do ruído (m).
@export var stride_length: float = 0.85

@export_group("Condicionamento")
## Ganho base de condicionamento por segundo de atividade.
@export var conditioning_gain_rate: float = 1.1
## Peso da atividade de caminhada (relativo à corrida).
@export var conditioning_walk_weight: float = 0.35
## Bônus de resistência máxima no condicionamento 100.
@export var conditioning_stamina_bonus: float = 50.0
## Bônus de recuperação de resistência no condicionamento 100 (fração).
@export var conditioning_regen_bonus: float = 0.5
## Bônus de velocidade de corrida no condicionamento 100 (fração).
@export var conditioning_run_speed_bonus: float = 0.12
## Redução do custo de escalada no condicionamento 100 (fração).
@export var conditioning_climb_discount: float = 0.30


## Fábrica: cria uma configuração com os valores padrão do módulo.
static func default() -> MovementConfig:
	return MovementConfig.new()


## Retorna o custo de resistência de um tipo de transposição, já com o
## desconto de condicionamento aplicado.
func traversal_cost(kind: String, conditioning_discount: float) -> float:
	var base := 0.0
	match kind:
		"low":
			base = stamina_cost_vault_low
		"medium":
			base = stamina_cost_vault_medium
		"high":
			base = stamina_cost_climb_high
		_:
			base = 0.0
	return base * maxf(0.0, 1.0 - conditioning_discount)