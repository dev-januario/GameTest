extends RefCounted
class_name ScenarioMesh
## Acumulador de geometria do cenário experimental.
##
## Junta triângulos de vários primitivos em UMA `ArrayMesh` por material, o que
## mantém o número de draw calls baixo (objetivo de desempenho do projeto).
##
## Diferenças em relação ao `MeshBuilder` antigo:
##  - trabalho em ESPAÇO DE MUNDO, com PILHA DE TRANSFORMAÇÃO (as casas são
##    autoradas em espaço local e giradas para a frente do lote);
##  - normais planas por triângulo (aspecto low-poly coerente com o jogo);
##  - UVs derivados da posição (os materiais usam mapeamento triplanar de mundo,
##    então o UV só evita avisos do compilador de shader).
##
## Não cria nós: quem constrói decide em qual Node3D pendurar o resultado.

var _pos := PackedVector3Array()
var _uv := PackedVector2Array()
## Normal EXPLÍCITA por vértice, paralela a `_pos`. `Vector3.ZERO` é o
## sentinela de "normal plana": `commit()` calcula a normal do triângulo como
## sempre. Só `quad_smooth()` grava normais explícitas.
##
## LIMITAÇÃO: só `commit()` usa este buffer. `commit_tiled`, `commit_in_rect`
## e `commit_smooth` recalculam as normais a partir das posições.
var _nrm := PackedVector3Array()

var _stack: Array[Transform3D] = [Transform3D.IDENTITY]
var _xform: Transform3D = Transform3D.IDENTITY


# --------------------------------------------------------- Transformações --

func push_transform(xform: Transform3D) -> void:
	_stack.append(_xform)
	_xform = _xform * xform


func pop_transform() -> void:
	if _stack.size() > 1:
		_xform = _stack.pop_back()


func set_transform(xform: Transform3D) -> void:
	_xform = xform


# ------------------------------------------------------------- Primitivas --

## Triângulo em espaço LOCAL (transformado pela pilha).
func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	_add_tri(_xform * a, _xform * b, _xform * c)


## Quadrilátero (a,b,c,d em ordem, anti-horário visto de fora) em espaço LOCAL.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(a, b, c)
	tri(a, c, d)


## Quadrilátero com a normal FORÇADA a apontar para `outward`.
##
## Existe porque `commit()` usa `(c-a).cross(b-a)` (o NEGATIVO do produto
## vetorial padrão) como normal. Escrever a ordem dos vértices "no olho" é
## frágil: basta trocar o sinal de um eixo para a face ficar virada para dentro
## do sólido e desaparecer no backface culling — foi exatamente a causa da
## "faixa verde" entre asfalto e calçada (as faces verticais do meio-fio e da
## laje estavam invertidas, deixando ver o gramado atrás).
##
## Aqui a ordem é escolhida em TEMPO DE EXECUÇÃO a partir da normal desejada,
## então a face nunca fica invertida, independentemente de como o perfil foi
## percorrido.
func quad_facing(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		outward: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(outward) < 0.0:
		quad(d, c, b, a)
	else:
		quad(a, b, c, d)


## Como `quad_facing`, mas com uma normal de SOMBREAMENTO por vértice
## (`na`..`nd`, apontando para fora da superfície, em espaço LOCAL). Serve a
## superfícies varridas ao longo de curvas: vértices vizinhos de segmentos
## diferentes recebem a mesma normal e o reflexo desliza pela curva em vez de
## acender um segmento plano de cada vez. A ordem dos vértices continua sendo
## decidida por `outward`, como em `quad_facing`.
func quad_smooth(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3,
		outward: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(outward) < 0.0:
		_tri_n(d, c, b, nd, nc, nb)
		_tri_n(d, b, a, nd, nb, na)
	else:
		_tri_n(a, b, c, na, nb, nc)
		_tri_n(a, c, d, na, nc, nd)


func _tri_n(a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3) -> void:
	_add_tri(_xform * a, _xform * b, _xform * c)
	var basis := _xform.basis
	var k := _nrm.size()
	_nrm[k - 3] = (basis * na).normalized()
	_nrm[k - 2] = (basis * nb).normalized()
	_nrm[k - 1] = (basis * nc).normalized()


## "Fita" vertical (parede) entre duas arestas verticais a→b (em XZ), do nível
## `y0` ao `y1`, com a normal horizontal apontando para `outward` (Vector2 em XZ).
func wall(a: Vector2, b: Vector2, y0: float, y1: float, outward: Vector2) -> void:
	quad_facing(
		Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y),
		Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y),
		Vector3(outward.x, 0.0, outward.y))


## Fita CONTÍNUA varrida ao longo de uma lista de SEÇÕES transversais.
##
## Cada seção é `{points: PackedVector3Array, normals: PackedVector3Array}` com
## o MESMO número de pontos, já em espaço de mundo, e representa o perfil
## transversal numa ESTAÇÃO do caminho. Entre duas seções consecutivas emite um
## quad por par de pontos do perfil.
##
## Se as duas seções trazem `band_normals` (uma normal por FAIXA do perfil,
## isto é, por par de pontos k..k+1), o quad da faixa k recebe essas normais
## por vértice (`quad_smooth`): ao longo do caminho a normal é a MESMA nos dois
## segmentos que dividem a estação (sombreamento contínuo na curva), e entre
## faixas cada uma mantém a sua (arestas do perfil vivas).
##
## Por que existe: `_curb_arc()` extruía o perfil POR SEGMENTO, recalculando o
## radial no ponto médio de cada um. Segmentos vizinhos tinham direções radiais
## diferentes, então as seções transversais não coincidiam e abriam cunhas em
## cada estação compartilhada — 26,2 mm na borda interna do topo do meio-fio e
## 45,8 mm na borda externa do pano de sarjeta (R=1,2 m, 12 segmentos). Por
## baixo dessas cunhas aparecia o plano de gramado: era a "grama entre asfalto
## e calçada" relatada.
##
## Aqui a seção de uma estação é calculada UMA vez e REUTILIZADA pelo segmento
## anterior e pelo seguinte, então o vão é zero por construção (topologia), não
## por tolerância. A normal de cada quad é a soma das normais dos quatro
## vértices envolvidos, o que mantém o sombreamento coerente através da junta.
## `skip_bands` (opcional): lista de indices de FAIXA do perfil a omitir,
## isto é, os quads entre o ponto k e k+1 cujo k está na lista. Serve para abrir
## o vão da boca de lobo apenas no pano de sarjeta, mantendo face/chanfro/topo
## contínuos. Fica como parâmetro (e não como seções diferentes) para preservar
## a garantia de topologia compartilhada entre estações.
func swept_sections(sections: Array, skip_bands: Array = []) -> void:
	if sections.size() < 2:
		return
	for i in range(sections.size() - 1):
		var s0: Dictionary = sections[i]
		var s1: Dictionary = sections[i + 1]
		var p0: PackedVector3Array = s0["points"]
		var p1: PackedVector3Array = s1["points"]
		var n0: PackedVector3Array = s0["normals"]
		var n1: PackedVector3Array = s1["normals"]
		var m := mini(p0.size(), p1.size())
		if m < 2:
			continue
		for k in range(m - 1):
			if skip_bands.has(k):
				continue
			var nrm := n0[k] + n0[k + 1] + n1[k] + n1[k + 1]
			if nrm.length_squared() < 1e-12:
				nrm = Vector3.UP
			if s0.has("band_normals") and s1.has("band_normals"):
				var b0: Vector3 = (s0["band_normals"] as PackedVector3Array)[k]
				var b1: Vector3 = (s1["band_normals"] as PackedVector3Array)[k]
				quad_smooth(p0[k], p0[k + 1], p1[k + 1], p1[k],
					b0, b0, b1, b1, nrm.normalized())
			else:
				quad_facing(p0[k], p0[k + 1], p1[k + 1], p1[k], nrm.normalized())


## Quadrilátero horizontal voltado para cima, dado o retângulo XZ e a altura y.
func quad_up(x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	var p00 := Vector3(x0, y, z0)
	var p10 := Vector3(x1, y, z0)
	var p11 := Vector3(x1, y, z1)
	var p01 := Vector3(x0, y, z1)
	quad(p00, p10, p11, p01)


## Quadrilátero horizontal voltado para BAIXO (teto visto de baixo).
func quad_down(x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	var p00 := Vector3(x0, y, z0)
	var p10 := Vector3(x1, y, z0)
	var p11 := Vector3(x1, y, z1)
	var p01 := Vector3(x0, y, z1)
	quad(p01, p11, p10, p00)


## Polígono horizontal voltado para CIMA, triangulado por EAR-CLIPPING.
##
## `poly` são os vértices no plano XZ em ordem de contorno. A orientação da
## face é escolhida em RUNTIME pela área assinada (shoelace), então a face
## nunca fica invertida — mesma garantia de `quad_facing`. Usado para a laje
## de esquina arredondada e para o fillet de asfalto.
##
## IMPORTANTE: usa `Geometry2D.triangulate_polygon` (ear-clipping), que aceita
## polígonos CÔNCAVOS. O "leque" a partir do vértice 0 NÃO serve: o arco do
## fillet de esquina é côncavo e o leque desenhava um triângulo cobrindo a
## SARJETA do arco (asfalto por cima do concreto) — era a causa da faixa de
## sarjeta "parar pela metade".
func polygon_up(poly: PackedVector2Array, y: float) -> void:
	_polygon_horizontal(poly, y, true)


## Idem, voltado para BAIXO.
func polygon_down(poly: PackedVector2Array, y: float) -> void:
	_polygon_horizontal(poly, y, false)


func _polygon_horizontal(poly: PackedVector2Array, y: float, up: bool) -> void:
	var n := poly.size()
	if n < 3:
		return
	# A ordem de cada triângulo é decidida pela NORMAL REAL do triângulo, com a
	# mesma convenção de `commit()` ((c-a) x (b-a)), como em `quad_facing()`.
	#
	# Antes a decisão vinha da área assinada do contorno de entrada, mas
	# `Geometry2D.triangulate_polygon` devolve os triângulos numa orientação
	# FIXA, independente do sentido do contorno. A inversão para contorno
	# horário virava a face para baixo: em metade dos quadrantes a laje de
	# esquina, o recorte de asfalto e o topo do nariz do canteiro sumiam no
	# backface culling, deixando ver o gramado.
	var want_y := 1.0 if up else -1.0
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		# Fallback defensivo: leque a partir do vértice 0 (só válido p/ convexo).
		idx = PackedInt32Array()
		for i in range(1, n - 1):
			idx.append_array([0, i, i + 1])
	for t in range(0, idx.size() - 2, 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		var a := Vector3(poly[ia].x, y, poly[ia].y)
		var b := Vector3(poly[ib].x, y, poly[ib].y)
		var c := Vector3(poly[ic].x, y, poly[ic].y)
		if (c - a).cross(b - a).y * want_y >= 0.0:
			tri(a, b, c)
		else:
			tri(a, c, b)


## Caixa alinhada aos eixos (6 faces), centrada em `center` com `size` total.
func box(center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var x0 := center.x - h.x
	var x1 := center.x + h.x
	var y0 := center.y - h.y
	var y1 := center.y + h.y
	var z0 := center.z - h.z
	var z1 := center.z + h.z
	# +Y (topo) e -Y (fundo)
	quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1))
	quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0))
	# -Z e +Z
	quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0))
	quad(Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1))
	# -X e +X
	quad(Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1))
	quad(Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0))


## Caixa com base assentada em `base_y` (mais prática para muros e paredes).
func box_on_ground(center_xz: Vector2, size: Vector3, base_y: float) -> void:
	box(Vector3(center_xz.x, base_y + size.y * 0.5, center_xz.y), size)


## Telhado de duas águas. `size` = (largura X, altura beiral→cume, comprimento Z).
## Base em `center.y` (ou seja, o beiral fica em center.y).
func gable_roof(center: Vector3, size: Vector3, overhang: float = 0.35) -> void:
	var hx := size.x * 0.5 + overhang
	var hz := size.z * 0.5 + overhang
	var base := center.y
	var top := center.y + size.y
	var ridge_z := center.z
	var x0 := center.x - hx
	var x1 := center.x + hx
	var z0 := center.z - hz
	var z1 := center.z + hz
	# Água voltada para -X e para +X.
	quad(Vector3(x0, base, z0), Vector3(x0, base, z1), Vector3(center.x, top, z1), Vector3(center.x, top, z0))
	quad(Vector3(center.x, top, z0), Vector3(center.x, top, z1), Vector3(x1, base, z1), Vector3(x1, base, z0))
	# Empenas triangulares (-Z e +Z).
	tri(Vector3(x0, base, z0), Vector3(center.x, top, ridge_z), Vector3(x1, base, z0))
	tri(Vector3(x1, base, z1), Vector3(center.x, top, ridge_z), Vector3(x0, base, z1))


## Telhado de quatro águas (pirâmide truncada a um cume curto) — variação.
func hip_roof(center: Vector3, size: Vector3, overhang: float = 0.35) -> void:
	var hx := size.x * 0.5 + overhang
	var hz := size.z * 0.5 + overhang
	var base := center.y
	var top := center.y + size.y
	var r := minf(hx, hz) * 0.18
	var x0 := center.x - hx
	var x1 := center.x + hx
	var z0 := center.z - hz
	var z1 := center.z + hz
	var rc := Vector3(center.x, top, center.z)
	# Quatro águas (trapézios), aproximadas por dois triângulos cada.
	quad(Vector3(x0, base, z0), Vector3(x0, base, z1), rc + Vector3(0, 0, r), rc + Vector3(0, 0, -r))
	quad(Vector3(x1, base, z1), Vector3(x1, base, z0), rc + Vector3(0, 0, -r), rc + Vector3(0, 0, r))
	quad(Vector3(x0, base, z1), Vector3(x1, base, z1), rc + Vector3(r, 0, 0), rc + Vector3(-r, 0, 0))
	quad(Vector3(x1, base, z0), Vector3(x0, base, z0), rc + Vector3(-r, 0, 0), rc + Vector3(r, 0, 0))


## Cilindro vertical (postes, troncos). `segments` baixo para estilo low-poly.
func cylinder(center: Vector3, radius: float, height: float, segments: int = 8,
		radius_top: float = -1.0) -> void:
	var rt := radius if radius_top < 0.0 else radius_top
	var y0 := center.y - height * 0.5
	var y1 := center.y + height * 0.5
	for s in segments:
		var a0 := TAU * float(s) / float(segments)
		var a1 := TAU * float(s + 1) / float(segments)
		var b0 := Vector3(center.x + cos(a0) * radius, y0, center.z + sin(a0) * radius)
		var b1 := Vector3(center.x + cos(a1) * radius, y0, center.z + sin(a1) * radius)
		var t0 := Vector3(center.x + cos(a0) * rt, y1, center.z + sin(a0) * rt)
		var t1 := Vector3(center.x + cos(a1) * rt, y1, center.z + sin(a1) * rt)
		quad(b0, b1, t1, t0)
		# Tampa superior.
		tri(Vector3(center.x, y1, center.z), t0, t1)


## Esfera achatada (copas de árvore), baixa contagem de polígonos.
func blob(center: Vector3, radius: float, scale: Vector3, segments: int = 8,
		rings: int = 5) -> void:
	var grid: Array[PackedVector3Array] = []
	for r in range(rings + 1):
		var v := float(r) / float(rings)
		var phi := v * PI
		var ry := cos(phi)
		var rr := sin(phi)
		var ring := PackedVector3Array()
		for s in segments:
			var a := TAU * float(s) / float(segments)
			var p := Vector3(cos(a) * rr, ry, sin(a) * rr) * radius
			ring.append(center + Vector3(p.x * scale.x, p.y * scale.y, p.z * scale.z))
		grid.append(ring)
	for r in rings:
		var top := grid[r]
		var bot := grid[r + 1]
		for s in segments:
			var s2 := (s + 1) % segments
			tri(top[s], bot[s], bot[s2])
			tri(top[s], bot[s2], top[s2])


## Copa ORGÂNICA: esfera com deformação por RUÍDO DE VALOR 3D determinístico.
##
## Cada vértice é deslocado ao longo do raio por duas oitavas de ruído (lobos
## grandes + detalhe fino), gerando uma silhueta irregular — sem "bolas" nem
## "cubos". O ruído é uma função pura da direção e de `seed_phase`, então a
## geometria é estável entre execuções (o cenário é reproduzível).
##
## `irregularity` controla a amplitude; `lobes` realça as protuberâncias.
func blob_organic(center: Vector3, radius: float, scale: Vector3,
		segments: int, rings: int, seed_phase: float,
		irregularity: float = 0.20, lobes: float = 0.5) -> void:
	var grid: Array[PackedVector3Array] = []
	for r in range(rings + 1):
		var v := float(r) / float(rings)
		var phi := v * PI
		var ry := cos(phi)
		var rr := sin(phi)
		var ring := PackedVector3Array()
		for s in segments:
			var a := TAU * float(s) / float(segments)
			var dir := Vector3(cos(a) * rr, ry, sin(a) * rr)
			# Deformação radial por ruído de valor 3D em duas escalas.
			var n := 0.0
			# Oitava ampla (deforma o VOLUME da copa).
			n += (_vnoise3(dir * 1.7 + Vector3(seed_phase, seed_phase * 0.7,
				seed_phase * 1.3)) - 0.5) * 2.0
			# Oitava média (assimetria suave — sem "espinhos").
			n += (_vnoise3(dir * 3.4 + Vector3(seed_phase * 1.7, 3.1,
				seed_phase)) - 0.5) * 0.55
			# Lobos verticais (protuberâncias de folhagem nas laterais/baixo).
			var lobe := maxf(0.0, 1.0 - absf(dir.y)) * lobes
			n += lobe * (_vnoise3(dir * 2.4 + Vector3(seed_phase * 2.3, 7.7,
				seed_phase * 0.5)) - 0.5) * 0.9
			var rr2 := radius * (1.0 + n * irregularity)
			var p := dir * rr2
			ring.append(center + Vector3(p.x * scale.x, p.y * scale.y, p.z * scale.z))
		grid.append(ring)
	for r in rings:
		var top := grid[r]
		var bot := grid[r + 1]
		for s in segments:
			var s2 := (s + 1) % segments
			tri(top[s], bot[s], bot[s2])
			tri(top[s], bot[s2], top[s2])


# --------------------------------------------------- Ruído de valor 3D -----

func _hash3(ix: int, iy: int, iz: int) -> float:
	var h := ix * 374761393 + iy * 668265263 + iz * 2147483647
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0x7fffffff) / float(0x7fffffff)


func _vnoise3(p: Vector3) -> float:
	var i := Vector3i(floori(p.x), floori(p.y), floori(p.z))
	var f := p - Vector3(i)
	# Smoothstep quíntico (derivadas contínuas → sem arestas).
	var u := Vector3(
		f.x * f.x * f.x * (f.x * (f.x * 6.0 - 15.0) + 10.0),
		f.y * f.y * f.y * (f.y * (f.y * 6.0 - 15.0) + 10.0),
		f.z * f.z * f.z * (f.z * (f.z * 6.0 - 15.0) + 10.0))
	var c000 := _hash3(i.x, i.y, i.z)
	var c100 := _hash3(i.x + 1, i.y, i.z)
	var c010 := _hash3(i.x, i.y + 1, i.z)
	var c110 := _hash3(i.x + 1, i.y + 1, i.z)
	var c001 := _hash3(i.x, i.y, i.z + 1)
	var c101 := _hash3(i.x + 1, i.y, i.z + 1)
	var c011 := _hash3(i.x, i.y + 1, i.z + 1)
	var c111 := _hash3(i.x + 1, i.y + 1, i.z + 1)
	var x00 := lerpf(c000, c100, u.x)
	var x10 := lerpf(c010, c110, u.x)
	var x01 := lerpf(c001, c101, u.x)
	var x11 := lerpf(c011, c111, u.x)
	return lerpf(lerpf(x00, x10, u.y), lerpf(x01, x11, u.y), u.z)


## Tubo ao longo de uma curva (braço curvo do poste, canos, cabos).
##
## `points` é a linha central no espaço LOCAL; `radius_fn` devolve o raio numa
## fração 0..1 ao longo da curva (permite afinar a ponta). Gera anéis ligados
## por quads, com tampas nas duas pontas.
func tube(points: PackedVector3Array, radius_fn: Callable, segments: int = 6) -> void:
	var n := points.size()
	if n < 2:
		return
	# Referência "para cima" para orientar o anel (evita torção quando a curva
	# é quase vertical).
	var up := Vector3.UP
	# Tangente inicial para escolher um vetor lateral estável.
	var t0 := (points[1] - points[0]).normalized()
	var ref := Vector3.RIGHT if absf(t0.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var rings: Array[PackedVector3Array] = []
	for i in n:
		var t: Vector3
		if i == 0:
			t = (points[1] - points[0]).normalized()
		elif i == n - 1:
			t = (points[n - 1] - points[n - 2]).normalized()
		else:
			t = (points[i + 1] - points[i - 1]).normalized()
		var side := t.cross(ref)
		if side.length_squared() < 0.0001:
			side = t.cross(up)
		side = side.normalized()
		var up2 := side.cross(t).normalized()
		var r := float(radius_fn.call(float(i) / float(n - 1)))
		var ring := PackedVector3Array()
		for s in segments:
			var a := TAU * float(s) / float(segments)
			ring.append(points[i] + side * (cos(a) * r) + up2 * (sin(a) * r))
		rings.append(ring)
	# Lateral do tubo.
	for i in range(n - 1):
		var ra := rings[i]
		var rb := rings[i + 1]
		for s in segments:
			var s2 := (s + 1) % segments
			quad(ra[s], ra[s2], rb[s2], rb[s])
	# Tampas.
	for s in segments:
		var s2 := (s + 1) % segments
		tri(points[0], rings[0][s2], rings[0][s])
		tri(points[n - 1], rings[n - 1][s], rings[n - 1][s2])


# ---------------------------------------------------------------- Commit --

func is_empty() -> bool:
	return _pos.is_empty()


## Emite SÓ os triângulos cujo centro cai no retângulo XZ dado (SETOR).
##
## Usado para dividir a geometria da cidade em 4 setores (quadrantes): cada
## setor vira uma malha própria e ganha frustum culling + occlusion culling
## independentes. Diferente de `commit_tiled`, NÃO recorta os triângulos
## (cada casa inteira cai num setor), preservando a geometria original.
func commit_in_rect(rect: Rect2) -> ArrayMesh:
	var am := ArrayMesh.new()
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in range(0, _pos.size(), 3):
		var a := _pos[i]
		var b := _pos[i + 1]
		var c := _pos[i + 2]
		var cx := (a.x + b.x + c.x) / 3.0
		var cz := (a.z + b.z + c.z) / 3.0
		if cx < rect.position.x or cx > rect.end.x or cz < rect.position.y or cz > rect.end.y:
			continue
		pos.append(a); pos.append(b); pos.append(c)
		uv.append(_uv[i]); uv.append(_uv[i + 1]); uv.append(_uv[i + 2])
	if pos.is_empty():
		return am
	var normals := _compute_normals(pos)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Finaliza a malha (normais planas por triângulo, exceto onde `quad_smooth`
## gravou normais explícitas).
##
## IMPORTANTE: o Godot considera FRONT FACE o triângulo com enrolamento
## horário visto pela câmera, então a normal "para fora" é o NEGATIVO do
## produto vetorial da regra da mão direita. Usar o produto "direto" deixava
## todas as superfícies viradas para baixo (escuras ao sol). Negamos aqui.
func commit() -> ArrayMesh:
	var am := ArrayMesh.new()
	if _pos.is_empty():
		return am
	var normals := PackedVector3Array()
	normals.resize(_pos.size())
	for i in range(0, _pos.size(), 3):
		var a := _pos[i]
		var b := _pos[i + 1]
		var c := _pos[i + 2]
		var n := (c - a).cross(b - a)
		n = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP
		for j in 3:
			var e := _nrm[i + j]
			normals[i + j] = e if e != Vector3.ZERO else n
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Faces para colisão trimesh (as mesmas posições, em triângulos simples).
func collision_faces() -> PackedVector3Array:
	return _pos


## Finaliza a malha com normais SUAVIZADAS (welding por posição).
##
## Ideal para superfícies curvas (copas de árvore): solda vértices coincidentes
## e calcula a normal média, produzindo sombreamento suave em vez de facetado.
## O compromisso é que arestas vivas também ficam suaves — por isso é usado
## apenas onde a forma é orgânica (folhagem), não em paredes/estruturas.
func commit_smooth() -> ArrayMesh:
	var am := ArrayMesh.new()
	if _pos.is_empty():
		return am
	# Welding por posição quantizada (evita duplicar quinas idênticas).
	var key_to_index := {}
	var verts := PackedVector3Array()
	var remap := PackedInt32Array()
	remap.resize(_pos.size())
	for i in _pos.size():
		var v := _pos[i]
		var key := Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))
		if key_to_index.has(key):
			remap[i] = key_to_index[key]
		else:
			var idx := verts.size()
			key_to_index[key] = idx
			remap[i] = idx
			verts.append(v)
	# Acumula normais por face (produto direto, negado — mesma convenção do commit).
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in verts.size():
		normals[i] = Vector3.ZERO
	for i in range(0, _pos.size(), 3):
		var a := _pos[i]
		var b := _pos[i + 1]
		var c := _pos[i + 2]
		var n := (c - a).cross(b - a)
		if n.length_squared() > 0.0000001:
			n = n.normalized()
			normals[remap[i]] += n
			normals[remap[i + 1]] += n
			normals[remap[i + 2]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.0000001 \
			else Vector3.UP
	var indices := PackedInt32Array()
	indices.resize(_pos.size())
	for i in _pos.size():
		indices[i] = remap[i]
	var uv := PackedVector2Array()
	uv.resize(verts.size())
	for i in verts.size():
		uv[i] = Vector2(verts[i].x, verts[i].z) * 0.25
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Finaliza a malha em VÁRIOS pedaços (tiles) por uma grade XZ de `tile_size`
## metros. Cada tile vira uma `ArrayMesh` própria, agrupada por célula.
##
## MOTIVO (iluminação noturna): o renderer Compatibility aplica no máximo
## `max_lights_per_object` luzes por OBJETO. Uma superfície única e gigante
## (asfalto, calçada, chão) recebia luz só das poucas luminárias mais próximas
## do centro da malha — os trechos distantes ficavam escuros. Dividindo em
## tiles pequenos, cada tile recebe as poucas luzes que realmente o cercam,
## com o limite PADRÃO (8), sem custo por-pixel extra.
##
## Devolve um Array de dicionários: { "center": Vector3, "mesh": ArrayMesh }.
## Cada tile é independente (geometria não indexada, por isso o split é exato).
func commit_tiled(tile_size: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _pos.is_empty():
		return out
	var ts := maxf(4.0, tile_size)

	# Limites do conjunto em XZ.
	var minx := INF
	var maxx := -INF
	var minz := INF
	var maxz := -INF
	for v in _pos:
		minx = minf(minx, v.x); maxx = maxf(maxx, v.x)
		minz = minf(minz, v.z); maxz = maxf(maxz, v.z)
	var cx0 := int(floor(minx / ts))
	var cx1 := int(floor(maxx / ts))
	var cz0 := int(floor(minz / ts))
	var cz1 := int(floor(maxz / ts))

	# Recorta cada triângulo por célula (Sutherland–Hodgman em XZ). As UVs são
	# recomputadas a partir da posição (os materiais usam triplanar de mundo).
	var tri_count := _pos.size() / 3
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var rx0 := float(cx) * ts
			var rx1 := rx0 + ts
			var rz0 := float(cz) * ts
			var rz1 := rz0 + ts
			var verts := PackedVector3Array()
			for t in tri_count:
				var i := t * 3
				var poly := PackedVector3Array([_pos[i], _pos[i + 1], _pos[i + 2]])
				poly = _clip_rect(poly, rx0, rz0, rx1, rz1)
				if poly.size() < 3:
					continue
				# Triangula em leque (polígono convexo resultante do recorte).
				for k in range(1, poly.size() - 1):
					verts.append(poly[0])
					verts.append(poly[k])
					verts.append(poly[k + 1])
			if verts.is_empty():
				continue
			var uv := PackedVector2Array()
			uv.resize(verts.size())
			for j in verts.size():
				uv[j] = Vector2(verts[j].x, verts[j].z) * 0.25
			var normals := _compute_normals(verts)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = uv
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var c := Vector3(rx0 + ts * 0.5, 0.0, rz0 + ts * 0.5)
			out.append({"center": c, "mesh": am})
	return out


## Recorta um polígono (XZ) contra o retângulo [x0,x1]×[z0,z1].
## Sutherland–Hodgman com 4 meias-arestas; mantém a altitude Y por interpolação.
func _clip_rect(poly: PackedVector3Array, x0: float, z0: float, x1: float,
		z1: float) -> PackedVector3Array:
	# Cada aresta: (eixo, valor, manter_maior). Eixo 0=X, 1=Z.
	var result := poly
	result = _clip_half(result, 0, x0, true)
	result = _clip_half(result, 0, x1, false)
	result = _clip_half(result, 1, z0, true)
	result = _clip_half(result, 1, z1, false)
	return result


func _clip_half(poly: PackedVector3Array, axis: int, bound: float,
		keep_greater: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := poly.size()
	if n == 0:
		return out
	var prev := poly[n - 1]
	var prev_in := _inside(prev, axis, bound, keep_greater)
	for k in n:
		var cur := poly[k]
		var cur_in := _inside(cur, axis, bound, keep_greater)
		if cur_in:
			if not prev_in:
				out.append(_edge_point(prev, cur, axis, bound))
			out.append(cur)
		elif prev_in:
			out.append(_edge_point(prev, cur, axis, bound))
		prev = cur
		prev_in = cur_in
	return out


func _inside(p: Vector3, axis: int, bound: float, keep_greater: bool) -> bool:
	var val := p.x if axis == 0 else p.z
	return val >= bound if keep_greater else val <= bound


## Ponto de interseção do segmento a→b com o plano (eixo = bound).
func _edge_point(a: Vector3, b: Vector3, axis: int, bound: float) -> Vector3:
	var av := a.x if axis == 0 else a.z
	var bv := b.x if axis == 0 else b.z
	var denom := bv - av
	var t := 0.0 if absf(denom) < 0.000001 else (bound - av) / denom
	t = clampf(t, 0.0, 1.0)
	return a.lerp(b, t)


## Normais planas por triângulo (negadas pela convenção de winding do Godot).
func _compute_normals(verts: PackedVector3Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in range(0, verts.size(), 3):
		var a := verts[i]
		var b := verts[i + 1]
		var c := verts[i + 2]
		var n := (c - a).cross(b - a)
		n = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP
		normals[i] = n
		normals[i + 1] = n
		normals[i + 2] = n
	return normals


# -------------------------------------------------------------- Internos --

func _add_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	_pos.append(a)
	_pos.append(b)
	_pos.append(c)
	_nrm.append(Vector3.ZERO)
	_nrm.append(Vector3.ZERO)
	_nrm.append(Vector3.ZERO)
	_uv.append(Vector2(a.x, a.z) * 0.25)
	_uv.append(Vector2(b.x, b.z) * 0.25)
	_uv.append(Vector2(c.x, c.z) * 0.25)