extends RefCounted
class_name TextureFactory
## Fábrica de texturas PROCEDURAIS, geradas uma única vez e compartilhadas.
##
## Objetivo visual: tirar o aspecto de "superfície lisa de plástico" e dar
## granulação natural (asfalto, concreto, grama, areia, telha, madeira, tecido).
##
## Desempenho:
##  - cada textura é gerada em CPU uma única vez e fica em cache ESTÁTICO
##    (todas as instâncias de CityKit no mesmo processo reaproveitam);
##  - resolução moderada (256×256; 512×512 só no asfalto/grama, onde a
##    repetição aparece mais), com mipmaps;
##  - escrita direta em PackedByteArray (sem set_pixel por pixel).
##
## As texturas são em escala de cinza com leve variação de tom: o material
## multiplica a textura pela cor de albedo, então a MESMA textura serve para
## várias cores (e as cores por instância do MultiMesh continuam funcionando).

static var _cache: Dictionary = {}


# --------------------------------------------------------------- API -----

## Asfalto: granulação fina + manchas de desgaste e pedriscos claros.
static func asphalt() -> ImageTexture:
	return _cached("asphalt", 512, _gen_asphalt)


## Calçada: placas de concreto com juntas e desgaste.
static func sidewalk() -> ImageTexture:
	return _cached("sidewalk", 512, _gen_sidewalk)


## Grama: manchas de tom (verde claro/seco) e granulação.
static func grass() -> ImageTexture:
	return _cached("grass", 512, _gen_grass)


## Areia: granulação fina e ondulações suaves.
static func sand() -> ImageTexture:
	return _cached("sand", 256, _gen_sand)


## Telha cerâmica: fileiras com juntas escalonadas.
static func roof_tile() -> ImageTexture:
	return _cached("roof_tile", 256, _gen_roof_tile)


## Concreto: manchas, poros e pequenas fissuras.
static func concrete() -> ImageTexture:
	return _cached("concrete", 256, _gen_concrete)


## Madeira/casca: fibras verticais.
static func wood() -> ImageTexture:
	return _cached("wood", 256, _gen_wood)


## Folhagem: aglomerados de folhas (usada com cor por instância).
static func foliage() -> ImageTexture:
	return _cached("foliage", 256, _gen_foliage)


## Tecido (jeans/algodão): trama fina.
static func fabric() -> ImageTexture:
	return _cached("fabric", 256, _gen_fabric)


## Pele: micro-variação muito sutil.
static func skin() -> ImageTexture:
	return _cached("skin", 256, _gen_skin)


## Metal: estrias horizontais discretas.
static func metal() -> ImageTexture:
	return _cached("metal", 256, _gen_metal)


# --------------------------------------------------- Normal maps (PBR) ----

## Normal map derivado da MESMA textura de altura (albedo) — sem custo de
## autoria: a luminância de cada gerador serve de campo de altura e o Sobel
## produz a normal tangente. `strength` controla a profundidade aparente.
##
## Cacheado por `"n:" + key`. `strength` só é aplicado na primeira geração.
## Forca do relevo derivado da luminancia. Os tres materiais PETREOS foram
## reduzidos: o relevo vem da MESMA luminancia do albedo, entao um valor alto
## conta o grão duas vezes (albedo + normal) e produz a superfície "arenosa".
## Agora a normal só acrescenta a rugosidade moderada pedida, sem competir com
## a textura.
const _NORMAL_STRENGTH := {
	"asphalt": 0.20, "sidewalk": 0.32, "concrete": 0.28, "roof_tile": 1.0,
	"wood": 0.9, "metal": 0.35, "foliage": 1.0, "sand": 0.5, "grass": 0.45,
	"fabric": 0.4, "skin": 0.15,
}

## Normal map de uma textura existente (mesma chave de `_cached`).
static func normal_for(key: String, size: int) -> ImageTexture:
	var nkey := "n:" + key
	if _cache.has(nkey):
		return _cache[nkey] as ImageTexture
	if not _cache.has(key):
		return null
	var src := (_cache[key] as ImageTexture).get_image()
	if src == null:
		return null
	var strength := float(_NORMAL_STRENGTH.get(key, 0.6))
	var nimg := _height_to_normal(src, strength)
	nimg.generate_mipmaps()
	var ntex := ImageTexture.create_from_image(nimg)
	_cache[nkey] = ntex
	return ntex


## Converte uma imagem (RGB = altura aproximada) numa normal map tangente.
##
## Otimizado: lê os bytes crus UMA vez (sem get_pixel por pixel), aplica uma
## suavização 3×3 (evita normal "ruidosa"/aliased no grão do asfalto) e faz o
## Sobel sobre o campo de altura resultante. Tileável (wrap por posmod).
static func _height_to_normal(img: Image, strength: float) -> Image:
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var src := img.get_data()
	var n := w * h
	# 1) Campo de altura (luminância) em float.
	var hf := PackedFloat32Array()
	hf.resize(n)
	for i in n:
		var o := i * 4
		hf[i] = (float(src[o]) * 0.299 + float(src[o + 1]) * 0.587
			+ float(src[o + 2]) * 0.114) / 255.0
	# 2) Suavização 3×3 (média) para reduzir ruído de alta frequência.
	var sm := PackedFloat32Array()
	sm.resize(n)
	for y in h:
		var ym := (y - 1 + h) % h
		var yp := (y + 1) % h
		for x in w:
			var xm := (x - 1 + w) % w
			var xp := (x + 1) % w
			var s := hf[ym * w + xm] + hf[ym * w + x] + hf[ym * w + xp] \
				+ hf[y * w + xm] + hf[y * w + x] + hf[y * w + xp] \
				+ hf[yp * w + xm] + hf[yp * w + x] + hf[yp * w + xp]
			sm[y * w + x] = s / 9.0
	# 3) Sobel sobre o campo suavizado → normal tangente.
	var out := PackedByteArray()
	out.resize(n * 4)
	for y in h:
		var ym := (y - 1 + h) % h
		var yp := (y + 1) % h
		for x in w:
			var xm := (x - 1 + w) % w
			var xp := (x + 1) % w
			var tl := sm[ym * w + xm]
			var t := sm[ym * w + x]
			var tr := sm[ym * w + xp]
			var l := sm[y * w + xm]
			var r := sm[y * w + xp]
			var bl := sm[yp * w + xm]
			var b := sm[yp * w + x]
			var br := sm[yp * w + xp]
			var dx := (tr + 2.0 * r + br) - (tl + 2.0 * l + bl)
			var dy := (bl + 2.0 * b + br) - (tl + 2.0 * t + tr)
			var nv := Vector3(-dx * strength, dy * strength, 1.0).normalized()
			var o := (y * w + x) * 4
			out[o] = clampi(int((nv.x * 0.5 + 0.5) * 255.0), 0, 255)
			out[o + 1] = clampi(int((nv.y * 0.5 + 0.5) * 255.0), 0, 255)
			out[o + 2] = clampi(int((nv.z * 0.5 + 0.5) * 255.0), 0, 255)
			out[o + 3] = 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


# ------------------------------------------------------------ Internos ---

static func _cached(key: String, size: int, gen: Callable) -> ImageTexture:
	if _cache.has(key):
		return _cache[key] as ImageTexture
	var data: PackedByteArray = gen.call(size)
	var img := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## Hash inteiro determinístico → [0,1). Barato e sem alocação.
static func _hash(xi: int, yi: int, seed: int) -> float:
	var h: int = xi * 374761393 + yi * 668265263 + seed * 1442695041
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777215.0


## Ruído de valor com retícula PERIÓDICA (period) → textura sem emenda.
static func _noise(x: float, y: float, period: int, seed: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - float(xi)
	var fy := y - float(yi)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var x0 := posmod(xi, period)
	var y0 := posmod(yi, period)
	var x1 := posmod(xi + 1, period)
	var y1 := posmod(yi + 1, period)
	var a := _hash(x0, y0, seed)
	var b := _hash(x1, y0, seed)
	var c := _hash(x0, y1, seed)
	var d := _hash(x1, y1, seed)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


## Soma de oitavas de ruído periódico (fbm). `base_freq` = células por tile.
static func _fbm(u: float, v: float, base_freq: int, octaves: int, seed: int) -> float:
	var total := 0.0
	var amp := 0.5
	var norm := 0.0
	var f := base_freq
	for i in octaves:
		total += _noise(u * float(f), v * float(f), f, seed + i * 7919) * amp
		norm += amp
		amp *= 0.5
		f *= 2
	return total / maxf(norm, 0.0001)


static func _byte(v: float) -> int:
	return clampi(int(round(v * 255.0)), 0, 255)


# ----------------------------------------------------------- Geradores ---

static func _gen_asphalt(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			# Variação de DESGASTE (baixa frequência) + grão fino SUBLIMINAR.
			#
			# O grão por texel era o principal culpado da aparência de areia:
			# a 12,2 mm/texel, ±15% de luminância por texel (amplitude 0.30)
			# lia como agregado solto, e ainda era contado DUAS vezes porque a
			# normal map é derivada da mesma luminância. Agora o grão cai
			# para ±5% (0.10) e os pedriscos ficam mais raros e mais fracos.
			# A leitura de "asfalto" passa a vir da mancha de desgaste.
			var patch := _fbm(u, v, 11, 4, 17)
			var grain := _hash(x, y, 91)
			var lum := 0.70 + (patch - 0.5) * 0.13 + (grain - 0.5) * 0.10
			# Pedriscos claros: raros e de baixo contraste (agregado do asfalto).
			if _hash(x, y, 311) > 0.995:
				lum += 0.10
			if _hash(x, y, 977) > 0.997:
				lum -= 0.08
			var c := _byte(clampf(lum, 0.25, 1.35))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_sidewalk(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var slab := size / 4          # 4 placas por tile
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		var row := y / slab
		for x in size:
			var u := float(x) / float(size)
			var col := x / slab
			# Variação de tom por placa (baixa frequência), sem grão dominante.
			var lum := 0.84 + (_fbm(u, v, 8, 3, 53) - 0.5) * 0.10
			# Junta entre placas: SULCO fino (1 texel) e raso. Antes eram 2 texels
			# a 0.66 de luminância, que a 5,7 mm/texel dava ~11 mm de linha escura
			# e lia como RACHADURA. Agora é uma junta discreta de ~6 mm.
			var jx := x % slab
			var jy := y % slab
			if jx == 0 or jy == 0:
				lum *= 0.86
			elif jx == 1 or jy == 1:
				lum *= 0.95
			else:
				# Cada placa tem um tom ligeiramente diferente.
				lum *= 0.965 + _hash(col, row, 601) * 0.07
			# Poros: raros e de contraste baixo.
			if _hash(x, y, 733) > 0.9965:
				lum *= 0.90
			var c := _byte(clampf(lum, 0.3, 1.3))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_grass(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			# Manchas de relva (mais clara / mais seca) + tufos finos.
			var patch := _fbm(u, v, 5, 4, 131)
			var tuft := _hash(x, y, 277)
			var dry := smoothstep(0.62, 0.86, _fbm(u, v, 3, 3, 449))
			var lum := 0.70 + (patch - 0.5) * 0.50 + (tuft - 0.5) * 0.28
			var r := lum * (0.92 + dry * 0.35)
			var g := lum * (1.02 - dry * 0.10)
			var b := lum * (0.78 + dry * 0.05)
			data[idx] = _byte(clampf(r, 0.15, 1.25))
			data[idx + 1] = _byte(clampf(g, 0.18, 1.30))
			data[idx + 2] = _byte(clampf(b, 0.12, 1.10))
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_sand(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var ripple := sin((u * 22.0 + v * 3.0) * TAU) * 0.05
			var grain := _hash(x, y, 71)
			var lum := 0.86 + ripple + (grain - 0.5) * 0.26 + (_fbm(u, v, 4, 3, 23) - 0.5) * 0.18
			var c := _byte(clampf(lum, 0.4, 1.25))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_roof_tile(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var row_h := size / 8          # 8 fileiras de telha por tile
	var tile_w := size / 8         # 8 telhas por fileira
	var idx := 0
	for y in size:
		var row := y / row_h
		var off := (row % 2) * (tile_w / 2)
		for x in size:
			var tx := (x + off) % tile_w
			var ty := y % row_h
			var lum := 0.90 + (_hash(row, (x + off) / tile_w, 907) - 0.5) * 0.22
			# Sombra entre fileiras e entre telhas (dá volume).
			if ty < 2:
				lum *= 0.55
			elif ty < 5:
				lum *= 0.80
			if tx < 2:
				lum *= 0.62
			# Canaleta central da telha.
			if absi(tx - tile_w / 2) < 2:
				lum *= 0.86
			var c := _byte(clampf(lum, 0.25, 1.3))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_concrete(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			# Concreto compacto: mancha suave de baixa frequência, grão quase nulo.
			# O fbm a 0.30 de amplitude + poros a 0.74 liam como areia grossa.
			var lum := 0.88 + (_fbm(u, v, 7, 4, 313) - 0.5) * 0.14
			# Poros: raros e discretos.
			if _hash(x, y, 419) > 0.9945:
				lum *= 0.88
			# Fissura capilar ocasional (bem mais rara e mais rasa).
			var crack := absf(_noise(u * 3.0, v * 3.0, 3, 829) - 0.5)
			if crack < 0.006:
				lum *= 0.84
			var c := _byte(clampf(lum, 0.3, 1.3))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_wood(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			# Fibras verticais esticadas.
			var fiber := _noise(u * 14.0, v * 2.0, 14, 577)
			var grain := _hash(x, y, 613)
			var lum := 0.72 + (fiber - 0.5) * 0.55 + (grain - 0.5) * 0.16
			var c := _byte(clampf(lum, 0.25, 1.25))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


## Cacho de folhas RECORTADO (RGBA): ~90 folhas pontudas espalhadas num disco,
## com nervura central, bordas mais escuras e leve variação de tom; fundo com
## alfa 0. Usado nos cartões das copas (`improve-urban-trees`, D3). O fundo
## transparente tem RGB médio para o mipmap não escurecer as bordas.
static func leaf_cluster() -> ImageTexture:
	return _cached("leaf_cluster", 256, _gen_leaf_cluster)


## Casca de árvore: fissuras verticais irregulares, contínua nos dois eixos.
static func bark() -> ImageTexture:
	return _cached("bark", 256, _gen_bark)


## Fronde de palmeira RECORTADA (RGBA): raque no centro (u = 0,5, ao longo de v)
## e folíolos finos e pontudos saindo para os dois lados, inclinados para a
## ponta, mais curtos perto da base e da ponta. Fundo com alfa 0.
static func palm_frond() -> ImageTexture:
	return _cached("palm_frond", 256, _gen_palm_frond)


## Estipe de palmeira: anéis horizontais (cicatrizes das folhas) com leve ruído.
static func palm_trunk() -> ImageTexture:
	return _cached("palm_trunk", 256, _gen_palm_trunk)


## Estipe da fênix: losangos em relevo (bases das folhas antigas) separados por
## sulcos escuros, em tom castanho-claro. 6 × 6 losangos por repetição.
static func phoenix_trunk() -> ImageTexture:
	return _cached("phoenix_trunk", 256, _gen_phoenix_trunk)


static func _gen_phoenix_trunk(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var warp := _fbm(u, v, 4, 2, 6301) - 0.5
			# Coordenadas giradas 45°: as linhas inteiras de a e b são os sulcos.
			var a := (u + v) * 6.0 + warp * 0.18
			var b := (u - v) * 6.0 + warp * 0.18
			var fa: float = a - floor(a)
			var fb: float = b - floor(b)
			var d := minf(minf(fa, 1.0 - fa), minf(fb, 1.0 - fb))
			var grain := _fbm(u, v, 24, 3, 6303)
			# Cada losango: borda de cima mais clara (escama sobreposta), de
			# baixo mais escura; cor própria por losango.
			var cell := _hash(posmod(int(floor(a)), 6), posmod(int(floor(b)), 6), 6305)
			# Sulco estreito e pouco contrastado; a escama clareia para cima
			# (bordas de cima de a e b) e escurece na borda de baixo.
			var lum := 0.5 + 0.36 * smoothstep(0.0, 0.12, d)
			lum *= 0.74 + 0.26 * clampf((fa + fb) * 0.5 + 0.25 * grain, 0.0, 1.0)
			lum *= 0.85 + 0.15 * grain + 0.1 * (cell - 0.5)
			var warm := 0.9 + 0.1 * cell
			data[idx] = _byte(clampf(lum * 1.0 * warm, 0.05, 1.0))
			data[idx + 1] = _byte(clampf(lum * 0.80, 0.05, 1.0))
			data[idx + 2] = _byte(clampf(lum * 0.58 / warm, 0.05, 1.0))
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_palm_frond(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	for i in range(0, data.size(), 4):
		data[i] = 165
		data[i + 1] = 180
		data[i + 2] = 140
		data[i + 3] = 0
	var fs := float(size)
	var cx := fs * 0.5
	# Folíolos: a cada ~5 px ao longo da raque, um de cada lado.
	var n := 48
	for side in [-1.0, 1.0]:
		for l in n:
			var v0 := (float(l) + 0.5 + 0.35 * (_hash(l, int(side) + 3, 6101) - 0.5)) / float(n)
			var reach := sin(PI * clampf(v0 * 1.05, 0.0, 1.0))
			reach = 0.12 + 0.88 * pow(maxf(reach, 0.0), 0.6)
			var length := reach * fs * 0.49
			# Inclinação para a ponta da fronde (v crescente).
			var ang := deg_to_rad(38.0 + 14.0 * _hash(l, int(side) + 7, 6103))
			var dir := Vector2(side * sin(ang), cos(ang))
			var lum0 := 0.62 + 0.34 * _hash(l, int(side) + 11, 6107)
			var start := Vector2(cx, v0 * fs)
			var steps := int(length)
			for k in steps:
				var t := float(k) / maxf(1.0, float(steps))
				var p := start + dir * float(k)
				var half_w := maxf(0.6, 2.2 * sin(PI * pow(t, 0.7)))
				for o in range(-2, 3):
					if absf(float(o)) > half_w:
						continue
					var xx := int(p.x + float(o) * absf(dir.y))
					var yy := int(p.y - float(o) * absf(dir.x) * side)
					if xx < 0 or yy < 0 or xx >= size or yy >= size:
						continue
					var lum := lum0 * (0.82 + 0.18 * t)
					if o == 0:
						lum *= 0.88
					var idx := (yy * size + xx) * 4
					data[idx] = _byte(lum * 0.95)
					data[idx + 1] = _byte(lum)
					data[idx + 2] = _byte(lum * 0.85)
					data[idx + 3] = 255
	# Raque (nervura central), mais clara e amarelada.
	for y in size:
		for o in range(-2, 2):
			var x := int(cx) + o
			var idx2 := (y * size + x) * 4
			data[idx2] = 190
			data[idx2 + 1] = 186
			data[idx2 + 2] = 120
			data[idx2 + 3] = 255
	return data


static func _gen_palm_trunk(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var warp := _fbm(u, v, 4, 2, 6201)
			# 6 anéis por repetição, irregulares, cortados por cicatrizes
			# diagonais suaves (as bases das folhas antigas).
			var ring := absf(sin((v * 6.0 + (warp - 0.5) * 0.6 + 0.12 * sin(u * TAU * 3.0)) * PI))
			var diag := minf(absf(sin((v * 6.0 + u * 4.0) * PI)), absf(sin((v * 6.0 - u * 4.0) * PI)))
			var grain := _fbm(u, v, 16, 3, 6203)
			var lum := 0.55 + 0.3 * pow(ring, 0.3) * (0.75 + 0.25 * grain)
			lum -= 0.18 * (1.0 - smoothstep(0.0, 0.18, ring))
			lum -= 0.10 * (1.0 - smoothstep(0.0, 0.25, diag))
			var c := _byte(clampf(lum, 0.1, 1.0))
			data[idx] = c
			data[idx + 1] = _byte(clampf(lum * 0.97, 0.1, 1.0))
			data[idx + 2] = _byte(clampf(lum * 0.92, 0.1, 1.0))
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_leaf_cluster(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	for i in range(0, data.size(), 4):
		data[i] = 170
		data[i + 1] = 180
		data[i + 2] = 150
		data[i + 3] = 0
	var fs := float(size)
	# Raminhos (escuros) saindo do centro: aparecem nas frestas entre folhas.
	for t in 9:
		var ang := _hash(t, 3, 4401) * TAU
		var len := (0.22 + 0.16 * _hash(t, 5, 4402)) * fs
		var cx := fs * 0.5
		var cy := fs * 0.5
		for k in int(len):
			var px := int(cx + cos(ang) * float(k))
			var py := int(cy + sin(ang) * float(k))
			for oy in 2:
				for ox in 2:
					var xx := px + ox
					var yy := py + oy
					if xx < 0 or yy < 0 or xx >= size or yy >= size:
						continue
					var o := (yy * size + xx) * 4
					data[o] = 92
					data[o + 1] = 78
					data[o + 2] = 60
					data[o + 3] = 255
	# Folhas (pintor: as últimas ficam por cima).
	for l in 92:
		var ang := _hash(l, 11, 4403) * TAU
		var dist := 0.40 * sqrt(_hash(l, 13, 4404)) * fs
		var lc := Vector2(fs * 0.5 + cos(ang) * dist, fs * 0.5 + sin(ang) * dist)
		var axis_a := ang + (_hash(l, 17, 4405) - 0.5) * 1.1
		var dir := Vector2(cos(axis_a), sin(axis_a))
		var perp := Vector2(-dir.y, dir.x)
		var length := (0.085 + 0.055 * _hash(l, 19, 4406)) * fs
		var width := length * 0.42
		var lum0 := 0.64 + 0.36 * _hash(l, 23, 4407)
		var warm := 0.12 * _hash(l, 29, 4408)
		var ext := length * 0.6
		var x0 := maxi(0, int(lc.x - ext))
		var x1 := mini(size - 1, int(lc.x + ext))
		var y0 := maxi(0, int(lc.y - ext))
		var y1 := mini(size - 1, int(lc.y + ext))
		for yy in range(y0, y1 + 1):
			for xx in range(x0, x1 + 1):
				var rel := Vector2(float(xx) + 0.5, float(yy) + 0.5) - lc
				var along := rel.dot(dir) / length
				if along < -0.5 or along > 0.5:
					continue
				var across := rel.dot(perp) / (width * 0.5)
				var prof := pow(sin(PI * (along + 0.5)), 0.75)
				if absf(across) >= prof:
					continue
				var lum := lum0 * (0.86 + 0.14 * (along + 0.5))
				if absf(across) < 0.09:
					lum *= 0.82
				lum *= 1.0 - 0.2 * pow(absf(across) / maxf(prof, 0.01), 3.0)
				var o2 := (yy * size + xx) * 4
				data[o2] = _byte(lum * (1.0 + warm * 0.6))
				data[o2 + 1] = _byte(lum)
				data[o2 + 2] = _byte(lum * (1.0 - warm))
				data[o2 + 3] = 255
	return data


static func _gen_bark(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var warp := _fbm(u, v, 4, 3, 5101)
			# Fissuras verticais (12 por volta), deslocadas pelo ruído.
			var ridge := absf(sin((u * 12.0 + (warp - 0.5) * 1.6) * PI))
			var grain := _fbm(u, v, 16, 3, 5107)
			var lum := 0.32 + 0.55 * pow(ridge, 0.45) * (0.72 + 0.28 * grain)
			lum *= 0.9 + 0.2 * _fbm(u, v, 2, 2, 5113)
			var c := _byte(clampf(lum, 0.1, 1.0))
			data[idx] = c
			data[idx + 1] = _byte(clampf(lum * 0.96, 0.1, 1.0))
			data[idx + 2] = _byte(clampf(lum * 0.9, 0.1, 1.0))
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_foliage(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			# Aglomerados de folhas: ruído de alta frequência em camadas.
			var clump := _fbm(u, v, 10, 3, 761)
			var leaf := _hash(x, y, 863)
			var lum := 0.55 + clump * 0.70 + (leaf - 0.5) * 0.45
			# Frestas escuras entre folhas.
			if leaf > 0.93:
				lum *= 0.55
			var c := _byte(clampf(lum, 0.18, 1.35))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_fabric(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			# Trama: alternância 2×2 + variação de fio.
			var weave := 0.90
			if (x + y) % 2 == 0:
				weave = 0.97
			if (x / 2 + y / 2) % 2 == 0:
				weave *= 1.02
			var lum := weave + (_fbm(u, v, 6, 3, 991) - 0.5) * 0.16
			var c := _byte(clampf(lum, 0.6, 1.2))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_skin(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var lum := 1.0 + (_fbm(u, v, 12, 3, 1103) - 0.5) * 0.09
			var c := _byte(clampf(lum, 0.85, 1.12))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data


static func _gen_metal(size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size * size * 4)
	var idx := 0
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var streak := _noise(u * 2.0, v * 40.0, 40, 1229)
			var lum := 0.92 + (streak - 0.5) * 0.20
			var c := _byte(clampf(lum, 0.7, 1.15))
			data[idx] = c
			data[idx + 1] = c
			data[idx + 2] = c
			data[idx + 3] = 255
			idx += 4
	return data