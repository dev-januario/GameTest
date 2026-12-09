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

## Catálogo ENXUTO, inspirado em GTA San Andreas / GTA IV: seis condições por
## período. Menos variações = clima mais coerente e menos "show" de nuvens.
const CLEAR := "clear"
const PARTLY_CLOUDY := "partly_cloudy"
const OVERCAST := "overcast"
const RAIN := "rain"
const STORM := "storm"
const FOG := "fog"

const NIGHT_CLEAR := "night_clear"
const NIGHT_PARTLY_CLOUDY := "night_partly_cloudy"
const NIGHT_OVERCAST := "night_overcast"
const NIGHT_RAIN := "night_rain"
const NIGHT_STORM := "night_storm"
const NIGHT_FOG := "night_fog"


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
			return 1.6          # quase limpo: no máximo um cumulus distante
		PARTLY_CLOUDY:
			return 2.0          # cumulus bem definidos
		OVERCAST:
			return 1.1          # camada contínua (stratus) predominante
		RAIN:
			return 1.8          # stratus com base de cumulus
		STORM:
			return 3.0          # cumulonimbus
		FOG:
			return 1.0
		NIGHT_CLEAR:
			return 1.4
		NIGHT_PARTLY_CLOUDY:
			return 2.0
		NIGHT_OVERCAST:
			return 1.1
		NIGHT_RAIN:
			return 1.8
		NIGHT_STORM:
			return 3.0
		NIGHT_FOG:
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
		# Cobertura conforme o spec do céu v3:
		#   Céu limpo 0–0.10 | Parcial 0.40–0.55 | Nublado 0.95–1.0 |
		#   Chuva 1.0 | Neblina fica baixa (a coerência vem da fog, não da
		#   cobertura).
		# A versão anterior usava 0.20/0.78/0.84/0.95: com a LUT de limiares
		# nova (derivada da distribuição real do campo) esses valores davam um
		# céu praticamente limpo no Parcial e frestas no Nublado.
		CLEAR: _p("Céu limpo", 0.04, 0.10, 0.0, 0.0, 0.0, 0.0, 0.12, 0.0, 1.0, false),
		PARTLY_CLOUDY: _p("Parcialmente nublado", 0.48, 0.55, 0.0, 0.0, 0.0, 0.0, 0.22, 0.0, 1.1, false),
		OVERCAST: _p("Nublado", 0.97, 0.80, 0.0, 0.05, 0.12, 0.0, 0.3, 0.0, 1.0, false),
		RAIN: _p("Chuva", 1.0, 0.86, 0.62, 0.16, 0.28, 0.05, 0.45, 0.85, 1.2, false),
		STORM: _p("Tempestade", 1.0, 0.94, 0.95, 0.3, 0.85, 0.8, 0.8, 1.0, 1.5, false),
		# A neblina usa `fog` ALTO (0.80) porque esse parâmetro agora governa TAMBÉM
		# a coerência do céu (ver `FOG_REFERENCE` no controlador). Com 0.60 o céu
		# ficava só 51% esbranquiçado — ainda azul saturado, que é o defeito D4.
		FOG: _p("Neblina", 0.30, 0.45, 0.0, 0.80, 0.0, 0.0, 0.12, 0.2, 0.9, false),

		# --------------------------------------------------- Noturnos ------
		NIGHT_CLEAR: _p("Noite estrelada", 0.04, 0.10, 0.0, 0.0, 0.0, 0.0, 0.1, 0.0, 0.9, true),
		NIGHT_PARTLY_CLOUDY: _p("Noite parcialmente nublada", 0.48, 0.55, 0.0, 0.0, 0.0, 0.0, 0.2, 0.0, 1.0, true),
		NIGHT_OVERCAST: _p("Noite nublada", 0.98, 0.80, 0.0, 0.06, 0.15, 0.0, 0.28, 0.0, 1.0, true),
		NIGHT_RAIN: _p("Noite chuvosa", 1.0, 0.86, 0.62, 0.18, 0.3, 0.08, 0.45, 0.9, 1.1, true),
		NIGHT_STORM: _p("Tempestade noturna", 1.0, 0.94, 0.95, 0.3, 0.85, 0.85, 0.8, 1.0, 1.4, true),
		NIGHT_FOG: _p("Neblina noturna", 0.32, 0.45, 0.0, 0.80, 0.0, 0.0, 0.12, 0.25, 0.8, true),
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