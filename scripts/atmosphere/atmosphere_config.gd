extends Resource
class_name AtmosphereConfig
## Configuração central do sistema atmosférico (céu, sol, lua, estrelas, clima).
##
## Ponto único de verdade para TODOS os parâmetros ajustáveis do ambiente. Nada
## de números mágicos espalhados: o controlador (`AtmosphereController`) lê tudo
## daqui, e o HUD/depuração pode alterar em tempo real.
##
## Modos de operação (ver `AtmosphereController`):
##  • AUTOMÁTICO — o relógio avança (via `DayNightCycle`), o clima muda sozinho
##    e as fases lunares acompanham o calendário simulado.
##  • MANUAL — `auto_advance` do relógio desligado; o jogador escolhe hora,
##    clima e fase lunar para testar condições específicas.

@export_group("Sol")
## Energia mínima da luz solar (madrugada/noite — a Lua cobre o resto).
@export var sun_energy_night: float = 0.06
## Energia máxima da luz solar (meio-dia).
@export var sun_energy_day: float = 1.05
## Cor quente do Sol no crepúsculo.
@export var sun_color_warm := Color(1.0, 0.55, 0.30)
## Cor do Sol ao meio-dia (levemente quente, não estoura).
@export var sun_color_noon := Color(1.0, 0.97, 0.92)
## Cor do Sol "noturna" (luz residual azulada; quase apagada).
@export var sun_color_night := Color(0.38, 0.46, 0.68)

@export_group("Sombras do Sol")
## O Sol só projeta sombra se a energia for >= este limiar.
## Abaixo disso a sombra não acrescenta informação e só gera artefato.
@export var sun_shadow_min_energy: float = 0.08
## O Sol só projeta sombra se a ELEVAÇÃO (seno) for >= este valor
## (~20° = 0.342). Com o Sol rasante o texel do shadow map se espalha pelo
## chão e produz faixas paralelas partindo do horizonte.
@export var sun_shadow_min_elevation: float = 0.342
## Distância máxima das sombras direcionais À NOITE (m). Perto do horizonte a
## sombra cobre uma área enorme com poucos texels; limitar a distância mantém
## a densidade de texels alta o suficiente para não listrar o chão.
@export var sun_shadow_distance_night: float = 60.0
## Distância máxima das sombras direcionais de dia (m).
@export var sun_shadow_distance_day: float = 220.0
## Suavidade da transição da força da sombra (energia/elevação) para não haver
## "pop" quando o Sol cruza o limiar.
@export var sun_shadow_fade_range: float = 0.08

@export_group("Raios solares e bloom")
## Intensidade base dos god rays (feixes de luz solares). 0 desliga.
@export var godray_strength: float = 0.55
## Intensidade do bloom (glow) global.
@export var bloom_intensity: float = 0.32
## Limiar HDR do bloom (quanto mais alto, só o que é muito brilhante floresce).
@export var bloom_threshold: float = 1.25

@export_group("Lua")
## Energia da luz lunar direcional na LUA CHEIA (iluminação noturna suave).
## As demais fases são proporcionais à fração iluminada (crescente/minguante
## ≈ metade disto; nova ≈ 0). O TAMANHO aparente da Lua NÃO influencia.
## v1.7: reduzido em 15% (0,22 → 0,187).
@export var moon_energy_max: float = 0.187
## Cor da LUZ lunar (azul-prateado). Ilumina o cenário e tinge APENAS o halo e
## o earthshine — nunca a superfície do disco (que é cinza neutro).
@export var moon_color := Color(0.616, 0.706, 0.839)   # ~#9DB4D6
## Sombras em tempo real da Lua. DESLIGADAS por padrão: com o luar fraco e o
## Sol fora de cena, a sombra não acrescenta leitura e o shadow map em ângulo
## rasante gera listras no chão. Só ligue se ficarem estáveis e no orçamento.
@export var moon_shadows_enabled: bool = false
## Elevação mínima (seno) da Lua para a luz direcional ter energia útil.
@export var moon_min_elevation: float = 0.0
## Albedo máximo da superfície (0..1). 0.85 evita branco puro (#FFFFFF) e
## impede que a lua cheia estoure e apague as crateras no tonemap.
@export var moon_albedo_max: float = 0.85
## Intensidade do relevo (perturbação da normal pelo heightmap da NASA).
## 0 = disco liso; 1 = relevo padrão; >1 exagera as sombras das crateras.
@export var moon_relief: float = 1.0
## Lado iluminado da crescente: -1 = ESQUERDA (hemisfério sul / Brasil),
## +1 = DIREITA (hemisfério norte). A minguante é sempre o espelho.
@export var moon_lit_side: float = -1.0
## Intensidade do EARTHSHINE no lado escuro (0..1).
## PADRÃO 0: a Lua real não mostra o lado não iluminado, e a especificação
## exige que ele seja IDÊNTICO ao céu (diferença <= 2/255).
## Teto de ajuste fino: 0.01.
@export_range(0.0, 0.01, 0.001) var moon_earthshine: float = 0.0
## Inclinação PADRÃO do eixo dos chifres (graus). Usada quando não há
## sorteio por aparição (ex.: modo debug manual).
@export_range(0.0, 90.0, 1.0) var moon_tilt_deg: float = 40.0
## Intensidade do halo (fração do disco). Nasce só do lado iluminado.
@export_range(0.0, 0.5, 0.01) var moon_halo_strength: float = 0.10
## Largura da borda suavizada do disco, em pixels (~1.5 px).
@export var moon_edge_px: float = 1.5

@export_group("Ambiente")
## Cor ambiente de dia.
@export var ambient_day := Color(0.62, 0.70, 0.82)
## Cor ambiente de noite (frio/azulado: piso de legibilidade, nunca uma luz
## "inventada" quente).
@export var ambient_night := Color(0.18, 0.22, 0.32)
## Cor ambiente no crepúsculo.
@export var ambient_dusk := Color(0.55, 0.42, 0.42)
## Energia ambiente de dia.
@export var ambient_energy_day: float = 0.34
## Energia ambiente de noite (piso de legibilidade). Calibrado para o chão
## longe dos postes ficar escuro mas ainda legível — e para a fase lunar
## (cheia × nova) ser perceptível.
## v1.7: reduzido em 15% (0,42 → 0,357) a pedido do jogador, para uma noite
## mais imersiva sem perder a leitura do asfalto.
@export var ambient_energy_night: float = 0.357
## Piso absoluto da energia ambiente mesmo em tempestade/noite sem lua.
## v1.7: reduzido em 15% (0,30 → 0,255).
@export var ambient_energy_floor: float = 0.255

@export_group("Céu")
## Cor do zênite de dia.
##
## CALIBRADO PARA A TELA por MALHA FECHADA, não escolhido no olho e não por
## curva de cinza. Estes são os valores que o shader precisa RECEBER para a cor
## final no monitor ser #3A78D0 (alvo do spec).
##
## Por que malha fechada (`tools/solve_sky_palette.gd`): o `color_grade.gdshader`
## faz SPLIT TONING — o ganho de cada canal depende da MATIZ e da LUMINÂNCIA do
## pixel. Uma rampa de cinzas não revela isso: o ajuste por curva previa #3B79CF
## e o engine entregava #528ABB. O solver itera `candidato *= alvo/medido` e
## converge em 7 iterações (erro final 0.010).
##
## Note que o azul passa de 1.0: o tonemap ACES comprime a faixa clara, então a
## única forma de obter azul saturado na tela é pedir mais que o branco no
## shader.
@export var sky_day_zenith := Color(0.214, 0.487, 1.240)
## Cor do horizonte de dia (alvo na tela: #B5D0EC). Ver `sky_day_zenith`.
@export var sky_day_horizon := Color(0.726, 0.998, 1.580)
## Cor do zênite de noite.
@export var sky_night_zenith := Color(0.055, 0.075, 0.150)
## Cor do horizonte de noite.
@export var sky_night_horizon := Color(0.095, 0.120, 0.210)
## Cor do crepúsculo (nascer/pôr).
@export var sky_sunset := Color(0.95, 0.45, 0.20)
## Brilho máximo das estrelas.
@export var star_intensity: float = 1.0
## Intensidade da Via Láctea (sutil).
@export var milky_way_strength: float = 0.55
## Quantidade de estrelas visíveis em céu limpo (multiplicador).
@export var star_visibility_clear: float = 1.0

@export_group("Nuvens")
## Cobertura base de nuvens (0..1) no clima "céu limpo".
@export var cloud_coverage_clear: float = 0.10
## Velocidade de deslocamento das nuvens (escala de tempo).
@export var cloud_speed: float = 0.02
## Altura visual das camadas de nuvens (afeta a projeção no domo).
@export var cloud_projection: float = 1.7

@export_group("Clima")
## Segundos reais para uma transição completa entre condições.
@export var weather_transition_seconds: float = 24.0
## Intervalo mínimo/máximo (s reais) entre mudanças automáticas de clima.
@export var weather_auto_min_seconds: float = 90.0
@export var weather_auto_max_seconds: float = 240.0
## Se o clima muda sozinho no modo automático.
@export var weather_auto: bool = true

@export_group("Chuva")
## Quantidade máxima de gotas por sistema (partículas CPU).
@export var rain_particles: int = 900
## Velocidade de queda das gotas (m/s).
@export var rain_speed: float = 22.0

@export_group("Relâmpagos")
## Frequência base de relâmpagos em tempestade (relâmpagos/segundo).
@export var lightning_base_rate: float = 0.06
## Intensidade máxima do clarão (0..1).
@export var lightning_flash_strength: float = 1.0
## Duração do clarão (s reais).
@export var lightning_flash_seconds: float = 0.22

@export_group("Ciclo lunar")
## Duração (em dias de jogo) de uma lunação completa. MANTIDO por
## compatibilidade: a fase agora é sorteada por noite (ver abaixo).
@export var lunar_cycle_days: float = 29.53
## Fase lunar inicial (0..1): 0 = nova, 0.5 = cheia. Usada só se o controlador
## for iniciado em modo manual.
@export var start_moon_phase: float = 0.5
## Semente do sorteio lunar. Mude para obter outra sequência de noites
## (fase + tamanho). 0 = sequência padrão do jogo.
@export var moon_seed: int = 0
## Escala APARENTE mínima do disco lunar (noites com a Lua menor).
@export var moon_scale_min: float = 0.75
## Escala APARENTE máxima do disco lunar (noites com a Lua maior/imponente).
@export var moon_scale_max: float = 1.35


static func default() -> AtmosphereConfig:
	return AtmosphereConfig.new()