extends RefCounted
class_name MapStyle
## Estilo visual ÚNICO dos mapas (minimapa da HUD e mapa completo).
##
## Paleta CLARA e limpa: terra cinza bem claro, quadras um pouco mais escuras,
## verde suave para praças/parques, azul-claro para água e vias brancas com
## contorno cinza-azulado. Rota roxa, destino laranja, jogador azul (cores de
## `UiTheme`). Só o necessário para se localizar — sem calçada, faixa, árvore
## ou mobiliário.
##
## Os dois mapas leem SÓ daqui, para as cores nunca divergirem.

# --- Áreas ----------------------------------------------------------------
const LAND := Color("#F2F3F5")
const BLOCK := Color("#E3E5E9")
const PARK := Color("#C9E7C1")
const WATER := Color("#A9D3EC")
const SAND := Color("#F3EBD3")
const COAST_LINE := Color("#8FBBD6")

# --- Vias -----------------------------------------------------------------
const ROAD_FILL := Color("#FFFFFF")
const ROAD_OUTLINE := Color("#C3CBD8")
const RAILWAY := Color("#B4B8C0")
## Canteiro central das avenidas (faixa verde clara com contorno da via).
const MEDIAN_FILL := Color("#D9EAD3")
const MEDIAN_OUTLINE_M := 0.5

# --- Rota, destino e jogador ----------------------------------------------
const ROUTE := UiTheme.PURPLE_STRONG
const ROUTE_OUTLINE := UiTheme.PURPLE_STRONG_DEEP
## Pino do destino: laranja (ação).
const DESTINATION := UiTheme.ORANGE
## Jogador: azul com contorno branco (a rota é roxa).
const PLAYER := UiTheme.SKY_STRONG
const PLAYER_OUTLINE := Color(1, 1, 1)
const HALO := Color(1.0, 1.0, 1.0, 0.55)

# --- Texto, balões e moldura ----------------------------------------------
const LABEL_TEXT := UiTheme.INK_MUTED
const LABEL_HALO := Color(1.0, 1.0, 1.0, 0.9)
## Nome escrito sobre a via: cinza bem clarinho, sem caixa nem balão.
const STREET_LABEL := Color("#A9B0BC")
const FRAME_DARK := UiTheme.INK
const FRAME_LIGHT := Color("#F2F3F5")
const READOUT_TEXT := UiTheme.INK
const READOUT_BG := Color(1.0, 1.0, 1.0, 0.82)

## Largura MÍNIMA das vias no mapa (m), por classe: garante a hierarquia
## (rodovia/arterial > avenida > rua > residencial/acesso) e que nenhuma rua
## suma. A via é desenhada com a sua largura real quando ela é maior — assim
## quem está no asfalto aparece em cima da via no mapa.
const ROAD_WIDTH_M := {
	CityTypes.RoadClass.HIGHWAY: 11.0,
	CityTypes.RoadClass.ARTERIAL: 10.0,
	CityTypes.RoadClass.AVENUE: 8.5,
	CityTypes.RoadClass.COMMERCIAL: 6.5,
	CityTypes.RoadClass.STREET: 5.5,
	CityTypes.RoadClass.RESIDENTIAL: 4.5,
	CityTypes.RoadClass.ACCESS: 4.0,
}
## Espessura do contorno de cada lado da via (fração da largura, com limites).
const ROAD_OUTLINE_FRACTION := 0.06
const ROAD_OUTLINE_MIN_M := 0.5
const ROAD_OUTLINE_MAX_M := 1.2
## Largura mínima de uma via na tela (px).
const ROAD_MIN_SCREEN_PX := 2.0
## Largura da fita da rota no chão (m) e do seu contorno.
const ROUTE_WIDTH_M := 3.2
const ROUTE_OUTLINE_M := 0.6


static func road_width(road_class: int) -> float:
	return float(ROAD_WIDTH_M.get(road_class, ROAD_WIDTH_M[CityTypes.RoadClass.STREET]))


## Largura de desenho de uma via de `CityMapData.roads` (m): a real, com o
## mínimo da classe.
static func map_road_width(road: Dictionary) -> float:
	var cls := int(road.get("class", CityTypes.RoadClass.STREET))
	return maxf(road_width(cls), float(road.get("width", 0.0)))


## Espessura do contorno (m, de cada lado) para uma via de largura `width`.
static func road_outline(width: float) -> float:
	return clampf(width * ROAD_OUTLINE_FRACTION, ROAD_OUTLINE_MIN_M, ROAD_OUTLINE_MAX_M)


## Distância legível: "850 m" abaixo de 1 km (arredondada a 10 m) e
## "12,9 km" (uma casa, vírgula) a partir de 1 km.
static func format_distance(metres: float) -> String:
	var m := maxf(0.0, metres)
	if m < 999.5:
		return "%d m" % int(roundf(m / 10.0) * 10.0)
	var km := roundf(m / 100.0) / 10.0
	return ("%.1f km" % km).replace(".", ",")


## Tempo a pé legível: "4 min a pé" (arredonda para cima, mínimo 1 min).
static func format_walk_time(seconds: float) -> String:
	var minutes := maxi(1, int(ceil(maxf(0.0, seconds) / 60.0)))
	return "%d min a pé" % minutes


## Altura total do pino (px) para um raio de cabeça `radius`.
const PIN_TIP_FACTOR := 1.9
static func pin_height(radius: float) -> float:
	return radius * (PIN_TIP_FACTOR + 1.0)


## Contorno do pino em gota: cabeça redonda e laterais tangentes até a ponta
## (`tip`, no chão).
static func pin_polygon(tip: Vector2, radius: float, segments: int = 28) -> PackedVector2Array:
	var dist := radius * PIN_TIP_FACTOR
	var head := tip + Vector2(0.0, -dist)
	var theta := acos(radius / dist)
	# Ângulo (tela) do centro da cabeça para a ponta = +90°. Os pontos de
	# tangência ficam a ±theta dele; o arco passa por cima da cabeça.
	var start := PI * 0.5 + theta
	var sweep := TAU - theta * 2.0
	var pts := PackedVector2Array([tip])
	for i in segments + 1:
		var a := start + sweep * float(i) / segments
		pts.append(head + Vector2(cos(a), sin(a)) * radius)
	return pts


## Pino de destino: gota laranja com contorno branco, furo branco e sombra no chão.
static func draw_pin(canvas: CanvasItem, tip: Vector2, radius: float = 9.0) -> void:
	canvas.draw_set_transform(tip, 0.0, Vector2(1.0, 0.38))
	canvas.draw_circle(Vector2.ZERO, radius * 0.8, Color(0.0, 0.0, 0.0, 0.22))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var poly := pin_polygon(tip, radius)
	var outline := poly.duplicate()
	outline.append(poly[0])
	canvas.draw_polyline(outline, Color(1, 1, 1), maxf(2.0, radius * 0.32), true)
	canvas.draw_colored_polygon(poly, DESTINATION)
	var head := tip + Vector2(0.0, -radius * PIN_TIP_FACTOR)
	canvas.draw_circle(head, radius * 0.42, Color(1, 1, 1))


## Aviãozinho de papel visto de cima, SIMÉTRICO (espelhado no eixo
## nariz–cauda): nariz, asa direita, entalhe da cauda, asa esquerda. Nariz para
## cima, comprimento 1, centrado em (0, 0). O índice 0 é o nariz.
const PLANE_TEMPLATE := [Vector2(0.0, -0.5), Vector2(0.40, 0.5), Vector2(0.0, 0.2),
	Vector2(-0.40, 0.5)]


static func plane_template() -> PackedVector2Array:
	return PackedVector2Array(PLANE_TEMPLATE)


## Aviãozinho em tela: centrado em `center`, nariz apontando para `screen_dir`,
## com `length` px de comprimento.
static func plane_polygon(center: Vector2, screen_dir: Vector2, length: float) -> PackedVector2Array:
	var dir := screen_dir.normalized() if screen_dir.length() > 0.001 else Vector2.UP
	var rot := Vector2.UP.angle_to(dir)
	var out := PackedVector2Array()
	for p in plane_template():
		out.append(center + p.rotated(rot) * length)
	return out


## Marcador do jogador: aviãozinho azul claro com contorno branco e sombra suave,
## apontando para `screen_dir` (frente do personagem na tela). Uma dobra central
## mais clara dá a leitura de papel sem quebrar a simetria.
static func draw_player(canvas: CanvasItem, center: Vector2, screen_dir: Vector2,
		length: float = 22.0) -> void:
	draw_player_polygon(canvas, plane_polygon(center, screen_dir, length), length)


## Desenha o aviãozinho a partir do polígono já posicionado na tela (nariz,
## asa direita, cauda, asa esquerda) — o minimapa passa o polígono projetado no
## chão, em perspectiva.
static func draw_player_polygon(canvas: CanvasItem, poly: PackedVector2Array,
		length: float = 22.0) -> void:
	var shadow := PackedVector2Array()
	for p in poly:
		shadow.append(p + Vector2(0.0, 1.6))
	canvas.draw_colored_polygon(shadow, Color(0, 0, 0, 0.22))
	var outline := poly.duplicate()
	outline.append(poly[0])
	canvas.draw_polyline(outline, PLAYER_OUTLINE, maxf(2.2, length * 0.11), true)
	canvas.draw_colored_polygon(poly, PLAYER)
	canvas.draw_line(poly[0], poly[2], PLAYER.lightened(0.35), maxf(1.0, length * 0.05), true)


# ------------------------------------------------------- Nomes de rua ----

const STREET_ABBREVIATIONS := [
	["Avenida ", "Av. "], ["Rua ", "R. "], ["Travessa ", "Tv. "],
	["Alameda ", "Al. "], ["Praça ", "Pç. "], ["Estrada ", "Estr. "],
	["Rodovia ", "Rod. "], ["Largo ", "Lg. "], ["Viaduto ", "Vd. "],
]


## Nome curto para escrever na via: "Avenida Principal" → "Av. Principal".
static func abbreviate_street(street_name: String) -> String:
	for pair in STREET_ABBREVIATIONS:
		if street_name.begins_with(pair[0]):
			return String(pair[1]) + street_name.substr(String(pair[0]).length())
	return street_name
