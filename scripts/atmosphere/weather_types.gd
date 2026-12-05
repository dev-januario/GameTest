extends RefCounted
class_name WeatherTypes
## Catálogo de condições climáticas do jogo.
##
## Cada condição é um DICIONÁRIO de parâmetros independente do horário: o mesmo
## preset produz um céu azul de dia e um céu estrelado à noite (a diferença vem
## do `day_factor` aplicado pelo `AtmosphereController`). Isso permite QUALQUER
## combinação clima × horário, como o pedido exige.
##
## Os nomes "night_*" existem para atender às condições noturnas específicas
## (garoa, tempestade elétrica, neblina fria etc.); eles usam a mesma estrutura
## de parâmetros, apenas ajustados para a experiência noturna.
##
## Campos de cada preset:
##   label            — nome exibido na HUD
##   cloud_coverage   — cobertura de nuvens (0..1)
##   cloud_density    — opacidade/espessura das nuvens (0..1)
##   cloud_speed_mult — multiplicador de velocidade das nuvens
##   rain             — intensidade da chuva (0..1)
##   fog              — intensidade da neblina (0..1)
##   storminess       — carga da tempestade (0..1) (escurece nuvens)
##   lightning        — multiplicador da taxa de relâmpagos (0..1+)
##   wind             — vento (0..1) (afeta velocidade das nuvens)
##   wetness          — alvo de molhagem das superfícies (0..1)
##   night_only       — só faz sentido à noite (para o seletor automático)

const CLEAR := "clear"
const PARTLY_CLOUDY := "partly_cloudy"
const MOSTLY_CLOUDY := "mostly_cloudy"
const OVERCAST := "overcast"
const LIGHT_RAIN := "light_rain"
const MODERATE_RAIN := "moderate_rain"
const HEAVY_RAIN := "heavy_rain"
const STORM := "storm"
const SEVERE_STORM := "severe_storm"
const MORNING_FOG := "morning_fog"
const DENSE_FOG := "dense_fog"

const NIGHT_CLEAR := "night_clear"
const NIGHT_PARTLY_CLOUDY := "night_partly_cloudy"
const NIGHT_OVERCAST := "night_overcast"
const NIGHT_DRIZZLE := "night_drizzle"
const NIGHT_RAINY := "night_rainy"
const NIGHT_HEAVY_RAIN := "night_heavy_rain"
const NIGHT_STORM := "night_storm"
const NIGHT_ELECTRIC_STORM := "night_electric_storm"
const NIGHT_FOG := "night_fog"
const NIGHT_COLD_FOGGY := "night_cold_foggy"


static func _p(label: String, coverage: float, density: float, rain: float,
		fog: float, storm: float, lightning: float, wind: float, wetness: float,
		speed_mult: float, night_only: bool) -> Dictionary:
	return {
		"label": label,
		"cloud_coverage": coverage,
		"cloud_density": density,
		"cloud_speed_mult": speed_mult,
		"rain": rain,
		"fog": fog,
		"storminess": storm,
		"lightning": lightning,
		"wind": wind,
		"wetness": wetness,
		"night_only": night_only,
	}


## MORFOLOGIA DOMINANTE das nuvens por condição (0..3):
##   0 = cirrus (finos, alongados)   1 = stratus (camada extensa)
##   2 = cumulus (volumes arredondados)  3 = cumulonimbus (vertical, base escura)
##
## O shader mistura as morfologias de forma CONTÍNUA, então valores intermediários
## (ex.: 2.6) geram cumulus evoluindo para cumulonimbus — transições naturais.
static func cloud_kind_for(id: String) -> float:
	match id:
		CLEAR:
			return 0.6          # quase limpo: restos de cirrus/cumulus pequenos
		PARTLY_CLOUDY:
			return 2.0          # cumulus bem definidos
		MOSTLY_CLOUDY:
			return 2.4          # cumulus mais altos, cobrindo mais
		OVERCAST:
			return 1.2          # camada contínua (stratus) predominante
		LIGHT_RAIN:
			return 1.6          # stratus com base de cumulus
		MODERATE_RAIN:
			return 2.2
		HEAVY_RAIN:
			return 2.7
		STORM:
			return 3.0          # cumulonimbus
		SEVERE_STORM:
			return 3.0
		MORNING_FOG:
			return 1.0
		DENSE_FOG:
			return 1.0
		NIGHT_CLEAR:
			return 0.4
		NIGHT_PARTLY_CLOUDY:
			return 2.0
		NIGHT_OVERCAST:
			return 1.2
		NIGHT_DRIZZLE:
			return 1.5
		NIGHT_RAINY:
			return 2.1
		NIGHT_HEAVY_RAIN:
			return 2.7
		NIGHT_STORM:
			return 3.0
		NIGHT_ELECTRIC_STORM:
			return 3.0
		NIGHT_FOG:
			return 1.0
		NIGHT_COLD_FOGGY:
			return 1.0
	return 2.0


## Todos os presets. Ordem = ordem de exibição no seletor manual.
static func presets() -> Dictionary:
	var out := _presets_raw()
	# Injeta a morfologia das nuvens em cada preset (interpolável na transição).
	for id in out.keys():
		out[id]["cloud_kind"] = cloud_kind_for(String(id))
	return out


static func _presets_raw() -> Dictionary:
	return {
		# ---------------------------------------------------- Diurnos ------
		CLEAR: _p("Céu limpo", 0.08, 0.30, 0.0, 0.0, 0.0, 0.0, 0.15, 0.0, 1.0, false),
		PARTLY_CLOUDY: _p("Parcialmente nublado", 0.38, 0.55, 0.0, 0.0, 0.0, 0.0, 0.3, 0.0, 1.1, false),
		MOSTLY_CLOUDY: _p("Muito nublado", 0.68, 0.7, 0.0, 0.02, 0.05, 0.0, 0.4, 0.0, 1.2, false),
		OVERCAST: _p("Encoberto", 0.9, 0.85, 0.0, 0.05, 0.15, 0.0, 0.35, 0.0, 1.0, false),
		LIGHT_RAIN: _p("Chuva fraca", 0.72, 0.72, 0.28, 0.08, 0.15, 0.0, 0.4, 0.6, 1.1, false),
		MODERATE_RAIN: _p("Chuva moderada", 0.82, 0.8, 0.55, 0.16, 0.25, 0.05, 0.5, 0.85, 1.2, false),
		HEAVY_RAIN: _p("Chuva forte", 0.9, 0.88, 0.82, 0.26, 0.4, 0.15, 0.65, 1.0, 1.3, false),
		STORM: _p("Tempestade", 0.96, 0.95, 0.95, 0.3, 0.85, 0.8, 0.85, 1.0, 1.5, false),
		SEVERE_STORM: _p("Tempestade severa", 1.0, 1.0, 1.0, 0.42, 1.0, 1.0, 1.0, 1.0, 1.7, false),
		MORNING_FOG: _p("Neblina matinal", 0.35, 0.5, 0.0, 0.55, 0.0, 0.0, 0.15, 0.2, 0.9, false),
		DENSE_FOG: _p("Névoa densa", 0.55, 0.6, 0.0, 0.85, 0.0, 0.0, 0.1, 0.3, 0.7, false),

		# --------------------------------------------------- Noturnos ------
		NIGHT_CLEAR: _p("Noite limpa e estrelada", 0.05, 0.25, 0.0, 0.0, 0.0, 0.0, 0.1, 0.0, 0.9, true),
		NIGHT_PARTLY_CLOUDY: _p("Noite parcialmente nublada", 0.4, 0.55, 0.0, 0.0, 0.0, 0.0, 0.25, 0.0, 1.0, true),
		NIGHT_OVERCAST: _p("Noite completamente nublada", 0.92, 0.9, 0.0, 0.08, 0.2, 0.0, 0.3, 0.0, 1.0, true),
		NIGHT_DRIZZLE: _p("Noite com garoa", 0.7, 0.7, 0.2, 0.12, 0.15, 0.0, 0.35, 0.55, 1.0, true),
		NIGHT_RAINY: _p("Noite chuvosa", 0.85, 0.82, 0.55, 0.18, 0.25, 0.05, 0.5, 0.9, 1.1, true),
		NIGHT_HEAVY_RAIN: _p("Noite com chuva intensa", 0.92, 0.9, 0.85, 0.28, 0.4, 0.2, 0.7, 1.0, 1.2, true),
		NIGHT_STORM: _p("Tempestade noturna", 0.97, 0.95, 0.95, 0.3, 0.85, 0.85, 0.85, 1.0, 1.4, true),
		NIGHT_ELECTRIC_STORM: _p("Tempestade elétrica", 1.0, 1.0, 0.98, 0.34, 1.0, 1.0, 0.95, 1.0, 1.6, true),
		NIGHT_FOG: _p("Neblina noturna", 0.4, 0.5, 0.0, 0.6, 0.0, 0.0, 0.15, 0.25, 0.8, true),
		NIGHT_COLD_FOGGY: _p("Noite fria e nebulosa", 0.55, 0.6, 0.0, 0.5, 0.05, 0.0, 0.2, 0.3, 0.8, true),
	}


## Preset por id, com fallback para "céu limpo".
static func get_preset(id: String) -> Dictionary:
	var all := presets()
	if all.has(id):
		return all[id]
	return all[CLEAR]


static func label_for(id: String) -> String:
	return String(get_preset(id).get("label", id))


## Lista de ids diurnos (não `night_only`), na ordem do catálogo.
static func day_conditions() -> Array[String]:
	var out: Array[String] = []
	for id in presets().keys():
		if not bool(presets()[id]["night_only"]):
			out.append(String(id))
	return out


## Lista de ids noturnos (`night_only`).
static func night_conditions() -> Array[String]:
	var out: Array[String] = []
	for id in presets().keys():
		if bool(presets()[id]["night_only"]):
			out.append(String(id))
	return out


## Todos os ids na ordem do catálogo.
static func all_ids() -> Array[String]:
	var out: Array[String] = []
	for id in presets().keys():
		out.append(String(id))
	return out