extends RefCounted
class_name PoiIcons
## Ícones vetoriais dos pontos de interesse, desenhados por código.
##
## Cada categoria tem um GLIFO PRÓPRIO (sem repetir símbolo entre categorias),
## desenhado com primitivas de CanvasItem (linhas, círculos, polígonos). Assim
## não dependemos de atlas de texturas nem de fontes com emoji — funciona em
## qualquer máquina e é legível no mapa reduzido.
##
## Uso: PoiIcons.draw_icon(canvas, category, center, radius, color)

const CATEGORY_GLYPH := {
	"clothing_casual": "shirt",
	"clothing_sports": "shirt_run",
	"luxury": "diamond",
	"thrift": "tag",
	"beachwear": "swimsuit",
	"pawnshop": "coins",
	"accessories": "glasses",
	"gun_shop": "pistol",
	"gun_shop_premium": "pistol_star",
	"hunting": "crosshair",
	"barber": "scissors",
	"salon": "hair",
	"tattoo": "needle",
	"pharmacy": "cross_pharma",
	"restaurant": "fork_knife",
	"snack": "burger",
	"drive_thru": "car_arrow",
	"bar": "glass",
	"pub": "beer",
	"liquor": "bottle",
	"convenience": "store",
	"supermarket": "cart",
	"grocery": "basket",
	"fuel": "fuel",
	"dealership": "car",
	"mechanic": "wrench",
	"gym": "dumbbell",
	"fight_center": "fist",
	"nightclub": "disco",
	"adult_club": "heart",
	"amusement_park": "ferris",
	"cinema": "clapper",
	"airport": "plane",
	"heliport": "helicopter",
	"marina": "boat",
	"dock": "anchor",
	"subway": "subway",
	"train_station": "train",
	"bus_stop": "bus",
	"bank": "bank",
	"jewelry": "gem",
	"hospital": "cross_med",
	"police": "badge",
	"beach": "umbrella",
	"waterfront_leisure": "wave",
	"swim_test_area": "swimmer",
	"park": "tree",
}


## Desenha o ícone dentro de um "badge" circular de raio fixo, garantindo que
## TODOS os pontos de interesse tenham o MESMO tamanho visual e alinhamento,
## independentemente da forma do glifo. O glifo ocupa ~66% do raio do badge.
static func draw_badge(canvas: CanvasItem, category: String, center: Vector2,
		radius: float, color: Color) -> void:
	# Disco de fundo branco com contorno para legibilidade em qualquer zoom.
	canvas.draw_circle(center, radius, Color(1, 1, 1, 0.96))
	canvas.draw_arc(center, radius - 0.5, 0.0, TAU, 24, color, maxf(1.4, radius * 0.16), true)
	# Glifo interno, proporcional e centrado.
	draw_icon(canvas, category, center, radius * 0.66, color)


static func draw_icon(canvas: CanvasItem, category: String, center: Vector2,
		radius: float, color: Color) -> void:
	var glyph := String(CATEGORY_GLYPH.get(category, "dot"))
	var r := radius
	var lw := maxf(1.0, r * 0.28)
	var pts := PackedVector2Array()

	match glyph:
		"dot":
			canvas.draw_circle(center, r * 0.5, color)
		"shirt":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.5), center + Vector2(-r * 0.35, -r * 0.85),
				center + Vector2(0, -r * 0.6), center + Vector2(r * 0.35, -r * 0.85),
				center + Vector2(r * 0.7, -r * 0.5), center + Vector2(r * 0.45, -r * 0.15),
				center + Vector2(r * 0.45, r * 0.8), center + Vector2(-r * 0.45, r * 0.8),
				center + Vector2(-r * 0.45, -r * 0.15)])
			canvas.draw_colored_polygon(pts, color)
		"shirt_run":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.5), center + Vector2(0, -r * 0.85),
				center + Vector2(r * 0.7, -r * 0.5), center + Vector2(r * 0.45, -r * 0.15),
				center + Vector2(r * 0.45, r * 0.8), center + Vector2(-r * 0.45, r * 0.8),
				center + Vector2(-r * 0.45, -r * 0.15)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(-r * 0.2, r * 0.1),
				center + Vector2(r * 0.3, r * 0.1), Color(0, 0, 0, 0.4), lw * 0.5)
		"diamond":
			pts = PackedVector2Array([
				center + Vector2(0, -r * 0.8), center + Vector2(r * 0.6, 0),
				center + Vector2(0, r * 0.8), center + Vector2(-r * 0.6, 0)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(-r * 0.6, 0), center + Vector2(r * 0.6, 0),
				Color(0, 0, 0, 0.35), lw * 0.4)
		"tag":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.8, -r * 0.6), center + Vector2(r * 0.2, -r * 0.6),
				center + Vector2(r * 0.8, 0), center + Vector2(r * 0.2, r * 0.6),
				center + Vector2(-r * 0.8, r * 0.6)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_circle(center + Vector2(-r * 0.45, 0), r * 0.16, Color(0, 0, 0, 0.45))
		"swimsuit":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.4), center + Vector2(r * 0.7, -r * 0.4),
				center + Vector2(r * 0.3, r * 0.6), center + Vector2(-r * 0.3, r * 0.6)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(-r * 0.5, -r * 0.65),
				center + Vector2(0, -r * 0.4), color, lw)
			canvas.draw_line(center + Vector2(r * 0.5, -r * 0.65),
				center + Vector2(0, -r * 0.4), color, lw)
		"coins":
			canvas.draw_circle(center + Vector2(-r * 0.3, r * 0.2), r * 0.42, color)
			canvas.draw_circle(center + Vector2(r * 0.3, -r * 0.2), r * 0.42, color)
			canvas.draw_circle(center + Vector2(-r * 0.3, r * 0.2), r * 0.2, Color(0, 0, 0, 0.3))
		"glasses":
			canvas.draw_arc(center + Vector2(-r * 0.38, 0), r * 0.32, 0, TAU, 16, color, lw)
			canvas.draw_arc(center + Vector2(r * 0.38, 0), r * 0.32, 0, TAU, 16, color, lw)
			canvas.draw_line(center + Vector2(-r * 0.06, 0), center + Vector2(r * 0.06, 0), color, lw)
		"pistol":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.35), center + Vector2(r * 0.7, -r * 0.35),
				center + Vector2(r * 0.7, -r * 0.05), center + Vector2(-r * 0.05, -r * 0.05),
				center + Vector2(-r * 0.15, r * 0.65), center + Vector2(-r * 0.45, r * 0.65),
				center + Vector2(-r * 0.35, -r * 0.05), center + Vector2(-r * 0.7, -r * 0.05)])
			canvas.draw_colored_polygon(pts, color)
		"pistol_star":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.1), center + Vector2(r * 0.6, -r * 0.1),
				center + Vector2(r * 0.6, r * 0.15), center + Vector2(-r * 0.15, r * 0.15),
				center + Vector2(-r * 0.25, r * 0.8), center + Vector2(-r * 0.5, r * 0.8)])
			canvas.draw_colored_polygon(pts, color)
			_draw_star(canvas, center + Vector2(r * 0.55, -r * 0.5), r * 0.28, color)
		"crosshair":
			canvas.draw_arc(center, r * 0.6, 0, TAU, 18, color, lw)
			canvas.draw_line(center + Vector2(-r * 0.85, 0), center + Vector2(r * 0.85, 0), color, lw * 0.7)
			canvas.draw_line(center + Vector2(0, -r * 0.85), center + Vector2(0, r * 0.85), color, lw * 0.7)
		"scissors":
			canvas.draw_line(center + Vector2(-r * 0.7, -r * 0.7), center + Vector2(r * 0.4, r * 0.4), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.7, r * 0.7), center + Vector2(r * 0.4, -r * 0.4), color, lw)
			canvas.draw_circle(center + Vector2(r * 0.55, r * 0.55), r * 0.22, color)
			canvas.draw_circle(center + Vector2(r * 0.55, -r * 0.55), r * 0.22, color)
		"hair":
			canvas.draw_arc(center, r * 0.65, PI, TAU, 16, color, lw * 1.4)
			canvas.draw_line(center + Vector2(-r * 0.65, 0), center + Vector2(-r * 0.65, r * 0.6), color, lw)
			canvas.draw_line(center + Vector2(r * 0.65, 0), center + Vector2(r * 0.65, r * 0.6), color, lw)
		"needle":
			canvas.draw_line(center + Vector2(-r * 0.7, r * 0.7), center + Vector2(r * 0.5, -r * 0.5), color, lw)
			canvas.draw_circle(center + Vector2(r * 0.55, -r * 0.55), r * 0.2, color)
			canvas.draw_line(center + Vector2(-r * 0.7, r * 0.7), center + Vector2(-r * 0.3, r * 0.3), color, lw * 0.6)
		"cross_pharma":
			_draw_cross(canvas, center, r * 0.75, color)
			canvas.draw_circle(center, r * 0.85, Color(color.r, color.g, color.b, 0.0))
			canvas.draw_arc(center, r * 0.85, 0, TAU, 20, color, lw * 0.7)
		"fork_knife":
			canvas.draw_line(center + Vector2(-r * 0.4, -r * 0.8), center + Vector2(-r * 0.4, r * 0.8), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.65, -r * 0.8), center + Vector2(-r * 0.65, -r * 0.1), color, lw * 0.6)
			canvas.draw_line(center + Vector2(-r * 0.15, -r * 0.8), center + Vector2(-r * 0.15, -r * 0.1), color, lw * 0.6)
			pts = PackedVector2Array([
				center + Vector2(r * 0.3, -r * 0.8), center + Vector2(r * 0.6, -r * 0.5),
				center + Vector2(r * 0.45, r * 0.8), center + Vector2(r * 0.25, r * 0.8)])
			canvas.draw_colored_polygon(pts, color)
		"burger":
			canvas.draw_arc(center + Vector2(0, -r * 0.15), r * 0.75, PI, TAU, 14, color, lw * 2.2)
			canvas.draw_line(center + Vector2(-r * 0.75, 0), center + Vector2(r * 0.75, 0), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.7, r * 0.35), center + Vector2(r * 0.7, r * 0.35), color, lw)
			canvas.draw_arc(center + Vector2(0, r * 0.5), r * 0.75, 0, PI, 14, color, lw * 2.2)
		"car_arrow":
			_draw_car(canvas, center + Vector2(0, r * 0.15), r * 0.8, color)
			canvas.draw_line(center + Vector2(r * 0.2, -r * 0.9), center + Vector2(r * 0.2, -r * 0.35), color, lw)
			canvas.draw_line(center + Vector2(r * 0.05, -r * 0.5), center + Vector2(r * 0.2, -r * 0.35), color, lw)
			canvas.draw_line(center + Vector2(r * 0.35, -r * 0.5), center + Vector2(r * 0.2, -r * 0.35), color, lw)
		"glass":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.6, -r * 0.7), center + Vector2(r * 0.6, -r * 0.7),
				center + Vector2(r * 0.1, r * 0.1), center + Vector2(-r * 0.1, r * 0.1)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(0, r * 0.1), center + Vector2(0, r * 0.7), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.35, r * 0.7), center + Vector2(r * 0.35, r * 0.7), color, lw)
		"beer":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.5, -r * 0.5), Vector2(r * 0.8, r * 1.1)), color)
			canvas.draw_arc(center + Vector2(r * 0.4, 0), r * 0.3, -PI * 0.5, PI * 0.5, 10, color, lw)
			canvas.draw_line(center + Vector2(-r * 0.3, -r * 0.5), center + Vector2(-r * 0.3, -r * 0.85), color, lw)
			canvas.draw_line(center + Vector2(0.1 * r, -r * 0.5), center + Vector2(0.1 * r, -r * 0.85), color, lw)
		"bottle":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.35, -r * 0.1), Vector2(r * 0.7, r * 0.9)), color)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.15, -r * 0.75), Vector2(r * 0.3, r * 0.65)), color)
		"store":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.7, -r * 0.1), Vector2(r * 1.4, r * 0.9)), color)
			pts = PackedVector2Array([
				center + Vector2(-r * 0.8, -r * 0.1), center + Vector2(0, -r * 0.8),
				center + Vector2(r * 0.8, -r * 0.1)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.18, r * 0.25), Vector2(r * 0.36, r * 0.55)),
				Color(0, 0, 0, 0.4))
		"cart":
			canvas.draw_line(center + Vector2(-r * 0.7, -r * 0.5), center + Vector2(-r * 0.5, -r * 0.5), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.5, -r * 0.5), center + Vector2(-r * 0.2, r * 0.4), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.2, r * 0.4), center + Vector2(r * 0.65, r * 0.4), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.35, -r * 0.1), center + Vector2(r * 0.7, -r * 0.1), color, lw)
			canvas.draw_line(center + Vector2(r * 0.7, -r * 0.1), center + Vector2(r * 0.65, r * 0.4), color, lw)
			canvas.draw_circle(center + Vector2(0, r * 0.65), r * 0.16, color)
			canvas.draw_circle(center + Vector2(r * 0.5, r * 0.65), r * 0.16, color)
		"basket":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.75, -r * 0.1), center + Vector2(r * 0.75, -r * 0.1),
				center + Vector2(r * 0.5, r * 0.7), center + Vector2(-r * 0.5, r * 0.7)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_arc(center + Vector2(0, -r * 0.1), r * 0.45, PI, TAU, 12, color, lw)
		"fuel":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.5, -r * 0.6), Vector2(r * 0.7, r * 1.2)), color)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.35, -r * 0.45), Vector2(r * 0.4, r * 0.4)),
				Color(0, 0, 0, 0.4))
			canvas.draw_line(center + Vector2(r * 0.2, -r * 0.1), center + Vector2(r * 0.55, -r * 0.1), color, lw)
			canvas.draw_line(center + Vector2(r * 0.55, -r * 0.1), center + Vector2(r * 0.55, r * 0.55), color, lw)
		"car":
			_draw_car(canvas, center, r * 0.9, color)
		"wrench":
			canvas.draw_line(center + Vector2(-r * 0.6, r * 0.6), center + Vector2(r * 0.4, -r * 0.4), color, lw * 1.4)
			canvas.draw_arc(center + Vector2(r * 0.5, -r * 0.5), r * 0.3, -0.6, PI * 1.3, 12, color, lw)
		"dumbbell":
			canvas.draw_line(center + Vector2(-r * 0.5, 0), center + Vector2(r * 0.5, 0), color, lw * 1.3)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.75, -r * 0.4), Vector2(r * 0.25, r * 0.8)), color)
			canvas.draw_rect(Rect2(center + Vector2(r * 0.5, -r * 0.4), Vector2(r * 0.25, r * 0.8)), color)
		"fist":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.5, -r * 0.4), Vector2(r * 1.0, r * 0.8)),
				color, true)
			canvas.draw_line(center + Vector2(-r * 0.5, -r * 0.05), center + Vector2(r * 0.5, -r * 0.05), color, lw * 0.5)
			canvas.draw_line(center + Vector2(-r * 0.5, r * 0.25), center + Vector2(r * 0.5, r * 0.25), color, lw * 0.5)
		"disco":
			canvas.draw_circle(center, r * 0.7, color)
			canvas.draw_circle(center, r * 0.2, Color(0, 0, 0, 0.45))
			for k in 8:
				var ang := TAU * float(k) / 8.0
				canvas.draw_line(center + Vector2(cos(ang), sin(ang)) * r * 0.25,
					center + Vector2(cos(ang), sin(ang)) * r * 0.65, Color(0, 0, 0, 0.35), lw * 0.4)
		"heart":
			canvas.draw_circle(center + Vector2(-r * 0.28, -r * 0.15), r * 0.38, color)
			canvas.draw_circle(center + Vector2(r * 0.28, -r * 0.15), r * 0.38, color)
			pts = PackedVector2Array([
				center + Vector2(-r * 0.62, -r * 0.02), center + Vector2(r * 0.62, -r * 0.02),
				center + Vector2(0, r * 0.7)])
			canvas.draw_colored_polygon(pts, color)
		"ferris":
			canvas.draw_arc(center + Vector2(0, -r * 0.1), r * 0.6, 0, TAU, 20, color, lw * 0.7)
			for k in 6:
				var ang := TAU * float(k) / 6.0
				var p := center + Vector2(0, -r * 0.1) + Vector2(cos(ang), sin(ang)) * r * 0.6
				canvas.draw_circle(p, r * 0.12, color)
			canvas.draw_line(center + Vector2(0, r * 0.5), center + Vector2(0, r * 0.75), color, lw)
		"clapper":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.7, -r * 0.2), center + Vector2(r * 0.7, -r * 0.2),
				center + Vector2(r * 0.7, r * 0.7), center + Vector2(-r * 0.7, r * 0.7)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(-r * 0.7, -r * 0.2), center + Vector2(-r * 0.55, -r * 0.75),
				color, lw * 1.4)
			canvas.draw_line(center + Vector2(r * 0.7, -r * 0.2), center + Vector2(r * 0.55, -r * 0.75),
				color, lw * 1.4)
		"plane":
			pts = PackedVector2Array([
				center + Vector2(0, -r * 0.85), center + Vector2(r * 0.15, -r * 0.2),
				center + Vector2(r * 0.85, r * 0.2), center + Vector2(r * 0.85, r * 0.4),
				center + Vector2(r * 0.12, r * 0.25), center + Vector2(r * 0.1, r * 0.65),
				center + Vector2(r * 0.3, r * 0.8), center + Vector2(0, r * 0.85),
				center + Vector2(-r * 0.3, r * 0.8), center + Vector2(-r * 0.1, r * 0.65),
				center + Vector2(-r * 0.12, r * 0.25), center + Vector2(-r * 0.85, r * 0.4),
				center + Vector2(-r * 0.85, r * 0.2), center + Vector2(-r * 0.15, -r * 0.2)])
			canvas.draw_colored_polygon(pts, color)
		"helicopter":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.4, -r * 0.05), Vector2(r * 0.8, r * 0.55)), color)
			canvas.draw_line(center + Vector2(-r * 0.9, -r * 0.5), center + Vector2(r * 0.9, -r * 0.5), color, lw)
			canvas.draw_line(center + Vector2(0, -r * 0.5), center + Vector2(0, -r * 0.05), color, lw)
			canvas.draw_line(center + Vector2(r * 0.4, r * 0.2), center + Vector2(r * 0.85, r * 0.2), color, lw * 0.7)
		"boat":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.8, r * 0.2), center + Vector2(r * 0.8, r * 0.2),
				center + Vector2(r * 0.45, r * 0.65), center + Vector2(-r * 0.45, r * 0.65)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(0, r * 0.2), center + Vector2(0, -r * 0.75), color, lw)
			pts = PackedVector2Array([
				center + Vector2(0, -r * 0.7), center + Vector2(r * 0.5, r * 0.1),
				center + Vector2(0, r * 0.1)])
			canvas.draw_colored_polygon(pts, color)
		"anchor":
			canvas.draw_arc(center + Vector2(0, r * 0.1), r * 0.65, 0, PI, 16, color, lw)
			canvas.draw_line(center + Vector2(0, -r * 0.7), center + Vector2(0, r * 0.6), color, lw)
			canvas.draw_line(center + Vector2(-r * 0.35, -r * 0.45), center + Vector2(r * 0.35, -r * 0.45), color, lw)
			canvas.draw_arc(center + Vector2(0, -r * 0.7), r * 0.18, 0, TAU, 12, color, lw)
		"subway":
			canvas.draw_circle(center, r * 0.75, color)
			canvas.draw_circle(center, r * 0.45, Color(0, 0, 0, 0.4))
			canvas.draw_line(center + Vector2(-r * 0.4, r * 0.2), center + Vector2(r * 0.4, r * 0.2), color, lw * 0.6)
		"train":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.55, -r * 0.6), Vector2(r * 1.1, r * 1.0)), color)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.35, -r * 0.45), Vector2(r * 0.7, r * 0.35)),
				Color(0, 0, 0, 0.4))
			canvas.draw_line(center + Vector2(-r * 0.45, r * 0.55), center + Vector2(-r * 0.7, r * 0.85), color, lw)
			canvas.draw_line(center + Vector2(r * 0.45, r * 0.55), center + Vector2(r * 0.7, r * 0.85), color, lw)
		"bus":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.7, -r * 0.55), Vector2(r * 1.4, r * 1.0)), color)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.55, -r * 0.4), Vector2(r * 1.1, r * 0.35)),
				Color(0, 0, 0, 0.4))
			canvas.draw_circle(center + Vector2(-r * 0.4, r * 0.55), r * 0.16, color)
			canvas.draw_circle(center + Vector2(r * 0.4, r * 0.55), r * 0.16, color)
		"bank":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.8, -r * 0.35), center + Vector2(0, -r * 0.8),
				center + Vector2(r * 0.8, -r * 0.35)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.8, -r * 0.35), Vector2(r * 1.6, r * 0.15)), color)
			for k in 4:
				var x := -r * 0.55 + float(k) * r * 0.37
				canvas.draw_line(center + Vector2(x, -r * 0.1), center + Vector2(x, r * 0.5), color, lw * 0.8)
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.85, r * 0.55), Vector2(r * 1.7, r * 0.2)), color)
		"gem":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.6, -r * 0.3), center + Vector2(r * 0.6, -r * 0.3),
				center + Vector2(r * 0.35, r * 0.15), center + Vector2(0, r * 0.75),
				center + Vector2(-r * 0.35, r * 0.15)])
			canvas.draw_colored_polygon(pts, color)
			canvas.draw_line(center + Vector2(-r * 0.6, -r * 0.3), center + Vector2(r * 0.6, -r * 0.3),
				Color(0, 0, 0, 0.35), lw * 0.5)
		"cross_med":
			_draw_cross(canvas, center, r * 0.8, color)
		"badge":
			pts = PackedVector2Array([
				center + Vector2(0, -r * 0.85), center + Vector2(r * 0.65, -r * 0.55),
				center + Vector2(r * 0.5, r * 0.35), center + Vector2(0, r * 0.85),
				center + Vector2(-r * 0.5, r * 0.35), center + Vector2(-r * 0.65, -r * 0.55)])
			canvas.draw_colored_polygon(pts, color)
			_draw_star(canvas, center, r * 0.28, Color(0, 0, 0, 0.45))
		"umbrella":
			canvas.draw_arc(center + Vector2(0, -r * 0.1), r * 0.8, PI, TAU, 16, color, lw * 2.0)
			canvas.draw_line(center + Vector2(0, -r * 0.1), center + Vector2(0, r * 0.7), color, lw)
			canvas.draw_arc(center + Vector2(-r * 0.15, r * 0.7), r * 0.15, 0, PI, 8, color, lw)
		"wave":
			for row in 2:
				var y := -r * 0.2 + float(row) * r * 0.45
				canvas.draw_polyline(PackedVector2Array([
					center + Vector2(-r * 0.8, y), center + Vector2(-r * 0.4, y - r * 0.22),
					center + Vector2(0, y), center + Vector2(r * 0.4, y - r * 0.22),
					center + Vector2(r * 0.8, y)]), color, lw)
		"swimmer":
			canvas.draw_circle(center + Vector2(-r * 0.55, -r * 0.2), r * 0.2, color)
			canvas.draw_line(center + Vector2(-r * 0.4, -r * 0.05), center + Vector2(r * 0.4, r * 0.15), color, lw * 1.3)
			canvas.draw_line(center + Vector2(r * 0.4, r * 0.15), center + Vector2(r * 0.7, -r * 0.2), color, lw)
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(-r * 0.8, r * 0.5), center + Vector2(-r * 0.4, r * 0.3),
				center + Vector2(0, r * 0.5), center + Vector2(r * 0.4, r * 0.3),
				center + Vector2(r * 0.8, r * 0.5)]), color, lw * 0.6)
		"tree":
			canvas.draw_rect(Rect2(center + Vector2(-r * 0.12, r * 0.1), Vector2(r * 0.24, r * 0.6)), color)
			canvas.draw_circle(center + Vector2(0, -r * 0.35), r * 0.55, color)
		_:
			canvas.draw_circle(center, r * 0.5, color)


static func _draw_cross(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var t := r * 0.36
	canvas.draw_rect(Rect2(center + Vector2(-t * 0.5, -r), Vector2(t, r * 2.0)), color)
	canvas.draw_rect(Rect2(center + Vector2(-r, -t * 0.5), Vector2(r * 2.0, t)), color)


static func _draw_star(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var ang := -PI * 0.5 + TAU * float(k) / 10.0
		var rad := r if k % 2 == 0 else r * 0.45
		pts.append(center + Vector2(cos(ang), sin(ang)) * rad)
	canvas.draw_colored_polygon(pts, color)


static func _draw_car(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	canvas.draw_rect(Rect2(center + Vector2(-r * 0.8, -r * 0.2), Vector2(r * 1.6, r * 0.6)), color)
	var roof := PackedVector2Array([
		center + Vector2(-r * 0.45, -r * 0.2), center + Vector2(-r * 0.25, -r * 0.6),
		center + Vector2(r * 0.3, -r * 0.6), center + Vector2(r * 0.5, -r * 0.2)])
	canvas.draw_colored_polygon(roof, color)
	canvas.draw_circle(center + Vector2(-r * 0.45, r * 0.45), r * 0.2, color)
	canvas.draw_circle(center + Vector2(r * 0.45, r * 0.45), r * 0.2, color)


## Rótulos curtos para a legenda do mapa completo.
static func short_label(category: String) -> String:
	return EstablishmentDefs.label(category)
