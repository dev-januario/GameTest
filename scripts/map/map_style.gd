extends RefCounted
class_name MapStyle
## Estilo visual ÚNICO dos mapas (minimapa da HUD e mapa completo).
##
## Paleta clara e limpa, inspirada em apps de navegação: terra cinza bem claro,
## quadras um pouco mais escuras, verde suave para praças/parques, azul-claro
## para água e vias brancas com contorno cinza-azulado. Só o necessário para se
## localizar — sem calçada, faixa, árvore ou mobiliário.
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

# --- Rota, destino e jogador ----------------------------------------------
const ROUTE := Color("#7B2FF7")
const ROUTE_OUTLINE := Color("#5A1BC4")
const PLAYER := Color("#7B2FF7")
const PLAYER_OUTLINE := Color(1, 1, 1)
const HALO := Color(1.0, 1.0, 1.0, 0.55)

# --- Texto, balões e moldura ----------------------------------------------
const LABEL_TEXT := Color("#5B6472")
const LABEL_HALO := Color(1.0, 1.0, 1.0, 0.9)
const BALLOON_FILL := Color("#7B2FF7")
const BALLOON_TEXT := Color(1, 1, 1)
const FRAME_DARK := Color("#1E2433")
const FRAME_LIGHT := Color("#F2F3F5")
const READOUT_TEXT := Color("#1E2433")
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


## Pino de destino: gota com a ponta em `tip` (no chão) e um furo branco.
static func draw_pin(canvas: CanvasItem, tip: Vector2, radius: float = 7.0) -> void:
	var head := tip + Vector2(0.0, -radius * 2.1)
	var shadow := Color(0.0, 0.0, 0.0, 0.18)
	canvas.draw_set_transform(tip, 0.0, Vector2(1.0, 0.4))
	canvas.draw_circle(Vector2.ZERO, radius * 0.7, shadow)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var left := head + Vector2(-radius * 0.86, radius * 0.5)
	var right := head + Vector2(radius * 0.86, radius * 0.5)
	canvas.draw_colored_polygon(PackedVector2Array([left, right, tip]), ROUTE_OUTLINE)
	canvas.draw_circle(head, radius, ROUTE_OUTLINE)
	canvas.draw_circle(head, radius - 1.2, ROUTE)
	canvas.draw_circle(head, radius * 0.38, Color(1, 1, 1))


## Marcador do jogador: ponto roxo com contorno branco e uma seta branca
## apontando para `screen_dir` (direção da frente do personagem na tela).
static func draw_player(canvas: CanvasItem, center: Vector2, screen_dir: Vector2,
		radius: float = 7.0) -> void:
	var dir := screen_dir.normalized() if screen_dir.length() > 0.001 else Vector2.UP
	canvas.draw_circle(center + Vector2(0.0, 1.0), radius + 2.4, Color(0, 0, 0, 0.18))
	canvas.draw_circle(center, radius + 2.0, PLAYER_OUTLINE)
	canvas.draw_circle(center, radius, PLAYER)
	var side := Vector2(-dir.y, dir.x)
	var tip := center + dir * (radius * 0.78)
	var base := center - dir * (radius * 0.30)
	var arrow := PackedVector2Array([
		tip, base + side * (radius * 0.55), center + dir * (radius * 0.02),
		base - side * (radius * 0.55),
	])
	canvas.draw_colored_polygon(arrow, Color(1, 1, 1))
