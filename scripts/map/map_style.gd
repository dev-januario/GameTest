extends RefCounted
class_name MapStyle
## Estilo visual ÚNICO dos mapas (minimapa da HUD e mapa completo).
##
## Cartografia ESCURA e leve (change `restyle-map-gta-dark`): terra e quadras
## cinza-escuro, asfalto grafite com borda mais clara e traços brancos de faixa,
## pegadas planas dos prédios em cinza, parques e canteiros verde-escuro, água
## azul-petróleo. Símbolos de GPS: rota AZUL com brilho, pino VERMELHO, jogador
## em seta arredondada BRANCA com brilho azul-claro. Tudo plano — sem volume,
## sombra, árvore, calçada ou faixa de pedestre.
##
## Os dois mapas leem SÓ daqui, para as cores nunca divergirem.

# --- Áreas ----------------------------------------------------------------
const LAND := UiTheme.MAP_LAND
const BLOCK := Color("#2A2E33")
const PARK := Color("#2E4A2B")
const WATER := Color("#143A4A")
const SAND := Color("#4B4636")
const COAST_LINE := Color("#2C5A6E")
## Pegadas planas dos prédios (preenchimento e borda sutil).
const BUILDING := Color("#42474E")
const BUILDING_EDGE := Color("#585E66")

# --- Vias -----------------------------------------------------------------
const ROAD_FILL := Color("#36393E")
## Borda da via: MAIS CLARA que o asfalto (separa a via da terra e das quadras).
const ROAD_OUTLINE := Color("#5A5F66")
const RAILWAY := Color("#6A6F76")
## Canteiro central das avenidas (verde-escuro com a borda da via).
const MEDIAN_FILL := Color("#33502F")
const MEDIAN_OUTLINE_M := 0.5
## Traços de faixa (mesmo sentido) e linha central (sentidos opostos).
## Desligados: nem o minimapa nem o mapa grande desenham faixas.
const LANE_MARKS_ON := false
const LANE_DASH := Color(1.0, 1.0, 1.0, 0.70)
const LANE_CENTRE := Color(1.0, 1.0, 1.0, 0.85)
## Opacos para o minimapa (malhas sem transparência): branco sobre o asfalto.
const LANE_DASH_OPAQUE := Color("#BFC0C2")
const LANE_CENTRE_OPAQUE := Color("#DADBDC")

# --- Rota, destino e jogador ----------------------------------------------
## Rota: azul de GPS, com contorno mais fundo, brilho e um filete claro no meio.
const ROUTE := Color("#2E9BFF")
const ROUTE_OUTLINE := Color("#0B5FB8")
const ROUTE_CORE := Color("#CDEBFF")
## Brilho do mapa completo (translúcido) e do minimapa (opaco: azul a 35 % sobre a
## terra, sem transparência nem ordenação).
const ROUTE_GLOW := Color(0.18, 0.61, 1.0, 0.28)
const ROUTE_GLOW_OPAQUE := Color("#234B71")
## Pino do destino: vermelho (só o destino usa vermelho).
const DESTINATION := UiTheme.RED
## Jogador: seta branca com contorno e brilho azul-claro.
const PLAYER := Color(1, 1, 1)
const PLAYER_OUTLINE := UiTheme.SKY
const PLAYER_GLOW := Color(UiTheme.SKY, 0.35)
const HALO := Color(UiTheme.SKY, 0.16)

# --- Texto, balões e moldura ----------------------------------------------
const LABEL_TEXT := Color("#C8CDD5")
const LABEL_HALO := Color(0.06, 0.07, 0.08, 0.9)
## Nome escrito sobre a via: cinza bem clarinho, sem caixa nem balão.
const STREET_LABEL := Color("#A9B0BC")
const FRAME_DARK := UiTheme.INK
const FRAME_LIGHT := Color("#F2F3F5")
const READOUT_TEXT := UiTheme.TEXT
const READOUT_BG := UiTheme.MAP_PANEL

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


## Quebra uma polilinha em traços de `dash` m separados por `gap` m (conectores
## tracejados da rota). Devolve Array[PackedVector2Array] de 2 pontos.
static func dash_polylines(points: PackedVector2Array, dash: float, gap: float) -> Array:
	var out: Array = []
	var carry := 0.0          # distância já percorrida no ciclo traço+vão
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var len := a.distance_to(b)
		if len < 0.001:
			continue
		var d := (b - a) / len
		var t := 0.0
		while t < len:
			var phase := fmod(carry + t, dash + gap)
			if phase < dash:
				var run := minf(dash - phase, len - t)
				out.append(PackedVector2Array([a + d * t, a + d * (t + run)]))
				t += run
			else:
				t += minf(dash + gap - phase, len - t)
		carry = fmod(carry + len, dash + gap)
	return out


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


## Pino de destino: o pino de GPS padrão — gota VERMELHA com contorno branco,
## furo branco e sombra no chão. Nunca um X nem laranja.
static func draw_pin(canvas: CanvasItem, tip: Vector2, radius: float = 9.0) -> void:
	canvas.draw_set_transform(tip, 0.0, Vector2(1.0, 0.38))
	canvas.draw_circle(Vector2.ZERO, radius * 0.8, Color(0.0, 0.0, 0.0, 0.35))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var poly := pin_polygon(tip, radius)
	var outline := poly.duplicate()
	outline.append(poly[0])
	canvas.draw_polyline(outline, Color(1, 1, 1), maxf(2.0, radius * 0.32), true)
	canvas.draw_colored_polygon(poly, DESTINATION)
	var head := tip + Vector2(0.0, -radius * PIN_TIP_FACTOR)
	canvas.draw_circle(head, radius * 0.42, Color(1, 1, 1))


## Seta de navegação (chevron) vista de cima, SIMÉTRICA no eixo nariz–cauda e
## com os QUATRO cantos arredondados (nariz, asa direita, entalhe, asa
## esquerda). Nariz para cima, comprimento 1, centrada em (0, 0).
const PLANE_CORNERS := [Vector2(0.0, -0.5), Vector2(0.42, 0.5), Vector2(0.0, 0.22),
	Vector2(-0.42, 0.5)]
## Raio do arredondamento de cada canto (fração do comprimento).
const PLANE_ROUND := [0.13, 0.11, 0.07, 0.11]
## Pontos por canto (ímpar: o do meio é o vértice arredondado).
const PLANE_CORNER_STEPS := 5
## Índices no polígono: 0 = ponta do nariz (no eixo), asas e entalhe no meio de
## cada arco.
const PLANE_NOSE := 0
const PLANE_RIGHT := 5
const PLANE_NOTCH := 10
const PLANE_LEFT := 15


static func plane_template() -> PackedVector2Array:
	var arcs: Array = []
	var n := PLANE_CORNERS.size()
	for i in n:
		var c: Vector2 = PLANE_CORNERS[i]
		var prev: Vector2 = PLANE_CORNERS[(i - 1 + n) % n]
		var next: Vector2 = PLANE_CORNERS[(i + 1) % n]
		var r: float = PLANE_ROUND[i]
		var a := c + (prev - c).normalized() * r
		var b := c + (next - c).normalized() * r
		var arc := PackedVector2Array()
		for k in PLANE_CORNER_STEPS:
			var t := float(k) / float(PLANE_CORNER_STEPS - 1)
			# Bézier quadrática a → (canto) → b: curva tangente às duas arestas.
			arc.append(a * (1.0 - t) * (1.0 - t) + c * 2.0 * t * (1.0 - t) + b * t * t)
		arcs.append(arc)
	# Começa no MEIO do arco do nariz (índice 0 = ponta, no eixo).
	var half := PLANE_CORNER_STEPS / 2
	var out := PackedVector2Array()
	for k in range(half, PLANE_CORNER_STEPS):
		out.append((arcs[0] as PackedVector2Array)[k])
	for i in range(1, n):
		out.append_array(arcs[i])
	for k in range(0, half):
		out.append((arcs[0] as PackedVector2Array)[k])
	out[0].x = 0.0
	return out


## Seta em tela: centrada em `center`, nariz apontando para `screen_dir`, com
## `length` px de comprimento.
static func plane_polygon(center: Vector2, screen_dir: Vector2, length: float) -> PackedVector2Array:
	var dir := screen_dir.normalized() if screen_dir.length() > 0.001 else Vector2.UP
	var rot := Vector2.UP.angle_to(dir)
	var out := PackedVector2Array()
	for p in plane_template():
		out.append(center + p.rotated(rot) * length)
	return out


## Marcador do jogador: seta arredondada branca com contorno e brilho azul-claro,
## apontando para `screen_dir` (frente do personagem na tela).
static func draw_player(canvas: CanvasItem, center: Vector2, screen_dir: Vector2,
		length: float = 22.0) -> void:
	draw_player_polygon(canvas, plane_polygon(center, screen_dir, length), length)


## Desenha a seta a partir do polígono já posicionado na tela (ver índices
## `PLANE_*`) — o minimapa passa o polígono projetado no chão, em perspectiva.
## Camadas: brilho azul (polígono ampliado), sombra, contorno azul, branco.
static func draw_player_polygon(canvas: CanvasItem, poly: PackedVector2Array,
		length: float = 22.0) -> void:
	if poly.size() < 3:
		return
	var centre := Vector2.ZERO
	for p in poly:
		centre += p
	centre /= float(poly.size())
	var glow := PackedVector2Array()
	var shadow := PackedVector2Array()
	for p in poly:
		glow.append(centre + (p - centre) * 1.35)
		shadow.append(p + Vector2(0.0, 1.6))
	canvas.draw_colored_polygon(glow, PLAYER_GLOW)
	canvas.draw_colored_polygon(shadow, Color(0, 0, 0, 0.30))
	var outline := poly.duplicate()
	outline.append(poly[0])
	canvas.draw_polyline(outline, PLAYER_OUTLINE, maxf(2.2, length * 0.10), true)
	canvas.draw_colored_polygon(poly, PLAYER)
	if poly.size() > PLANE_NOTCH:
		canvas.draw_line(poly[PLANE_NOSE].lerp(poly[PLANE_NOTCH], 0.18), poly[PLANE_NOTCH],
				Color(PLAYER_OUTLINE, 0.55), maxf(1.0, length * 0.05), true)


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
