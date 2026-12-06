extends RefCounted
class_name CelestialSystem
## Matemática astronômica do sistema atmosférico — puro cálculo, sem estado.
##
## Traduz a HORA do jogo (0..24) e o DIA do jogo em:
##   • direção do Sol (nasce no LESTE +X, culmina perto do zênite, põe no OESTE −X);
##   • elevação do Sol e fator dia/noite (com crepúsculo suave);
##   • direção da Lua (arco próprio, defasado do Sol) e sua elevação;
##   • fase lunar reduzida às QUATRO fases principais (nova, crescente,
##     cheia, minguante) a partir do calendário simulado (`lunar_cycle_days`);
##   • brilho aparente da Lua (combina elevação e fração iluminada).
##
## Nenhum nó é criado aqui; o `AtmosphereController` usa estes resultados para
## posicionar a luz solar/lunar, o shader de céu e o ambiente.

## Inclinação do plano do arco solar (declinação) em radianos (~24°).
## Evita que o Sol passe exatamente pelo zênite — sombras ficam mais naturais.
const SUN_DECLINATION := 0.42
## Inclinação do plano do arco lunar.
const MOON_DECLINATION := 0.30
## Defasagem do arco lunar em relação ao solar (a Lua nasce ~ao anoitecer).
const MOON_ARC_OFFSET := PI

## Fase contínua que deixa ~18% do DISCO iluminado — uma meia-lua FINA
## (formato de "C"), em vez de meio disco (50%).
##
## A fração iluminada é `illum = (1 − cos(2π·p)) / 2`. Para illum = 0,18:
##   cos(2π·p) = 1 − 2·0,18 = 0,64  →  p = acos(0,64) / 2π ≈ 0,139467
## O valor espelhado (1 − p ≈ 0,860533) é a minguante.
##
## ATENÇÃO: NÃO use `phase + 0.25` para ciclar as fases. Somar 0,25 produz
## 0 · 0,25 · 0,50 · 0,75, e 0,25 NÃO é a crescente: dá exatamente meio disco
## (f = (1 − cos(π/2))/2 = 0,50). Use `MAIN_PHASE_VALUES`.
const CRESCENT_PHASE := 0.139467
## Fases principais do jogo e o valor contínuo equivalente usado pelo shader.
## São EXATAMENTE quatro estados equiprováveis (25% cada).
const MAIN_PHASE_VALUES := [0.0, CRESCENT_PHASE, 0.5, 1.0 - CRESCENT_PHASE]
## Faixa da ESCALA APARENTE da Lua entre noites (independente da fase).
const MOON_SCALE_MIN := 0.75
const MOON_SCALE_MAX := 1.35

## Tabela de escalas APARENTES grandes, ponderada por aparição.
## Cada entrada: [escala, peso]. A faixa contínua 0.75–1.35 leva o peso
## restante (ver `MOON_NORMAL_WEIGHT`).
## TETO: 5.35x. Acima disso a Lua fica exagerada demais.
## Pesos: normal 55 + grandes 45 = 100 → a faixa normal fica em 55%.
const MOON_BIG_SCALES := [
	[2.35, 16],
	[3.35, 12],
	[4.35, 10],
	[5.35, 7],
]
## Peso da faixa contínua 0.75x–1.35x no sorteio.
const MOON_NORMAL_WEIGHT := 55

## Inclinação do eixo dos chifres (graus), sorteada por aparição.
## 0 = eixo vertical (comportamento antigo); ~40° = lado iluminado para BAIXO.
const MOON_TILT_MIN := 30.0
const MOON_TILT_MAX := 50.0
const MOON_TILT_DEFAULT := 40.0


## Sorteia a escala aparente de uma aparição, com a distribuição ponderada.
## `u` é um uniforme [0,1) — separado para os testes poderem semear.
static func scale_from_unit(u: float, scale_min: float = MOON_SCALE_MIN,
		scale_max: float = MOON_SCALE_MAX) -> float:
	var total := float(MOON_NORMAL_WEIGHT)
	for entry in MOON_BIG_SCALES:
		total += float(entry[1])
	var x := clampf(u, 0.0, 0.999999) * total
	if x < float(MOON_NORMAL_WEIGHT):
		# Faixa normal contínua.
		var t := x / float(MOON_NORMAL_WEIGHT)
		var lo := minf(scale_min, scale_max)
		var hi := maxf(scale_min, scale_max)
		return lerpf(lo, hi, t)
	x -= float(MOON_NORMAL_WEIGHT)
	for entry in MOON_BIG_SCALES:
		var w := float(entry[1])
		if x < w:
			return float(entry[0])
		x -= w
	return float(MOON_BIG_SCALES[MOON_BIG_SCALES.size() - 1][0])


## Aparência lunar de UMA noite: fase + escala aparente + inclinação.
##
## Determinística por `day` — a mesma noite sempre devolve o mesmo resultado,
## então a Lua NÃO oscila de tamanho, fase nem inclinação enquanto está no céu.
## Na virada da meia-noite (novo `day`) uma nova aparência é sorteada.
##
## Fase, escala e inclinação usam hashes INDEPENDENTES: são descorrelacionadas.
static func lunar_appearance(day: int, seed_value: int = 0,
		scale_min: float = MOON_SCALE_MIN,
		scale_max: float = MOON_SCALE_MAX) -> Dictionary:
	# Três hashes independentes: fase, tamanho e inclinação.
	var h1 := _hash_u32(day * 7919 + seed_value * 104729)
	var h2 := _hash_u32(h1 ^ 0x9E3779B9)
	var h3 := _hash_u32(h2 ^ 0x85EBCA6B)
	var phase_index := int(h1 % 4)
	var scale_u := float(h2 % 100000) / 99999.0
	var tilt_u := float(h3 % 100000) / 99999.0
	return {
		"phase_index": phase_index,
		"phase": float(MAIN_PHASE_VALUES[phase_index]),
		"scale": scale_from_unit(scale_u, scale_min, scale_max),
		"tilt": lerpf(MOON_TILT_MIN, MOON_TILT_MAX, tilt_u),
	}


## Hash inteiro de 32 bits (estável entre plataformas e versões).
static func _hash_u32(x: int) -> int:
	var v := x & 0xFFFFFFFF
	v = (((v >> 16) ^ v) * 0x45D9F3B) & 0xFFFFFFFF
	v = (((v >> 16) ^ v) * 0x45D9F3B) & 0xFFFFFFFF
	v = (v >> 16) ^ v
	return v & 0xFFFFFFFF


## Resultado completo para um instante (hora + dia do jogo).
##
## `lunar_cycle_days` é mantido na assinatura por compatibilidade, mas NÃO é
## mais usado para derivar a fase: a fase agora vem da aparência por noite
## (`lunar_appearance`), com as quatro fases equiprováveis.
static func compute(hour: float, day: int, lunar_cycle_days: float = 29.53,
		seed_value: int = 0, scale_min: float = MOON_SCALE_MIN,
		scale_max: float = MOON_SCALE_MAX) -> Dictionary:
	var h := fposmod(hour, 24.0)

	# --- Sol: arco de 12 h (6h→18h), inclinado por declinação -------------
	# φ = 0 no nascer (leste), π/2 no meio-dia, π no pôr (oeste).
	var phi := (h - 6.0) / 12.0 * PI
	var sun_dir := _arc_dir(phi, SUN_DECLINATION)
	var sun_elev := sun_dir.y

	# Fator dia 0..1 (crepúsculo suave em torno do horizonte).
	var day_factor := smoothstep(-0.12, 0.32, sun_elev)
	# Brilho do crepúsculo: alto quando o Sol cruza o horizonte.
	var twilight := (1.0 - smoothstep(0.0, 0.30, absf(sun_elev))) * (1.0 - day_factor * 0.35)

	# --- Aparência lunar da NOITE (fase + escala aparente) ---------------
	# Substitui o calendário astronômico: a cada noite sorteia-se uma das
	# quatro fases (25% cada) e uma escala de tamanho, ambas estáveis até a
	# próxima meia-noite. Tamanho e fase são INDEPENDENTES.
	var appearance := lunar_appearance(day, seed_value, scale_min, scale_max)
	var moon_phase := float(appearance["phase"])
	var moon_scale := float(appearance["scale"])
	var moon_tilt := float(appearance["tilt"])
	var moon_phase_index := int(appearance["phase_index"])
	# Fração iluminada: nova 0 · crescente/minguante 0,5 · cheia 1.
	var illum := (1.0 - cos(TAU * moon_phase)) * 0.5

	# --- Lua: arco próprio, defasado do Sol ------------------------------
	# A Lua percorre o céu ~12 h defasada do Sol; a fase desloca levemente o
	# horário de nascer (fase nova nasce com o Sol, cheia nasce ao anoitecer).
	var moon_shift := MOON_ARC_OFFSET + (moon_phase - 0.5) * 0.6
	var moon_phi := phi + moon_shift
	var moon_dir := _arc_dir(moon_phi, MOON_DECLINATION)
	var moon_elev := moon_dir.y

	# Brilho aparente: elevação × fração iluminada (lua nova quase invisível).
	var moon_above := smoothstep(-0.05, 0.10, moon_elev)
	var moon_brightness := moon_above * (0.06 + 0.94 * illum)

	return {
		"hour": h,
		"sun_dir": sun_dir,
		"sun_elevation": sun_elev,
		"day_factor": day_factor,
		"twilight": twilight,
		"moon_dir": moon_dir,
		"moon_elevation": moon_elev,
		"moon_phase": moon_phase,
		"moon_phase_index": moon_phase_index,
		"moon_illumination": illum,
		"moon_brightness": moon_brightness,
		"moon_scale": moon_scale,
		"moon_tilt": moon_tilt,
		"moon_appearance": appearance,
	}


## Direção unitária na esfera celeste para o ângulo `phi` do arco inclinado.
## φ=0 → leste (+X, horizonte); φ=π/2 → quase zênite; φ=π → oeste (−X).
static func _arc_dir(phi: float, declination: float) -> Vector3:
	var cp := cos(phi)
	var sp := sin(phi)
	var cd := cos(declination)
	var sd := sin(declination)
	# Rotação do arco (cosφ, sinφ, 0) em torno do eixo X pela declinação.
	return Vector3(cp, sp * cd, sp * sd).normalized()


## Nome da fase lunar para exibição — APENAS as QUATRO fases principais.
##
## A iluminação do disco continua CONTÍNUA (o shader calcula o terminador a
## partir de `moon_phase`); estas quatro fases são só a classificação exibida
## na HUD. Os limites são os PONTOS MÉDIOS entre os valores reais das fases
## (`MAIN_PHASE_VALUES`), garantindo que cada uma caia na sua faixa.
static func phase_name(phase: float) -> String:
	var p := fposmod(phase, 1.0)
	# Limites: meio caminho entre nova(0), crescente(0,148), cheia(0,5),
	# minguante(0,852) e nova(1,0).
	if p < 0.074 or p >= 0.926:
		return "Lua nova"
	if p < 0.324:
		return "Lua crescente"
	if p < 0.676:
		return "Lua cheia"
	return "Lua minguante"


## Índice da fase principal (0 nova, 1 crescente, 2 cheia, 3 minguante).
static func phase_index(phase: float) -> int:
	var p := fposmod(phase, 1.0)
	if p < 0.074 or p >= 0.926:
		return 0
	if p < 0.324:
		return 1
	if p < 0.676:
		return 2
	return 3


## Todas as fases principais (para o seletor manual e para os testes).
static func main_phases() -> Array[float]:
	var out: Array[float] = []
	for v in MAIN_PHASE_VALUES:
		out.append(float(v))
	return out