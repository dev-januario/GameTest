extends RefCounted
class_name RoadGeometry
## Geometria derivada de uma via, seguindo o relevo — FONTE ÚNICA de verdade.
##
## PROMPT 06: o bug de "asfalto flutuando / terreno atravessando a pista" vinha
## de desenhar cada via como um quadrilátero de 4 cantos com a altitude apenas
## das pontas. Uma via de ~160 m cruzando relevo de 25 m de resolução fica reta
## enquanto o terreno ondula — daí as frestas e os degraus.
##
## A correção: TODA superfície (pista, calçada, meio-fio, faixa) é SUBDIVIDIDA
## ao longo do comprimento e da largura, amostrando `height_at()` em cada
## vértice. A superfície acompanha o terreno célula a célula, sem flutuar nem
## afundar, e as transições ficam suaves.
##
## Larguras de calçada e perfil de pintura por categoria também vivem aqui, para
## mundo e mapa usarem a MESMA definição (consistência mapa↔mundo).

const CURB := CityTypes.CURB_HEIGHT
## Altura da superfície da pista acima do terreno (evita z-fighting com o chão).
const ROAD_LIFT := 0.035
## Passo máximo de subdivisão ao longo do comprimento (m).
const LENGTH_STEP := 6.0
## Passo máximo de subdivisão na largura (m).
const WIDTH_STEP := 2.5



## Classe de via com fallback seguro (dicts de ponte/trevo podem não ter "class").
static func _class_of(road: Dictionary) -> int:
	return int(road.get("class", CityTypes.RoadClass.STREET))

# ------------------------------------------------------ Larguras por classe --

## Largura da calçada (m) por categoria. Avenidas/comercial = calçadas amplas;
## residencial = compacta. Mantém a "cara" de cidade brasileira.
static func sidewalk_width(road_class: int) -> float:
	match road_class:
		CityTypes.RoadClass.HIGHWAY:
			return 2.2
		CityTypes.RoadClass.ARTERIAL:
			return 3.4
		CityTypes.RoadClass.AVENUE:
			return 3.0
		CityTypes.RoadClass.COMMERCIAL:
			return 2.8
		CityTypes.RoadClass.STREET:
			return 2.0
		CityTypes.RoadClass.RESIDENTIAL:
			return 1.6
		_:
			return 1.4


## Perfil de pintura por categoria (consistente com a hierarquia viária).
static func paint_profile(road_class: int) -> Dictionary:
	match road_class:
		CityTypes.RoadClass.HIGHWAY:
			return {"center": true, "center_color": "yellow", "lanes": 2,
				"parking": false, "median": true}
		CityTypes.RoadClass.ARTERIAL:
			return {"center": true, "center_color": "yellow", "lanes": 2,
				"parking": false, "median": true}
		CityTypes.RoadClass.AVENUE:
			return {"center": true, "center_color": "yellow", "lanes": 2,
				"parking": false, "median": false}
		CityTypes.RoadClass.COMMERCIAL:
			return {"center": true, "center_color": "yellow", "lanes": 1,
				"parking": true, "median": false}
		CityTypes.RoadClass.STREET:
			return {"center": false, "center_color": "white", "lanes": 1,
				"parking": true, "median": false}
		CityTypes.RoadClass.RESIDENTIAL:
			return {"center": false, "center_color": "white", "lanes": 1,
				"parking": true, "median": false}
		_:
			return {"center": false, "center_color": "white", "lanes": 1,
				"parking": false, "median": false}


## Largura total ocupada pela via no mundo (pista + calçadas dos dois lados).
static func full_width(road: Dictionary) -> float:
	return float(road["width"]) + 2.0 * sidewalk_width(_class_of(road))


# --------------------------------------------------------------- Vetores ----

static func direction(road: Dictionary) -> Vector2:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var d := b - a
	if d.length_squared() < 0.0001:
		return Vector2.RIGHT
	return d.normalized()


static func normal(road: Dictionary) -> Vector2:
	var d := direction(road)
	return Vector2(-d.y, d.x)


## Altura da superfície da PISTA num ponto: terreno + lift.
static func road_surface_y(road: Dictionary, p: Vector2, data: CityMapData) -> float:
	return data.height_at(p) + ROAD_LIFT


## Altura do TOPO da calçada num ponto: terreno + meio-fio.
static func sidewalk_top_y(p: Vector2, data: CityMapData) -> float:
	return data.height_at(p) + CURB


# ------------------------------------------------- Superfícies 3D (malha) ---

## Faixa 3D subdividida entre dois offsets laterais (off_a, off_b) ao longo da
## via. Cada vértice amostra a altitude via `y_fn`. Devolve quads 3D.
static func _strip_3d(road: Dictionary, off_a: float, off_b: float,
		data: CityMapData, y_fn: Callable, max_len: float = LENGTH_STEP,
		max_wid: float = WIDTH_STEP) -> Array[PackedVector3Array]:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var n := normal(road)
	var length := a.distance_to(b)
	var n_len := maxi(1, int(ceil(length / max_len)))
	var n_wid := maxi(1, int(ceil(absf(off_b - off_a) / max_wid)))
	var out: Array[PackedVector3Array] = []
	for i in n_len:
		var t0 := float(i) / float(n_len)
		var t1 := float(i + 1) / float(n_len)
		var base0 := a.lerp(b, t0)
		var base1 := a.lerp(b, t1)
		for j in n_wid:
			var w0 := float(j) / float(n_wid)
			var w1 := float(j + 1) / float(n_wid)
			var o0 := lerpf(off_a, off_b, w0)
			var o1 := lerpf(off_a, off_b, w1)
			var p00 := base0 + n * o0
			var p10 := base1 + n * o0
			var p11 := base1 + n * o1
			var p01 := base0 + n * o1
			out.append(PackedVector3Array([
				Vector3(p00.x, y_fn.call(p00), p00.y),
				Vector3(p10.x, y_fn.call(p10), p10.y),
				Vector3(p11.x, y_fn.call(p11), p11.y),
				Vector3(p01.x, y_fn.call(p01), p01.y),
			]))
	return out


## Quads 3D da PISTA (asfalto), subdivididos e seguindo o terreno.
static func road_quads_3d(road: Dictionary, data: CityMapData) -> Array[PackedVector3Array]:
	var half := float(road["width"]) * 0.5
	var y_fn := func(p: Vector2) -> float: return road_surface_y(road, p, data)
	return _strip_3d(road, -half, half, data, y_fn)


## Quads 3D de UMA calçada (lado +1/-1), no topo do meio-fio.
static func sidewalk_quads_3d(road: Dictionary, side: float,
		data: CityMapData) -> Array[PackedVector3Array]:
	var half := float(road["width"]) * 0.5
	var sw := sidewalk_width(_class_of(road))
	var off_in := half * side
	var off_out := (half + sw) * side
	var y_fn := func(p: Vector2) -> float: return sidewalk_top_y(p, data)
	return _strip_3d(road, off_in, off_out, data, y_fn)


## Faces verticais do MEIO-FIO (parede entre asfalto e calçada).
static func curb_quads_3d(road: Dictionary, side: float,
		data: CityMapData) -> Array[PackedVector3Array]:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var n := normal(road) * side
	var half := float(road["width"]) * 0.5
	var length := a.distance_to(b)
	var count := maxi(1, int(ceil(length / LENGTH_STEP)))
	var out: Array[PackedVector3Array] = []
	for i in count:
		var t0 := float(i) / float(count)
		var t1 := float(i + 1) / float(count)
		var base0 := a.lerp(b, t0) + n * half
		var base1 := a.lerp(b, t1) + n * half
		var y0 := data.height_at(base0)
		var y1 := data.height_at(base1)
		out.append(PackedVector3Array([
			Vector3(base0.x, y0, base0.y),
			Vector3(base1.x, y1, base1.y),
			Vector3(base1.x, y1 + CURB, base1.y),
			Vector3(base0.x, y0 + CURB, base0.y),
		]))
	return out


# ------------------------------------------------------- Marcações -----------

## Retângulo 3D fino (marcação de piso) centrado em `center`, eixo ao longo da
## via e largura `w`. Elevado `lift` acima do asfalto para não z-fightar.
static func marking_quad(center: Vector2, dir: Vector2, length: float,
		width: float, data: CityMapData, lift: float = ROAD_LIFT + 0.012) -> PackedVector3Array:
	var n := Vector2(-dir.y, dir.x)
	var h := length * 0.5
	var w := width * 0.5
	var corners := [
		center - dir * h - n * w,
		center + dir * h - n * w,
		center + dir * h + n * w,
		center - dir * h + n * w,
	]
	var out := PackedVector3Array()
	for p in corners:
		out.append(Vector3(p.x, data.height_at(p) + lift, p.y))
	return out


## Quadrilátero XZ (4 pontos) -> 3D com altitude do terreno + lift.
static func quad_xz_to_3d(poly: PackedVector2Array, data: CityMapData,
		lift: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in poly:
		out.append(Vector3(p.x, data.height_at(p) + lift, p.y))
	return out


## Quadrilátero da pista em XZ (usado pelo minimapa/ponte). Para o MUNDO use
## road_quads_3d (subdividido).
static func road_quad_xz(road: Dictionary) -> PackedVector2Array:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var n := normal(road)
	var half := float(road["width"]) * 0.5
	return PackedVector2Array([
		a - n * half, b - n * half, b + n * half, a + n * half,
	])


## AABB (XZ) aproximado de uma via (inclui calçadas), para culling rápido.
static func road_aabb(road: Dictionary) -> Rect2:
	var a: Vector2 = road["a"]
	var b: Vector2 = road["b"]
	var pad := float(road["width"]) * 0.5 + sidewalk_width(_class_of(road)) + 0.5
	var r := Rect2(a, Vector2.ZERO)
	r = r.expand(b)
	return r.grow(pad)
