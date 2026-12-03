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
## Conjunto de perfis de enquadramento por atividade (andar, correr, pular,
## veículo, água, mira). Distância, altura/foco e deslocamento horizontal de
## cada atividade vivem nesse recurso (resources/camera_profiles.tres), não aqui.
@export var camera_profiles: CameraProfileSet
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
## Também define o limite acima do qual um obstáculo deixa de ser "degrau"
## e passa a exigir parkour/transposição.
@export var step_height: float = 0.32
## Inclinação máxima de piso caminhável (graus).
@export var floor_max_angle_deg: float = 46.0

@export_group("Subida Automática de Degraus")
## Altura mínima de desnível para acionar a subida automática (m). Abaixo
## disso o relevo é tratado como irregularidade e ignorado.
@export var step_min_height: float = 0.06
## Distância extra sondada à frente da cápsula para localizar o degrau (m).
@export var step_probe_extra: float = 0.28
## Folga horizontal além da face do degrau ao concluir a subida (m). Mantida
## pequena para a cápsula não avançar sobre o degrau seguinte em escadas.
@export var step_land_margin: float = 0.02
## Duração mínima e máxima de uma transição (s). A duração real é proporcional
## ao avanço horizontal dividido pela velocidade, para preservar o ritmo.
## A mínima é baixa o bastante para não forçar corrida/sprint a desacelerar.
@export var step_min_duration: float = 0.03
@export var step_max_duration: float = 0.34
## Fração da subida em que a altura é resolvida ANTES do avanço horizontal.
## Valores altos (≈0,6) garantem que o pé "apoia" antes de o corpo avançar.
@export var step_vertical_lead: float = 0.60
## Intervalo mínimo entre subidas consecutivas (s). Pequeno para encadear
## degraus de escada sem parar.
@export var step_cooldown: float = 0.0
## Inclinação máxima (normal.y) da face frontal para tratá-la como degrau.
## Faces mais verticais (normal.y baixo) são degraus; rampas são descartadas.
@export var step_face_max_normal_y: float = 0.62
## Tempo sem transpor degraus após o qual a alternância de pernas é reiniciada
## pelo ciclo da animação (s).
@export var step_leg_reset_time: float = 0.9
## Consumo extra de resistência por segundo ao subir degraus correndo.
@export var stamina_drain_step: float = 1.0

@export_group("Descida Automática de Degraus")
## Ativa a descida progressiva e controlada de degraus/calçadas (um degrau por
## vez, sem queda livre nem força vertical negativa).
@export var step_descend_enabled: bool = true
## Fração da descida em que a altura começa a baixar (atraso do mergulho).
## Valores maiores avançam primeiro e só depois descem o corpo.
@export var step_descend_vertical_lead: float = 0.35
## Margem extra (m) além de 60% do raio da cápsula para disparar a descida
## antes de o pé sair da borda.
@export var step_descend_edge_margin: float = 0.08
## Inclinação mínima (normal.y) do TOPO do degrau de destino para tratá-lo como
## degrau discreto. Valores altos (>0,95) descartam rampas: nelas o deslizamento
## normal do CharacterBody3D resolve a descida.
@export var step_descend_min_top_normal_y: float = 0.95

@export_group("Retenção de Velocidade em Degraus")
## Fração da velocidade preservada durante a transposição de um degrau em cada
## marcha. 1,0 = sem perda. Aplicada apenas DURANTE a transição; ao sair dela a
## velocidade volta ao valor normal da marcha.
@export var step_speed_retention_walk: float = 1.0
## Corrida: redução mínima (~5%) para manter a leitura de corrida sem
## desacelerar de fato ao transpor degraus.
@export var step_speed_retention_run: float = 0.95
## Sprint: neste projeto Shift é a única corrida (não há sprint separado), então
## o valor acompanha a corrida (~5% de perda). Mantido separado para ajuste
## futuro caso um sprint real seja introduzido.
@export var step_speed_retention_sprint: float = 0.95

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