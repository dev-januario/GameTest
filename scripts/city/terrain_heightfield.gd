extends RefCounted
class_name TerrainHeightfield
## Relevo da cidade: campo de altura contínuo sobre os 5 x 5 km.
##
## É a FONTE ÚNICA de verdade da altitude: vias, calçadas, quadras, prédios,
## chão físico, minimapa e GPS consultam `height_at()`. Assim, a rua "sobe"
## exatamente onde o terreno sobe — nada fica flutuando nem enterrado.
##
## Modelo:
##  - ruído de valor (value noise) determinístico em 4 oitavas, sem dependência
##    de bibliotecas externas;
##  - "dobras" (ridges) de baixa frequência para colinas e espigões;
##  - aplainamento no miolo urbano (o centro é plano; as bordas ganham relevo);
##  - aterramento no litoral (altura → 0 junto à praia) para a faixa de areia e
##    a entrada na água continuarem coerentes;
##  - vale suave ao longo do rio.
##
## Faixa de altitude: 0 m (nível do mar/rua) a ~44 m (mirantes). Nunca negativo
## em terra, para que a lógica de água (profundidade) continue válida.

## Resolução da grade em metros. 25 m dá 200 x 200 = 40 mil amostras (160 kB).
const CELL := 25.0
## Altura máxima do relevo (m). Mantém "cidade com relevo", não serra.
const MAX_HEIGHT := 58.0

var origin: Vector2 = Vector2.ZERO
var cell: float = CELL
var gw: int = 0
var gh: int = 0
var heights: PackedFloat32Array = PackedFloat32Array()
var seed_value: int = 0

## Estatísticas (diagnóstico/testes).
var min_h: float = 0.0
var max_h: float = 0.0
var mean_h: float = 0.0


## Constrói o campo de altura a partir da configuração e dos dados da cidade
## (precisa do litoral/rio/ilha já gerados para aterrar as bordas).
static func build(cfg: CityConfig, data: CityMapData) -> TerrainHeightfield:
	var hf := TerrainHeightfield.new()
	hf.seed_value = cfg.seed_value
	var b := data.bounds()
	hf.origin = b.position
	hf.cell = CELL
	hf.gw = int(ceil(b.size.x / CELL)) + 1
	hf.gh = int(ceil(b.size.y / CELL)) + 1
	hf.heights.resize(hf.gw * hf.gh)

	var center := b.get_center()
	var core_radius := minf(b.size.x, b.size.y) * 0.07
	var core_falloff := minf(b.size.x, b.size.y) * 0.13
	var beach: Rect2 = data.coast.get("beach_rect", Rect2()) if not data.coast.is_empty() else Rect2()
	var has_beach := beach.size != Vector2.ZERO
	# Centro do rio (para o vale suave).
	var river_center := Vector2.ZERO
	if not data.river.is_empty() and bool(data.river.get("enabled", false)):
		var cl: Array = data.river.get("centerline", [])
		if cl.size() > 0:
			river_center = cl[cl.size() / 2]

	var acc := 0.0
	for gz in hf.gh:
		for gx in hf.gw:
			var p := hf.origin + Vector2(gx, gz) * CELL
			var h := hf._raw_height(p)
			# Aplaina o miolo urbano (o centro nasce plano e legível).
			var d_core := p.distance_to(center)
			var flat := smoothstep(core_radius, core_radius + core_falloff, d_core)
			h *= lerpf(0.42, 1.0, flat)
			# Aterramento no litoral: 0 na areia, relevo pleno ~320 m adentro.
			if has_beach:
				var d_coast := hf._distance_to_rect(p, beach)
				var coastal := smoothstep(40.0, 320.0, d_coast)
				h *= coastal
			# Vale do rio: depressão suave ao redor do leito.
			if river_center != Vector2.ZERO:
				var d_river := hf._river_distance(p, data)
				if d_river < 220.0:
					var valley := smoothstep(0.0, 220.0, d_river)
					h *= lerpf(0.35, 1.0, valley)
			h = clampf(h, 0.0, MAX_HEIGHT)
			hf.heights[gz * hf.gw + gx] = h
			acc += h
			hf.min_h = minf(hf.min_h, h) if (gx + gz) > 0 else h
			hf.max_h = maxf(hf.max_h, h)
	hf.mean_h = acc / float(maxi(1, hf.gw * hf.gh))
	return hf


## Altura do terreno (m) num ponto XZ do mundo. Bilinear na grade.
func height_at(p: Vector2) -> float:
	if heights.is_empty():
		return 0.0
	var fx := (p.x - origin.x) / cell
	var fz := (p.y - origin.y) / cell
	var x0 := int(floor(fx))
	var z0 := int(floor(fz))
	x0 = clampi(x0, 0, gw - 1)
	z0 = clampi(z0, 0, gh - 1)
	var x1 := mini(x0 + 1, gw - 1)
	var z1 := mini(z0 + 1, gh - 1)
	var tx := clampf(fx - float(x0), 0.0, 1.0)
	var tz := clampf(fz - float(z0), 0.0, 1.0)
	var h00 := heights[z0 * gw + x0]
	var h10 := heights[z0 * gw + x1]
	var h01 := heights[z1 * gw + x0]
	var h11 := heights[z1 * gw + x1]
	var a := lerpf(h00, h10, tx)
	var c := lerpf(h01, h11, tx)
	return lerpf(a, c, tz)


## Normal aproximada (para alinhar objetos ao terreno).
func normal_at(p: Vector2) -> Vector3:
	var e := cell
	var hl := height_at(p - Vector2(e, 0.0))
	var hr := height_at(p + Vector2(e, 0.0))
	var hd := height_at(p - Vector2(0.0, e))
	var hu := height_at(p + Vector2(0.0, e))
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


## Inclinação em graus (0 = plano).
func slope_deg(p: Vector2) -> float:
	var n := normal_at(p)
	return rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))


# --------------------------------------------------------------- Ruído ----

## Altura "crua" (sem aplainamentos) em metros.
func _raw_height(p: Vector2) -> float:
	var x := p.x
	var z := p.y
	# Colinas de grande escala (450-1.100 m).
	var base := _fbm(x * 0.0011, z * 0.0011, 3) * 48.0
	# Espigões/encostas (200-450 m) — dão "personalidade" e mirantes.
	var ridge := _ridge(x * 0.0026 + 11.3, z * 0.0026 - 4.7) * 28.0
	# Ondulação fina (80-160 m) — quebra a monotonia das encostas.
	var detail := _fbm(x * 0.0075, z * 0.0075, 2) * 8.0
	var h := base * 0.60 + ridge * 0.55 + detail * 0.35
	# Depressões naturais (bacias) espalhadas.
	var basin := _fbm(x * 0.0019 + 31.7, z * 0.0019 - 17.1, 2)
	if basin < 0.34:
		h -= (0.34 - basin) * 26.0
	return maxf(0.0, h)


## Value noise com interpolação smoothstep.
func _noise(x: float, z: float) -> float:
	var xi := int(floor(x))
	var zi := int(floor(z))
	var xf := x - float(xi)
	var zf := z - float(zi)
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := zf * zf * (3.0 - 2.0 * zf)
	var a := _hash01(xi, zi)
	var b := _hash01(xi + 1, zi)
	var c := _hash01(xi, zi + 1)
	var d := _hash01(xi + 1, zi + 1)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


## Fractal Brownian Motion (soma de oitavas), normalizado em ~[0,1].
func _fbm(x: float, z: float, octaves: int) -> float:
	var total := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for i in octaves:
		total += _noise(x * freq, z * freq) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.07
	return total / maxf(0.0001, norm)


## Ridge noise: picos afiados (dobras) em ~[0,1].
func _ridge(x: float, z: float) -> float:
	var n := _noise(x, z)
	n = 1.0 - absf(n * 2.0 - 1.0)
	return n * n


func _hash01(ix: int, iz: int) -> float:
	var n := ix * 374761393 + iz * 668265263 + seed_value * 69069
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0


func _distance_to_rect(p: Vector2, r: Rect2) -> float:
	var dx := maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
	var dz := maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
	return Vector2(dx, dz).length()


## Distância aproximada ao leito do rio (usa os retângulos de água).
func _river_distance(p: Vector2, data: CityMapData) -> float:
	if data.river.is_empty():
		return INF
	var best := INF
	for water in data.river.get("water_rects", []):
		var r: Rect2 = water
		var dx := maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
		var dz := maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
		best = minf(best, Vector2(dx, dz).length())
		if best <= 0.0:
			return 0.0
	return best


## Resumo legível (relatório/testes).
func summary() -> String:
	return "relevo %.1f–%.1f m (média %.1f m, grade %dx%d)" % [
		min_h, max_h, mean_h, gw, gh]