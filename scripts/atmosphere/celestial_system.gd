extends RefCounted
class_name CelestialSystem
## Matemática astronômica do sistema atmosférico — puro cálculo, sem estado.
##
## Traduz a HORA do jogo (0..24) e o DIA do jogo em:
##   • direção do Sol (nasce no LESTE +X, culmina perto do zênite, põe no OESTE −X);
##   • elevação do Sol e fator dia/noite (com crepúsculo suave);
##   • direção da Lua (arco próprio, defasado do Sol) e sua elevação;
##   • fase lunar (0 = nova, 0.25 = quarto crescente, 0.5 = cheia, ...) a partir
##     do calendário simulado (`lunar_cycle_days`);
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


## Resultado completo para um instante (hora + dia do jogo).
static func compute(hour: float, day: int, lunar_cycle_days: float) -> Dictionary:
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

	# --- Fase lunar a partir do calendário simulado ----------------------
	var cycle := maxf(1.0, lunar_cycle_days)
	# Fase em [0,1): avança um ciclo completo a cada `lunar_cycle_days` dias.
	var moon_phase := fposmod(float(day) / cycle, 1.0)
	# Fração iluminada (0 nova → 1 cheia): (1 - cos(2π·fase)) / 2.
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
	var moon_brightness := moon_above * (0.10 + 0.90 * illum)

	return {
		"hour": h,
		"sun_dir": sun_dir,
		"sun_elevation": sun_elev,
		"day_factor": day_factor,
		"twilight": twilight,
		"moon_dir": moon_dir,
		"moon_elevation": moon_elev,
		"moon_phase": moon_phase,
		"moon_illumination": illum,
		"moon_brightness": moon_brightness,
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


## Nome da fase lunar para exibição (8 fases).
static func phase_name(phase: float) -> String:
	var p := fposmod(phase, 1.0)
	if p < 0.0625 or p >= 0.9375:
		return "Lua nova"
	if p < 0.1875:
		return "Lua crescente"
	if p < 0.3125:
		return "Quarto crescente"
	if p < 0.4375:
		return "Gibosa crescente"
	if p < 0.5625:
		return "Lua cheia"
	if p < 0.6875:
		return "Gibosa minguante"
	if p < 0.8125:
		return "Quarto minguante"
	return "Lua minguante"