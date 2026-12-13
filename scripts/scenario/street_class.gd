extends RefCounted
class_name StreetClass
## CLASSES DE RUA — o padrão de faixas e de sinalização de cada tipo de rua.
##
## Cada BRAÇO de rua (do cruzamento até a outra ponta) declara a sua classe em
## `ScenarioPlan.street_arms()`, e a classe decide o que é pintado nele. Um
## braço novo da mesma classe recebe a mesma sinalização só por ser declarado.
##
## Classes:
##   AVENUE_CONNECTED  rua ligada a uma avenida (change
##                     `add-avenue-street-class-markings`).
##   AVENUE            avenida com canteiro: cada braço tem as duas pistas, a
##                     que chega ao cruzamento e a que sai dele (change
##                     `add-avenue-lane-markings`).
##   (rua ligada a outra rua: ainda não definida; virá numa change própria.)
##
## MÃO DE DIREÇÃO: pela direita, como no Brasil. Quem vai para a avenida anda
## no sentido `−dir` e usa a faixa à SUA direita; quem sai da avenida usa a
## outra, do lado oposto da linha amarela.
##
## COORDENADAS DO BRAÇO: `s` é a distância ao centro do cruzamento ao longo de
## `dir` (que aponta para longe da avenida); `t` é o deslocamento lateral,
## positivo para o lado da faixa de aproximação. `world(arm, s, t)` converte.

const AVENUE_CONNECTED := "avenue_connected"
const AVENUE := "avenue"

# ------------------------------------------------ Rua ligada à avenida -----
# Faixas, de dentro para fora em |t|: circulação 0–3 m, estacionamento 3–6 m
# (as larguras são as da rua: `ScenarioPlan.STREET_CIRC_W`, `STREET_PARKING_W`).

const LINE_W := 0.10             # linha central e contorno da vaga
const STOP_W := 0.40             # linha de retenção
const STOP_OFFSET := 1.6         # retenção depois do fim da faixa de pedestre
const CENTER_SOLID_LEN := 10.0   # trecho contínuo da linha central
const CENTER_DASH := 2.0         # traço da linha central
const CENTER_GAP := 2.0          # espaço da linha central
const PARKING_CLEAR := 5.0       # vaga a 5 m do alinhamento da avenida (CTB)
const END_CLEAR := 1.0           # fim antes do fim do asfalto (praça)
const EDGE_CLEAR := 0.2          # folga até a sarjeta (= PAINT_CLEAR)

# ------------------------------------------------------------ Avenida ------
# Cada pista, do canteiro para fora: ciclovia, circulação, circulação,
# estacionamento. A linha entre as duas faixas de circulação é BRANCA (mesmo
# sentido); separadas das da rua para poderem ser ajustadas à parte.

const LANE_SOLID_LEN := 10.0     # trecho contínuo depois da retenção
const LANE_DASH := 2.0           # traço da linha entre faixas
const LANE_GAP := 2.0            # espaço da linha entre faixas


## Lado da faixa de aproximação de um braço: a direita de quem anda em `−dir`.
## A direita de um sentido `v` no plano XZ (y para cima) é `(−v.y, v.x)`.
static func approach_side(dir: Vector2) -> Vector2:
	var travel := -dir
	return Vector2(-travel.y, travel.x)


## Ponto do mundo (XZ) a partir das coordenadas do braço.
static func world(arm: Dictionary, s: float, t: float) -> Vector2:
	var dir: Vector2 = arm["dir"]
	return dir * s + approach_side(dir) * t


## Peças de tinta de um braço, já no mundo:
## `{poly: PackedVector2Array, color: "white"|"yellow", kind: String}`.
## As peças não se sobrepõem (cada ponto tem no máximo uma camada de tinta).
static func markings(arm: Dictionary) -> Array[Dictionary]:
	match String(arm["class"]):
		AVENUE_CONNECTED:
			return _avenue_connected(arm)
		AVENUE:
			return _avenue(arm)
	push_error("StreetClass: classe desconhecida '%s'" % arm["class"])
	return []


static func _avenue_connected(arm: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hw := LINE_W * 0.5
	var edge := float(arm["asphalt_edge"]) - EDGE_CLEAR          # 5,45
	var lane := float(arm["lane_w"])                              # 3,0
	var stop0 := float(arm["crosswalk_end"]) + STOP_OFFSET        # 20,6
	var stop1 := stop0 + STOP_W                                   # 21,0
	var far := float(arm["asphalt_end"]) - END_CLEAR              # 44,65
	var bay0 := maxf(float(arm["avenue_alignment"]) + PARKING_CLEAR, stop1)  # 21,1

	# Linha central: contínua a partir da retenção, depois tracejada (só traços
	# inteiros antes de `far`).
	var solid_end := stop0 + CENTER_SOLID_LEN
	out.append(_piece(arm, stop0, solid_end, -hw, hw, "yellow", "center_solid"))
	var s := solid_end + CENTER_GAP
	while s + CENTER_DASH <= far + 1e-6:
		out.append(_piece(arm, s, s + CENTER_DASH, -hw, hw, "yellow", "center_dash"))
		s += CENTER_DASH + CENTER_GAP

	# Retenção: só na faixa de aproximação, da borda da linha central até a
	# folga da sarjeta (passa também pela ponta da faixa de estacionamento).
	out.append(_piece(arm, stop0, stop1, hw, edge, "white", "stop_line"))

	# Vagas dos dois lados: contorno de 4 peças sem sobreposição (lados longos
	# inteiros, lados curtos entre eles).
	for q in [1.0, -1.0]:
		var t_in := lane
		var t_out := edge
		var a := minf(q * t_in, q * t_out)
		var b := maxf(q * t_in, q * t_out)
		out.append(_piece(arm, bay0, far, a, a + LINE_W, "white", "parking_bay"))
		out.append(_piece(arm, bay0, far, b - LINE_W, b, "white", "parking_bay"))
		out.append(_piece(arm, bay0, bay0 + LINE_W, a + LINE_W, b - LINE_W,
			"white", "parking_bay"))
		out.append(_piece(arm, far - LINE_W, far, a + LINE_W, b - LINE_W,
			"white", "parking_bay"))
	return out


## Avenida: `t > 0` é a pista que CHEGA ao cruzamento (retenção, linha
## contínua e depois tracejada, vaga depois da retenção); `t < 0` é a pista que
## SAI (linha já tracejada depois da faixa de pedestre, vaga a 5 m do
## alinhamento da rua).
static func _avenue(arm: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hw := LINE_W * 0.5
	var inner := float(arm["bike_outer"]) + EDGE_CLEAR                # 4,8
	var edge := float(arm["asphalt_edge"]) - EDGE_CLEAR              # 13,05
	var lane := float(arm["lane_w"])                                  # 3,0
	var line_t := float(arm["bike_outer"]) + lane                     # 7,6
	var bay_t := line_t + lane                                        # 10,6
	var stop0 := float(arm["crosswalk_end"]) + STOP_OFFSET            # 13,0
	var stop1 := stop0 + STOP_W                                       # 13,4
	var far := float(arm["road_end"]) - END_CLEAR                     # 49,0
	var bay_min := float(arm["street_alignment"]) + PARKING_CLEAR     # 13,0

	# Pista que chega: retenção, linha contínua e depois tracejada.
	out.append(_piece(arm, stop0, stop1, inner, edge, "white", "stop_line"))
	var solid_end := stop1 + LANE_SOLID_LEN
	out.append(_piece(arm, stop1, solid_end, line_t - hw, line_t + hw, "white", "lane_solid"))
	_dashes(out, arm, solid_end + LANE_GAP, far, line_t - hw, line_t + hw)
	# Pista que sai: já tracejada, com um espaço depois da faixa de pedestre.
	_dashes(out, arm, float(arm["crosswalk_end"]) + LANE_GAP, far,
		-line_t - hw, -line_t + hw)

	# Vagas junto à calçada nas duas pistas.
	_bay(out, arm, maxf(bay_min, stop1 + LINE_W), far, bay_t, edge)
	_bay(out, arm, bay_min, far, -edge, -bay_t)
	return out


## Traços inteiros de `LANE_DASH` a partir de `s0`, até `s_max`.
static func _dashes(out: Array[Dictionary], arm: Dictionary, s0: float, s_max: float,
		t0: float, t1: float) -> void:
	var s := s0
	while s + LANE_DASH <= s_max + 1e-6:
		out.append(_piece(arm, s, s + LANE_DASH, t0, t1, "white", "lane_dash"))
		s += LANE_DASH + LANE_GAP


## Contorno de vaga em 4 peças sem sobreposição: lados longos inteiros, lados
## curtos entre eles. `a < b` em `t`.
static func _bay(out: Array[Dictionary], arm: Dictionary, s0: float, s1: float,
		a: float, b: float) -> void:
	out.append(_piece(arm, s0, s1, a, a + LINE_W, "white", "parking_bay"))
	out.append(_piece(arm, s0, s1, b - LINE_W, b, "white", "parking_bay"))
	out.append(_piece(arm, s0, s0 + LINE_W, a + LINE_W, b - LINE_W, "white", "parking_bay"))
	out.append(_piece(arm, s1 - LINE_W, s1, a + LINE_W, b - LINE_W, "white", "parking_bay"))


static func _piece(arm: Dictionary, s0: float, s1: float, t0: float, t1: float,
		color: String, kind: String) -> Dictionary:
	return {
		"poly": PackedVector2Array([world(arm, s0, t0), world(arm, s1, t0),
			world(arm, s1, t1), world(arm, s0, t1)]),
		"color": color,
		"kind": kind,
	}
