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
			# Manchas grandes de desgaste (remendos, óleo) + granulação fina.
			var patch := _fbm(u, v, 6, 4, 17)
			var grain := _hash(x, y, 91)
			var lum := 0.62 + patch * 0.42 + (grain - 0.5) * 0.30
			# Pedriscos claros esparsos (agregado do asfalto).
			if _hash(x, y, 311) > 0.986:
				lum += 0.30
			if _hash(x, y, 977) > 0.994:
				lum -= 0.22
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
			var lum := 0.84 + (_fbm(u, v, 8, 3, 53) - 0.5) * 0.22
			# Junta entre placas (linha escura fina).
			var jx := x % slab
			var jy := y % slab
			if jx < 2 or jy < 2:
				lum *= 0.66
			else:
				# Cada placa tem um tom ligeiramente diferente.
				lum *= 0.94 + _hash(col, row, 601) * 0.12
			# Poros e pequenas trincas.
			if _hash(x, y, 733) > 0.993:
				lum *= 0.78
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
			var lum := 0.88 + (_fbm(u, v, 7, 4, 313) - 0.5) * 0.30
			# Poros.
			if _hash(x, y, 419) > 0.988:
				lum *= 0.74
			# Fissura fina ocasional.
			var crack := absf(_noise(u * 3.0, v * 3.0, 3, 829) - 0.5)
			if crack < 0.012:
				lum *= 0.70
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