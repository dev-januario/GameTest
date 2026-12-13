class_name TreeGenerator
extends RefCounted
## Gerador procedural de árvores urbanas (change `improve-urban-trees`, D1/D2).
##
## Cinco espécies, inspiradas nas fotos de referência do usuário (só forma e
## cor):
##   rounded       copa verde, densa e arredondada (oiti)
##   pink_bloom    copa arredondada toda em flor rosa (ipê-rosa)
##   yellow_bloom  copa verde com cachos amarelos pendentes (canafístula)
##   palm_tall     palmeira alta e fina, frondes arqueadas (jerivá)
##   palm_short    palmeira baixa e grossa, leque largo de frondes (fênix)
##
## Árvores de copa: tronco afunilado, galhos primários e secundários em tubos e
## copa de CACHOS de cartões cruzados (textura RGBA recortada por alfa).
## Palmeiras: estipe sem galhos e frondes em tira "V" ao longo de uma curva
## arqueada, com textura de folíolos recortados.
## Tudo é determinístico pela semente: a mesma `spec` gera os mesmos vértices.
##
## O gerador respeita o envelope pedido pelo construtor:
##   - nenhum vértice de folha fica a mais de `crown_radius` (horizontal) do
##     eixo do tronco;
##   - nenhum vértice de folha fica abaixo de `ground_y + clear`.
##
## Vento (D4): cada vértice leva em COLOR
##   r = peso de balanço × altura da árvore / WIND_COLOR_SCALE (0 na base)
##   g = fase da árvore (0..1)
##   b = peso de tremor (folhas > 0, casca = 0)
##   a = exposição da folha (0 no miolo da copa, 1 na borda) — sombreamento
## e em UV2 (D3): x = tom da flor (0 = do material, 1 = amarelo, 2 = rosa),
## y = textura (folhas: 0 = cacho, 1 = fronde; casca: 0 = fissurada,
## 1 = estipe de palmeira).
## `shaders/tree_wind.gdshaderinc` usa as cores; `max_offset()` é a cópia em
## GDScript da mesma fórmula, usada pelos testes.

const ROUNDED := "rounded"
const PINK := "pink_bloom"
const YELLOW := "yellow_bloom"
const PALM_TALL := "palm_tall"
const PALM_SHORT := "palm_short"
const SPECIES: Array[String] = [ROUNDED, PINK, YELLOW, PALM_TALL, PALM_SHORT]

## Tom da flor em UV2.x.
const FLOWER_NONE := 0.0
const FLOWER_YELLOW := 1.0
const FLOWER_PINK := 2.0

## Folha mais baixa acima da base da árvore (m), exceto na palmeira baixa
## (que só fica em parque, longe de calçadas). Garante ≥ 2,4 m de pé-direito
## sobre calçadas, ciclovias e rampas.
const MIN_CLEAR := 2.6

# --- Vento: as MESMAS constantes de shaders/tree_wind.gdshaderinc ------------
const WIND_BREEZE := 0.028        # m no topo de uma árvore de 9 m, sem vento
const WIND_STORM := 0.20          # m no topo de uma árvore de 9 m, tempestade
const WIND_REF_HEIGHT := 9.0
const WIND_COLOR_SCALE := 14.0
const WIND_SWAY_CAP := 1.25
const WIND_SIDE := 0.25           # fração do balanço na direção transversal
const WIND_FLUTTER_CALM := 0.006
const WIND_FLUTTER_STORM := 0.03
const WIND_CALM := 0.1            # vento do clima abaixo disso = só brisa
const WIND_FULL := 0.8            # vento do clima a partir disso = tempestade


## Superfície acumulada (arrays de uma malha não indexada).
class Surf:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()

	## Triângulo com a face da frente voltada para `facing` (convenção do
	## projeto: normal = (c - a) × (b - a)).
	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
			ua: Vector2, ub: Vector2, uc: Vector2, ca: Color, cb: Color, cc: Color,
			u2: Vector2, facing: Vector3) -> void:
		if (c - a).cross(b - a).dot(facing) < 0.0:
			pos.append(a); pos.append(c); pos.append(b)
			nrm.append(na); nrm.append(nc); nrm.append(nb)
			uv.append(ua); uv.append(uc); uv.append(ub)
			col.append(ca); col.append(cc); col.append(cb)
		else:
			pos.append(a); pos.append(b); pos.append(c)
			nrm.append(na); nrm.append(nb); nrm.append(nc)
			uv.append(ua); uv.append(ub); uv.append(uc)
			col.append(ca); col.append(cb); col.append(cc)
		uv2.append(u2); uv2.append(u2); uv2.append(u2)

	func append(o: Surf) -> void:
		pos.append_array(o.pos)
		nrm.append_array(o.nrm)
		uv.append_array(o.uv)
		uv2.append_array(o.uv2)
		col.append_array(o.col)

	func tri_count() -> int:
		return pos.size() / 3

	func is_empty() -> bool:
		return pos.is_empty()

	func to_mesh() -> ArrayMesh:
		var am := ArrayMesh.new()
		if pos.is_empty():
			return am
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_COLOR] = col
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return am


# ------------------------------------------------------------ Espécies ----

static func is_palm(species: String) -> bool:
	return species == PALM_TALL or species == PALM_SHORT


## Proporções da espécie (frações da altura) e orçamento no preset alto.
## `radius` é nominal: o construtor pode reduzir o raio para respeitar o
## entorno. Árvores de copa: `cards` (cartões de folha) e `primaries`
## (galhos). Palmeiras: `fronds`.
static func shape(species: String) -> Dictionary:
	match species:
		PINK:
			return {"radius": 0.42, "clear": 0.32, "cards": 330, "primaries": 6, "flowers": 1.0}
		YELLOW:
			return {"radius": 0.40, "clear": 0.30, "cards": 390, "primaries": 5, "flowers": 0.45}
		PALM_TALL:
			return {"radius": 0.32, "fronds": 20}
		PALM_SHORT:
			return {"radius": 0.55, "fronds": 34}
		_:
			return {"radius": 0.36, "clear": 0.30, "cards": 380, "primaries": 5, "flowers": 0.0}


## Raio do tronco (m) acima da raiz; cresce com a altura da árvore.
static func trunk_radius(species: String, height: float) -> float:
	match species:
		PALM_TALL:
			return 0.15 + 0.004 * height
		PALM_SHORT:
			return 0.30 + 0.01 * height
		_:
			return 0.06 + 0.018 * height


## Raio do tronco na base (raiz alargada) — é o que a colisão cobre.
static func base_radius(species: String, height: float) -> float:
	match species:
		PALM_TALL:
			return trunk_radius(species, height) * 1.25
		PALM_SHORT:
			return trunk_radius(species, height) * 1.1
		_:
			return trunk_radius(species, height) * 1.3


## Altura nominal da folha mais baixa (acima da base).
static func nominal_clear(species: String, height: float) -> float:
	match species:
		PALM_TALL:
			return maxf(MIN_CLEAR, height - 2.4)
		PALM_SHORT:
			return 1.3
		_:
			return maxf(MIN_CLEAR, float(shape(species)["clear"]) * height)


## Lado do cartão de folhas para uma copa de raio `r`.
static func card_size(r: float) -> float:
	return clampf(0.30 * r + 0.45, 0.85, 1.65)


# ---------------------------------------------------------------- Vento ----

static func wind_mix(wind: float) -> float:
	return clampf((wind - WIND_CALM) / (WIND_FULL - WIND_CALM), 0.0, 1.0)


## Deslocamento MÁXIMO (m) de um vértice com cor `c` sob o vento `wind`.
## Cópia da fórmula de `tree_wind_offset()` no shader.
static func max_offset(c: Color, wind: float) -> float:
	var k := wind_mix(wind)
	var sway := minf(c.r * WIND_COLOR_SCALE / WIND_REF_HEIGHT, WIND_SWAY_CAP)
	var amp := sway * lerpf(WIND_BREEZE, WIND_STORM, k)
	var horiz := amp * sqrt(1.0 + WIND_SIDE * WIND_SIDE)
	var flutter := c.b * lerpf(WIND_FLUTTER_CALM, WIND_FLUTTER_STORM, k)
	return horiz + flutter * sqrt(0.36 + 1.0 + 0.16)


# -------------------------------------------------------------- Geração ----

## Gera uma árvore.
##
## `spec`: pos (Vector2), ground_y, species, height, crown_radius, clear,
## seed (int), yaw, phase (0..1).
## Devolve {"bark": Surf, "leaves": Surf, "flowers": Surf, "info": {...}}.
static func generate(spec: Dictionary, detail: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec["seed"])
	var species := String(spec["species"])
	var p: Vector2 = spec["pos"]
	var base := Vector3(p.x, float(spec["ground_y"]), p.y)
	var h := float(spec["height"])
	var r := float(spec["crown_radius"])
	var ctx := {"base": base, "h": h, "r": r, "phase": float(spec["phase"])}
	var out := {
		"bark": Surf.new(),
		"leaves": Surf.new(),
		"flowers": Surf.new(),
		"info": {"primaries": 0, "fronds": 0, "clusters": 0},
	}
	if is_palm(species):
		_palm(spec, rng, detail >= 1, ctx, out)
	else:
		_broadleaf(spec, rng, detail >= 1, ctx, out)

	# --- Envelope real (para o construtor e os testes) -----------------------
	var leaf_min_y := INF
	var leaf_max_r := 0.0
	var top_y := base.y
	for key in ["leaves", "flowers"]:
		for v in (out[key] as Surf).pos:
			leaf_min_y = minf(leaf_min_y, v.y)
			leaf_max_r = maxf(leaf_max_r, Vector2(v.x - base.x, v.z - base.z).length())
			top_y = maxf(top_y, v.y)
	for v in (out["bark"] as Surf).pos:
		top_y = maxf(top_y, v.y)
	var info: Dictionary = out["info"]
	info["leaf_min_y"] = leaf_min_y
	info["leaf_max_r"] = leaf_max_r
	info["top_y"] = top_y
	return out


## Árvore de copa (verde, ipê-rosa, cachos amarelos).
static func _broadleaf(spec: Dictionary, rng: RandomNumberGenerator, high: bool,
		ctx: Dictionary, out: Dictionary) -> void:
	var species := String(spec["species"])
	var base: Vector3 = ctx["base"]
	var h := float(spec["height"])
	var r := float(spec["crown_radius"])
	var clear := float(spec["clear"])
	var yaw := float(spec["yaw"])
	var sh := shape(species)
	var bark: Surf = out["bark"]
	var leaves: Surf = out["leaves"]
	var flowers: Surf = out["flowers"]
	var s_card := card_size(r)
	var s_max := s_card * 1.15
	# Envelope dos CENTROS dos cachos: encolhido para que nenhum canto de cartão
	# passe do raio nem desça abaixo do clear.
	var margin := s_max * 0.72
	var env := {
		"r": maxf(0.2, r - margin),
		"lo": clear + margin,
		"hi": maxf(clear + margin + 0.4, h - s_max * 0.35),
	}

	# --- Tronco --------------------------------------------------------------
	var r0 := trunk_radius(species, h)
	var fork := maxf(1.9, clear - 0.4)
	var lean_dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var lean := 0.02 * h * rng.randf_range(0.4, 1.0)
	var wobble := rng.randf_range(0.0, TAU)
	var trunk_pts := PackedVector3Array()
	var trunk_rad := PackedFloat32Array()
	var heights := [0.0, 0.35, fork * 0.45, fork]
	var radii := [r0 * 1.3, r0 * 1.04, r0 * 0.94, r0 * 0.8]
	# Ipê: tronco se abre em galhos logo no fork (copa mais vazada); as outras
	# têm um líder central que sobe dentro da copa.
	var leader_top := clear + (h - clear) * (0.35 if species == PINK else 0.6)
	if leader_top > fork + 0.3:
		heights.append(lerpf(fork, leader_top, 0.5))
		radii.append(r0 * 0.6)
		heights.append(leader_top)
		radii.append(r0 * 0.28)
	for i in heights.size():
		var y := float(heights[i])
		var t := y / h
		var off := lean_dir * lean * pow(t, 1.5) \
			+ Vector3(-lean_dir.z, 0.0, lean_dir.x) * (0.03 * h * t * sin(wobble + t * 5.0))
		if i == 0:
			off = Vector3.ZERO
		trunk_pts.append(base + Vector3(0.0, y, 0.0) + off)
		trunk_rad.append(float(radii[i]))
	_tube(bark, trunk_pts, trunk_rad, 8 if high else 6, ctx, 0.0, 1.2)

	# --- Galhos primários ----------------------------------------------------
	var n_prim := int(sh["primaries"]) + rng.randi_range(0, 1)
	var tips: Array[Vector3] = []
	var prim_data: Array[Dictionary] = []
	for i in n_prim:
		var az := yaw + float(i) * 2.39996 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(az), 0.0, sin(az))
		var y_start := lerpf(fork - 0.1, leader_top * 0.92, float(i) / float(n_prim))
		var start := _point_at_height(trunk_pts, y_start)
		var y_rel := lerpf(float(env["lo"]), float(env["hi"]), rng.randf_range(0.30, 0.75))
		var reach := _env_radius(env, y_rel) * rng.randf_range(0.72, 0.92)
		var tip := Vector3(base.x, base.y + y_rel, base.z) + dir * reach
		var mid := start.lerp(tip, 0.45) + Vector3(0.0, start.distance_to(tip) * 0.2, 0.0)
		var rs := r0 * (0.58 if species == PINK else 0.5)
		_tube(bark, PackedVector3Array([start, mid, tip]),
			PackedFloat32Array([rs, rs * 0.55, 0.035]), 5 if high else 4, ctx, 0.0, 1.2)
		tips.append(tip)
		prim_data.append({"start": start, "mid": mid, "tip": tip, "r": rs})
	(out["info"] as Dictionary)["primaries"] = n_prim

	# --- Galhos secundários --------------------------------------------------
	for pd in prim_data:
		var mid: Vector3 = pd["mid"]
		var tip: Vector3 = pd["tip"]
		var plen := (pd["start"] as Vector3).distance_to(tip)
		for j in 2:
			var f := rng.randf_range(0.25, 0.75)
			var s0 := mid.lerp(tip, f)
			var d0 := (tip - mid).normalized()
			var turn := rng.randf_range(0.5, 0.95) * (1.0 if j == 0 else -1.0)
			var d1 := d0.rotated(Vector3.UP, turn)
			d1.y += rng.randf_range(0.15, 0.5)
			d1 = d1.normalized()
			var tip2 := _clamp_to_env(env, base, s0 + d1 * plen * rng.randf_range(0.30, 0.45))
			_tube(bark, PackedVector3Array([s0, tip2]),
				PackedFloat32Array([float(pd["r"]) * 0.45, 0.02]), 4 if high else 3, ctx, 0.0, 1.2)
			tips.append(tip2)

	# --- Cachos de folhas e flores -------------------------------------------
	var n_clusters := maxi(tips.size(), int(sh["cards"]) / 3)
	var centers: Array[Vector3] = []
	for t in tips:
		centers.append(_clamp_to_env(env, base, t))
	var guard := 0
	while centers.size() < n_clusters and guard < n_clusters * 20:
		guard += 1
		var y_rel := lerpf(float(env["lo"]), float(env["hi"]), rng.randf())
		var er := _env_radius(env, y_rel)
		if er < 0.15:
			continue
		var az := rng.randf_range(0.0, TAU)
		# Mais cachos na casca externa da copa (onde a luz chega). O ipê é mais
		# vazado: os galhos aparecem entre as flores.
		var fr := sqrt(rng.randf_range(0.55 if species == PINK else 0.35, 1.0))
		centers.append(Vector3(base.x + cos(az) * er * fr, base.y + y_rel,
			base.z + sin(az) * er * fr))
	# Preset baixo: só os primeiros cachos (pontas primeiro, miolo depois).
	# O rng é consumido igual nos dois presets, então as formas não mudam.
	var n_emit := centers.size() if high else int(ceil(float(centers.size()) * 0.55))
	var crown_c := Vector3(base.x, base.y + (float(env["lo"]) + float(env["hi"])) * 0.5, base.z)
	var half_v := maxf(0.5, (float(env["hi"]) - float(env["lo"])) * 0.5 + margin)
	var flower_frac := float(sh["flowers"])
	for ci in centers.size():
		var c: Vector3 = centers[ci]
		var size := s_card * rng.randf_range(0.82, 1.15)
		var spin := rng.randf_range(0.0, TAU)
		var tilt := Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.2, 0.2),
			rng.randf_range(-0.35, 0.35))
		var uv_rot := rng.randi_range(0, 3)
		var is_flower := rng.randf() < flower_frac
		if ci >= n_emit:
			continue
		if is_flower and species == YELLOW:
			# Cacho amarelo pendente: cartões estreitos e verticais.
			_cluster(flowers, c, size * 0.95, spin, Vector3(0, -0.6, 0), uv_rot, crown_c, r,
				half_v, ctx, Vector2(FLOWER_YELLOW, 0.0), Vector2(0.55, 1.0))
		elif is_flower:
			_cluster(flowers, c, size, spin, tilt, uv_rot, crown_c, r, half_v, ctx,
				Vector2(FLOWER_PINK, 0.0), Vector2.ONE)
		else:
			_cluster(leaves, c, size, spin, tilt, uv_rot, crown_c, r, half_v, ctx,
				Vector2(FLOWER_NONE, 0.0), Vector2.ONE)
	(out["info"] as Dictionary)["clusters"] = mini(n_emit, centers.size())


## Palmeira (jerivá ou fênix): estipe sem galhos e frondes arqueadas.
static func _palm(spec: Dictionary, rng: RandomNumberGenerator, high: bool,
		ctx: Dictionary, out: Dictionary) -> void:
	var species := String(spec["species"])
	var tall := species == PALM_TALL
	var base: Vector3 = ctx["base"]
	var h := float(spec["height"])
	var r := float(spec["crown_radius"])
	var clear := float(spec["clear"])
	var yaw := float(spec["yaw"])
	var bark: Surf = out["bark"]
	var leaves: Surf = out["leaves"]
	var r0 := trunk_radius(species, h)

	# --- Estipe --------------------------------------------------------------
	var top_rel := h - (1.0 if tall else 1.8)
	var lean_dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var bend := (0.035 if tall else 0.015) * h * rng.randf_range(0.5, 1.0)
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var n_seg := 6 if tall else 4
	for i in n_seg + 1:
		var t := float(i) / float(n_seg)
		pts.append(base + Vector3(0.0, top_rel * t, 0.0) + lean_dir * bend * sin(t * PI * 0.6))
		var rr := r0
		if tall:
			rr = r0 * lerpf(1.25, 0.85, sqrt(t))
		else:
			rr = r0 * (1.1 - 0.12 * t + 0.1 * t * t)
		rad.append(rr)
	_tube(bark, pts, rad, (8 if tall else 10) if high else (6 if tall else 7), ctx, 1.0,
		0.9 if tall else 0.7)
	var top := pts[pts.size() - 1]

	# --- Frondes -------------------------------------------------------------
	var n_fronds := int(shape(species)["fronds"]) + rng.randi_range(0, 2)
	var segs := 7 if high else 4
	var length := r * (1.25 if tall else 1.15)
	var w_max := 0.9 if tall else 1.15
	var droop := 1.5 if tall else 1.15
	var lo_y := base.y + clear
	var axis_off := Vector2(top.x - base.x, top.z - base.z).length()
	for f in n_fronds:
		var az := yaw + float(f) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(az), 0.0, sin(az))
		var u := float(f) / float(maxi(1, n_fronds - 1))
		var elev := lerpf(deg_to_rad(72.0 if tall else 68.0), deg_to_rad(-5.0 if tall else 8.0), u) \
			+ rng.randf_range(-0.12, 0.12)
		var flen := length * rng.randf_range(0.85, 1.05)
		# Curva da raque: integra o ângulo, que cai ao longo da fronde.
		var curve := PackedVector3Array([top])
		var p := top
		for k in segs:
			var s := (float(k) + 0.5) / float(segs)
			var th := elev - droop * s
			p += (dir * cos(th) + Vector3.UP * sin(th)) * (flen / float(segs))
			curve.append(p)
		# Envelope: raio horizontal (do eixo da base) e altura mínima.
		var max_h := 0.0
		var min_y := INF
		for q in curve:
			max_h = maxf(max_h, Vector2(q.x - top.x, q.z - top.z).length())
			min_y = minf(min_y, q.y)
		var limit := r - axis_off - w_max * 0.55
		if max_h > limit and max_h > 0.01:
			var kh := maxf(0.1, limit) / max_h
			for i in curve.size():
				var q2 := curve[i]
				curve[i] = Vector3(top.x + (q2.x - top.x) * kh, q2.y, top.z + (q2.z - top.z) * kh)
		var floor_y := lo_y + w_max * 0.3
		if min_y < floor_y and top.y > floor_y:
			var kv := (top.y - floor_y) / maxf(0.01, top.y - min_y)
			for i in curve.size():
				var q3 := curve[i]
				if q3.y < top.y:
					curve[i] = Vector3(q3.x, top.y - (top.y - q3.y) * kv, q3.z)
		_frond(leaves, curve, w_max * rng.randf_range(0.85, 1.05), ctx)
	(out["info"] as Dictionary)["fronds"] = n_fronds


## Fronde: tira em "V" raso ao longo da curva da raque (dois folíolos por
## segmento, um de cada lado), textura de fronde (UV2.y = 1).
static func _frond(s: Surf, curve: PackedVector3Array, w_max: float, ctx: Dictionary) -> void:
	var n := curve.size()
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var mids := PackedVector3Array()
	var nrms := PackedVector3Array()
	var vv := PackedFloat32Array()
	for i in n:
		var t := (curve[mini(i + 1, n - 1)] - curve[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3.UP)
		if side.length_squared() < 0.0001:
			side = Vector3.RIGHT
		side = side.normalized()
		var up_l := side.cross(t).normalized()
		if up_l.y < 0.0:
			up_l = -up_l
		var sv := float(i) / float(n - 1)
		var w := w_max * pow(maxf(0.0, sin(PI * pow(sv, 0.8))), 0.6)
		w = maxf(w, 0.06)
		# Folíolos levantados ~20° (o "V" da fronde).
		var hw := w * 0.5
		left.append(curve[i] + side * hw * 0.94 + up_l * hw * 0.34)
		right.append(curve[i] - side * hw * 0.94 + up_l * hw * 0.34)
		mids.append(curve[i])
		nrms.append(up_l)
		vv.append(sv)
	for i in range(n - 1):
		var na := nrms[i]
		var nb := nrms[i + 1]
		var ca := _wind_color(mids[i], ctx, 0.4 + 0.6 * vv[i], 0.9)
		var cb := _wind_color(mids[i + 1], ctx, 0.4 + 0.6 * vv[i + 1], 0.9)
		var cl0 := _wind_color(left[i], ctx, 0.4 + 0.6 * vv[i], 0.9)
		var cl1 := _wind_color(left[i + 1], ctx, 0.4 + 0.6 * vv[i + 1], 0.9)
		var cr0 := _wind_color(right[i], ctx, 0.4 + 0.6 * vv[i], 0.9)
		var cr1 := _wind_color(right[i + 1], ctx, 0.4 + 0.6 * vv[i + 1], 0.9)
		var u2 := Vector2(FLOWER_NONE, 1.0)
		# Metade esquerda: u de 0,5 (raque) a 0 (ponta dos folíolos).
		s.tri(mids[i], left[i], left[i + 1], na, na, nb,
			Vector2(0.5, vv[i]), Vector2(0.0, vv[i]), Vector2(0.0, vv[i + 1]), ca, cl0, cl1, u2, na)
		s.tri(mids[i], left[i + 1], mids[i + 1], na, nb, nb,
			Vector2(0.5, vv[i]), Vector2(0.0, vv[i + 1]), Vector2(0.5, vv[i + 1]), ca, cl1, cb, u2, na)
		# Metade direita: u de 0,5 a 1.
		s.tri(mids[i], right[i], right[i + 1], na, na, nb,
			Vector2(0.5, vv[i]), Vector2(1.0, vv[i]), Vector2(1.0, vv[i + 1]), ca, cr0, cr1, u2, na)
		s.tri(mids[i], right[i + 1], mids[i + 1], na, nb, nb,
			Vector2(0.5, vv[i]), Vector2(1.0, vv[i + 1]), Vector2(0.5, vv[i + 1]), ca, cr1, cb, u2, na)


# ------------------------------------------------------------ Internos ----

## Raio do envelope dos cachos na altura relativa `y_rel` (acima da base):
## elipsoide "cheio" (expoente 2,5), como as copas arredondadas das fotos.
static func _env_radius(env: Dictionary, y_rel: float) -> float:
	var lo := float(env["lo"])
	var hi := float(env["hi"])
	if y_rel < lo or y_rel > hi:
		return 0.0
	var ym := (lo + hi) * 0.5
	var t := absf(y_rel - ym) / maxf(0.01, (hi - lo) * 0.5)
	return float(env["r"]) * sqrt(maxf(0.0, 1.0 - pow(t, 2.5)))


## Traz `c` para dentro do envelope (altura e raio).
static func _clamp_to_env(env: Dictionary, base: Vector3, c: Vector3) -> Vector3:
	var lo := float(env["lo"])
	var hi := float(env["hi"])
	var y_rel := clampf(c.y - base.y, lo + 0.01, hi - 0.01)
	var er := maxf(0.05, _env_radius(env, y_rel))
	var hv := Vector2(c.x - base.x, c.z - base.z)
	if hv.length() > er:
		hv = hv.normalized() * er
	return Vector3(base.x + hv.x, base.y + y_rel, base.z + hv.y)


## Ponto do tronco na altura `y_rel` (interpolação linear na polilinha).
static func _point_at_height(pts: PackedVector3Array, y_rel: float) -> Vector3:
	var y := pts[0].y + y_rel
	for i in range(pts.size() - 1):
		if y <= pts[i + 1].y:
			var t := (y - pts[i].y) / maxf(0.001, pts[i + 1].y - pts[i].y)
			return pts[i].lerp(pts[i + 1], clampf(t, 0.0, 1.0))
	return pts[pts.size() - 1]


static func _wind_color(v: Vector3, ctx: Dictionary, flutter: float, expo: float) -> Color:
	var base: Vector3 = ctx["base"]
	var h := float(ctx["h"])
	var t := clampf((v.y - base.y) / h, 0.0, 1.0)
	var rad := Vector2(v.x - base.x, v.z - base.z).length()
	var w := t * t + 0.12 * t * clampf(rad / maxf(0.1, float(ctx["r"])), 0.0, 1.0)
	return Color(clampf(w * h / WIND_COLOR_SCALE, 0.0, 1.0), float(ctx["phase"]), flutter, expo)


## Tubo (tronco, galho ou estipe) com anéis transportados ao longo da curva.
## `tex` vai em UV2.y (0 = casca, 1 = estipe); `v_len` = metros por repetição
## da textura ao longo do tubo.
static func _tube(s: Surf, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int,
		ctx: Dictionary, tex: float, v_len: float) -> void:
	var n := pts.size()
	if n < 2:
		return
	var rings: Array[PackedVector3Array] = []
	var dirs: Array[PackedVector3Array] = []
	var t0 := (pts[1] - pts[0]).normalized()
	var ref := Vector3.RIGHT if absf(t0.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var side := t0.cross(ref).normalized()
	var vacc := PackedFloat32Array()
	var acc := 0.0
	for i in n:
		var t: Vector3
		if i == 0:
			t = t0
		elif i == n - 1:
			t = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			t = (pts[i + 1] - pts[i - 1]).normalized()
		# Transporte paralelo: o lado do anel acompanha a curva sem torcer.
		side = (side - t * side.dot(t))
		if side.length_squared() < 0.0001:
			side = t.cross(Vector3.UP)
		side = side.normalized()
		var up2 := t.cross(side).normalized()
		var ring := PackedVector3Array()
		var dr := PackedVector3Array()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var d := side * cos(a) + up2 * sin(a)
			ring.append(pts[i] + d * radii[i])
			dr.append(d)
		rings.append(ring)
		dirs.append(dr)
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		vacc.append(acc)
	var reps := maxf(1.0, round(TAU * radii[0] / 0.45))
	var u2 := Vector2(0.0, tex)
	for i in range(n - 1):
		for k in sides:
			var k2 := (k + 1) % sides
			var a := rings[i][k]
			var b := rings[i][k2]
			var c := rings[i + 1][k2]
			var d := rings[i + 1][k]
			var na := dirs[i][k]
			var nb := dirs[i][k2]
			var nc := dirs[i + 1][k2]
			var nd := dirs[i + 1][k]
			var u0 := float(k) / float(sides) * reps
			var u1 := float(k + 1) / float(sides) * reps
			var ua := Vector2(u0, vacc[i] / v_len)
			var ub := Vector2(u1, vacc[i] / v_len)
			var uc := Vector2(u1, vacc[i + 1] / v_len)
			var ud := Vector2(u0, vacc[i + 1] / v_len)
			# A base do tronco fica no chão: peso de balanço EXATAMENTE zero
			# (t = 0 na altura da base em _wind_color).
			var ca := _wind_color(a, ctx, 0.0, 1.0)
			var cb := _wind_color(b, ctx, 0.0, 1.0)
			var cc := _wind_color(c, ctx, 0.0, 1.0)
			var cd := _wind_color(d, ctx, 0.0, 1.0)
			var facing := (na + nb + nc + nd)
			s.tri(a, b, c, na, nb, nc, ua, ub, uc, ca, cb, cc, u2, facing)
			s.tri(a, c, d, na, nc, nd, ua, uc, ud, ca, cc, cd, u2, facing)


## Cacho: três cartões cruzados em torno do eixo "para fora". `aspect`
## estreita (x) ou alonga (y) os cartões — cachos amarelos pendentes.
static func _cluster(s: Surf, c: Vector3, size: float, spin: float, tilt: Vector3,
		uv_rot: int, crown_c: Vector3, r: float, half_v: float, ctx: Dictionary,
		u2: Vector2, aspect: Vector2) -> void:
	var out := (c - crown_c) * Vector3(1.0, 0.6, 1.0)
	if out.length_squared() < 0.0001:
		out = Vector3.UP
	out = (out.normalized() + tilt).normalized()
	var ref := Vector3.UP if absf(out.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var a := out.cross(ref).normalized().rotated(out, spin)
	var b := out.cross(a).normalized()
	var diag1 := (a + b).normalized()
	var diag2 := (a - b).normalized()
	# Plano 0 de frente para fora; planos 1 e 2 contêm o eixo "para fora".
	var planes := [[a, b], [out, diag1], [out, diag2]]
	if aspect != Vector2.ONE:
		# Cacho pendente: os três planos contêm a vertical.
		var hz := Vector3(a.x, 0.0, a.z).normalized()
		if hz.length_squared() < 0.01:
			hz = Vector3.RIGHT
		planes = [[hz, Vector3.DOWN], [hz.rotated(Vector3.UP, 1.05), Vector3.DOWN],
			[hz.rotated(Vector3.UP, -1.05), Vector3.DOWN]]
	var rel := c - crown_c
	var expo := clampf(Vector2(rel.x, rel.z).length() / maxf(0.3, r) * 0.7
		+ clampf(rel.y / half_v, -1.0, 1.0) * 0.35 + 0.15, 0.0, 1.0)
	var hu := size * 0.5 * aspect.x
	var hv := size * 0.5 * aspect.y
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for pl in planes:
		var u: Vector3 = pl[0]
		var v: Vector3 = pl[1]
		var n := u.cross(v).normalized()
		if n.dot(out) < 0.0:
			n = -n
		var corners := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv,
			c - u * hu + v * hv]
		var ns: Array[Vector3] = []
		var cs: Array[Color] = []
		var us: Array[Vector2] = []
		for k in 4:
			var q: Vector3 = corners[k]
			var sph := ((q - crown_c) / Vector3(maxf(0.3, r), half_v, maxf(0.3, r))).normalized()
			ns.append(n.lerp(sph, 0.7).normalized())
			cs.append(_wind_color(q, ctx, 0.6 + 0.4 * float((k + uv_rot) % 2), expo))
			us.append(uvs[(k + uv_rot) % 4] if aspect == Vector2.ONE else uvs[k])
		s.tri(corners[0], corners[1], corners[2], ns[0], ns[1], ns[2], us[0], us[1], us[2],
			cs[0], cs[1], cs[2], u2, n)
		s.tri(corners[0], corners[2], corners[3], ns[0], ns[2], ns[3], us[0], us[2], us[3],
			cs[0], cs[2], cs[3], u2, n)
