class_name TreeGenerator
extends RefCounted
## Gerador procedural de árvores urbanas (change `improve-urban-trees`, D1/D2).
##
## Cinco espécies, inspiradas nas fotos de referência do usuário (só forma e
## cor):
##   rounded       copa verde, densa e arredondada (oiti)
##   pink_bloom    copa arredondada toda em flor rosa (ipê-rosa)
##   yellow_bloom  copa toda em flor amarela (ipê-amarelo)
##   palm_tall     palmeira alta e fina, frondes arqueadas (jerivá)
##   palm_short    palmeira baixa e grossa, leque largo de frondes (fênix)
##
## Árvores de copa: tronco curto que se abre em V em galhos grossos; cada galho
## se divide em secundários e raminhos, e cada raminho termina num TUFO de
## folhas (cachos de cartões cruzados, textura RGBA recortada por alfa). Os
## tufos ficam espalhados numa cúpula mais larga que alta, com vãos entre eles
## por onde aparecem os galhos — não numa bola uniforme.
## Palmeiras: estipe sem galhos e frondes em tira "V" ao longo de uma curva
## arqueada, com textura de folíolos recortados. A fênix tem estipe fino e
## curvo, com textura de losangos (bases das folhas), e uma coroa densa de
## frondes: as novas sobem, as velhas pendem abaixo do topo do estipe.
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
## 1 = estipe anelado do jerivá, 2 = estipe em losangos da fênix).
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
## entorno. Árvores de copa: `primaries` (galhos que saem da bifurcação),
## `central` (galho quase vertical que leva folha ao topo), `clumps` (tufos de
## folhas) e `per_clump` (cachos de cartões por tufo). Palmeiras: `fronds`.
static func shape(species: String) -> Dictionary:
	match species:
		PINK:
			# Ipê: copa aberta em vaso, tufos mais espaçados.
			return {"radius": 0.58, "clear": 0.27, "primaries": 4, "central": false,
				"clumps": 19, "per_clump": 7, "flowers": 1.0}
		YELLOW:
			return {"radius": 0.56, "clear": 0.26, "primaries": 4, "central": true,
				"clumps": 22, "per_clump": 7, "flowers": 1.0}
		PALM_TALL:
			return {"radius": 0.32, "fronds": 20}
		PALM_SHORT:
			return {"radius": 0.46, "fronds": 56}
		_:
			return {"radius": 0.54, "clear": 0.26, "primaries": 4, "central": true,
				"clumps": 24, "per_clump": 7, "flowers": 0.0}


## Raio do tronco (m) acima da raiz; cresce com a altura da árvore.
static func trunk_radius(species: String, height: float) -> float:
	match species:
		PALM_TALL:
			return 0.15 + 0.004 * height
		PALM_SHORT:
			return 0.16 + 0.008 * height
		_:
			return 0.06 + 0.018 * height


## Raio do tronco na base (raiz alargada) — é o que a colisão cobre.
static func base_radius(species: String, height: float) -> float:
	match species:
		PALM_TALL:
			return trunk_radius(species, height) * 1.25
		PALM_SHORT:
			return trunk_radius(species, height) * 1.15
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
	return clampf(0.26 * r + 0.42, 0.85, 1.75)


## Raio de um tufo de folhas numa copa de raio `r`.
static func clump_radius(r: float) -> float:
	return clampf(0.20 * r + 0.30, 0.7, 1.4)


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


## Árvore de copa (verde, ipê-rosa, ipê-amarelo).
##
## Ordem: (1) sorteia os centros dos tufos numa cúpula larga, com distância
## mínima entre eles (são os vãos da copa); (2) abre o tronco em galhos grossos
## na bifurcação; (3) cada tufo pega o galho mais próximo, e os tufos de um
## galho se repartem em secundários; (4) um raminho sai do secundário até cada
## tufo; (5) cada tufo vira um punhado de cachos de cartões.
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
	var s_max := s_card * 1.12
	var rc := clump_radius(r)
	# Envelope dos CENTROS dos cachos: encolhido para que nenhum canto de cartão
	# passe do raio nem desça abaixo do clear.
	var margin := s_max * 0.72
	var env := {
		"r": maxf(0.3, r - margin),
		"lo": clear + margin,
		"hi": maxf(clear + margin + 0.6, h - s_max * 0.35),
	}
	var lo := float(env["lo"])
	var hi := float(env["hi"])

	# --- 1. Centros dos tufos (cúpula) ------------------------------------------
	# Copas grandes (parque) pedem mais tufos que as de quintal: a área da cúpula
	# cresce com o raio.
	var n_clumps := int(round(float(sh["clumps"]) * clampf(pow(r / 3.5, 1.3), 0.75, 1.5))) \
		+ rng.randi_range(0, 2)
	var d_min := rc * 1.35
	var clumps: Array[Vector3] = []
	var guard := 0
	while clumps.size() < n_clumps and guard < n_clumps * 60:
		guard += 1
		var y_rel := lerpf(lo, hi, pow(rng.randf(), 0.9))
		var er := _env_radius(env, y_rel)
		var az := rng.randf_range(0.0, TAU)
		# Tufos na casca externa da cúpula (onde a luz chega); o miolo fica com
		# os galhos à mostra.
		var fr := lerpf(0.5, 1.0, sqrt(rng.randf()))
		if er < rc:
			fr = rng.randf()
		var c := Vector3(base.x + cos(az) * er * fr, base.y + y_rel, base.z + sin(az) * er * fr)
		var ok := true
		for o in clumps:
			if o.distance_to(c) < d_min:
				ok = false
				break
		if ok:
			clumps.append(c)
	if clumps.is_empty():
		clumps.append(Vector3(base.x, base.y + (lo + hi) * 0.5, base.z))

	# --- 2. Tronco curto até a bifurcação ------------------------------------
	var r0 := trunk_radius(species, h)
	var fork := clampf(0.75 * clear, 1.7, maxf(1.7, clear - 0.3))
	var lean_dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var lean := 0.02 * h * rng.randf_range(0.4, 1.0)
	var trunk_pts := PackedVector3Array()
	var trunk_rad := PackedFloat32Array()
	var heights := [0.0, 0.3, fork * 0.55, fork]
	var radii := [r0 * 1.3, r0 * 1.04, r0 * 0.96, r0 * 0.9]
	for i in heights.size():
		var y := float(heights[i])
		var off := lean_dir * lean * pow(y / h, 1.2) if i > 0 else Vector3.ZERO
		trunk_pts.append(base + Vector3(0.0, y, 0.0) + off)
		trunk_rad.append(float(radii[i]))
	_tube(bark, trunk_pts, trunk_rad, 8 if high else 6, ctx, 0.0, 1.2)
	var fork_p := trunk_pts[trunk_pts.size() - 1]
	(out["info"] as Dictionary)["fork"] = fork

	# --- 3. Galhos grossos (abertos em V) --------------------------------------
	var n_prim := int(sh["primaries"]) + rng.randi_range(0, 1)
	var limbs: Array[Dictionary] = []
	for i in n_prim:
		var az := yaw + TAU * float(i) / float(n_prim) + rng.randf_range(-0.35, 0.35)
		var dir := Vector3(cos(az), 0.0, sin(az))
		var y_end := lerpf(lo, hi, rng.randf_range(0.18, 0.38))
		var reach := _env_radius(env, y_end) * rng.randf_range(0.42, 0.58)
		var end := Vector3(base.x, base.y + y_end, base.z) + dir * reach
		var start := fork_p + Vector3(0.0, rng.randf_range(-0.05, 0.25), 0.0) + dir * r0 * 0.3
		limbs.append({"start": start, "end": end, "r": r0 * rng.randf_range(0.58, 0.68)})
	if bool(sh["central"]):
		# Líder curto: sobe pelo meio e leva folhas ao topo da cúpula.
		var top_end := Vector3(base.x, base.y + lerpf(lo, hi, 0.55), base.z) \
			+ Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
		limbs.append({"start": fork_p + Vector3(0.0, 0.1, 0.0), "end": top_end, "r": r0 * 0.55})
	var groups: Array = []
	for l in limbs:
		groups.append([])
	for c in clumps:
		var best := 0
		var best_d := INF
		for li in limbs.size():
			var d := (limbs[li]["end"] as Vector3).distance_to(c)
			if d < best_d:
				best_d = d
				best = li
		(groups[best] as Array).append(c)
	for li in limbs.size():
		var lb: Dictionary = limbs[li]
		var a: Vector3 = lb["start"]
		var b: Vector3 = lb["end"]
		var m := a.lerp(b, 0.5) + Vector3(0.0, a.distance_to(b) * 0.08, 0.0)
		var rl := float(lb["r"])
		_tube(bark, PackedVector3Array([a, m, b]), PackedFloat32Array([rl, rl * 0.72, rl * 0.45]),
			6 if high else 4, ctx, 0.0, 1.2)
	(out["info"] as Dictionary)["primaries"] = limbs.size()

	# --- 4. Secundários e raminhos até cada tufo ------------------------------
	var twigs := 0
	for li in limbs.size():
		var g: Array = groups[li]
		if g.is_empty():
			continue
		var lb2: Dictionary = limbs[li]
		var lend: Vector3 = lb2["end"]
		var rl2 := float(lb2["r"]) * 0.45
		# Reparte os tufos do galho em até 3 secundários, pela direção em
		# torno do galho (ângulo horizontal a partir do fim do galho).
		g.sort_custom(func(p1: Vector3, p2: Vector3) -> bool:
			return atan2(p1.z - lend.z, p1.x - lend.x) < atan2(p2.z - lend.z, p2.x - lend.x))
		var n_sec := clampi(int(ceil(float(g.size()) / 3.0)), 1, 3)
		for si in n_sec:
			var i0 := int(float(si) * float(g.size()) / float(n_sec))
			var i1 := int(float(si + 1) * float(g.size()) / float(n_sec))
			if i1 <= i0:
				continue
			var avg := Vector3.ZERO
			for k in range(i0, i1):
				avg += g[k]
			avg /= float(i1 - i0)
			var sec_end := lend.lerp(avg, 0.62)
			var sm := lend.lerp(sec_end, 0.5) + Vector3(0.0, lend.distance_to(sec_end) * 0.1, 0.0)
			_tube(bark, PackedVector3Array([lend, sm, sec_end]),
				PackedFloat32Array([rl2, rl2 * 0.7, rl2 * 0.5]), 4 if high else 3, ctx, 0.0, 1.2)
			for k in range(i0, i1):
				var cc: Vector3 = g[k]
				var tw_end := sec_end.lerp(cc, 0.85)
				_tube(bark, PackedVector3Array([sec_end, tw_end]),
					PackedFloat32Array([rl2 * 0.45, 0.02]), 3, ctx, 0.0, 1.2)
				twigs += 1
	(out["info"] as Dictionary)["twigs"] = twigs

	# --- 5. Tufos: punhados de cachos ------------------------------------------
	# Preset baixo: menos cachos por tufo (o rng é consumido igual nos dois
	# presets, então a forma da árvore não muda).
	# Copa pequena (quintal, canteiro): menos cachos por tufo, senão os tufos se
	# fundem numa bola.
	var per := maxi(3, int(round(float(sh["per_clump"]) * clampf(r / 4.0, 0.55, 1.0))))
	var per_emit := per if high else maxi(2, int(ceil(float(per) * 0.55)))
	var crown_c := Vector3(base.x, base.y + (lo + hi) * 0.5, base.z)
	var half_v := maxf(0.5, (hi - lo) * 0.5 + margin)
	var flower_frac := float(sh["flowers"])
	var n_clusters := 0
	for c in clumps:
		var outward := Vector3(c.x - base.x, 0.0, c.z - base.z)
		for k in per:
			var off := Vector3.ZERO
			if k > 0:
				var a2 := rng.randf_range(0.0, TAU)
				# Tufo em placa (mais largo que alto), como as camadas de folhas
				# da foto do ipê — evita o "pompom" na ponta do galho.
				var u := rng.randf_range(0.4, 1.15)
				off = Vector3(cos(a2) * rc * u, rng.randf_range(-0.35, 0.6) * rc * 0.45,
					sin(a2) * rc * u)
			else:
				off = Vector3(0.0, rc * 0.2, 0.0)
			# Os tufos de baixo pendem um pouco (folhas caem na ponta do galho).
			if outward.length() > 0.01:
				off -= Vector3(0.0, 0.12 * rc, 0.0)
			var cpos := _clamp_to_env(env, base, c + off)
			var size := s_card * rng.randf_range(0.8, 1.12)
			var spin := rng.randf_range(0.0, TAU)
			var tilt := Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.2, 0.2),
				rng.randf_range(-0.35, 0.35))
			var uv_rot := rng.randi_range(0, 3)
			var is_flower := rng.randf() < flower_frac
			if k >= per_emit:
				continue
			n_clusters += 1
			if is_flower:
				var tone := FLOWER_YELLOW if species == YELLOW else FLOWER_PINK
				_cluster(flowers, cpos, size, spin, tilt, uv_rot, crown_c, r, half_v, ctx,
					Vector2(tone, 0.0))
			else:
				_cluster(leaves, cpos, size, spin, tilt, uv_rot, crown_c, r, half_v, ctx,
					Vector2(FLOWER_NONE, 0.0))
	(out["info"] as Dictionary)["clumps"] = clumps.size()
	(out["info"] as Dictionary)["clump_centers"] = clumps
	(out["info"] as Dictionary)["clump_radius"] = rc
	(out["info"] as Dictionary)["clusters"] = n_clusters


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

	# --- Frondes (curvas relativas ao topo do estipe) --------------------------
	# Jerivá: poucas frondes longas, arqueadas. Fênix: coroa densa — as frondes
	# novas (do meio) sobem quase retas e as velhas (de fora) saem mais abaixo
	# e pendem, descendo abaixo do topo do estipe.
	var n_fronds := int(shape(species)["fronds"]) + rng.randi_range(0, 2 if tall else 4)
	var segs := 7 if high else 4
	var length := r * (1.25 if tall else 1.2)
	var w_max := 0.9 if tall else 0.8
	var rel_curves: Array[PackedVector3Array] = []
	var widths := PackedFloat32Array()
	var rise := 0.0
	for f in n_fronds:
		var az := yaw + float(f) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(az), 0.0, sin(az))
		var u := float(f) / float(maxi(1, n_fronds - 1))
		var elev := 0.0
		var droop := 0.0
		var p := Vector3.ZERO
		var flen := length * rng.randf_range(0.85, 1.05)
		if tall:
			elev = lerpf(deg_to_rad(72.0), deg_to_rad(-5.0), u) + rng.randf_range(-0.12, 0.12)
			droop = 1.5
		else:
			elev = lerpf(deg_to_rad(68.0), deg_to_rad(-38.0), pow(u, 0.8)) \
				+ rng.randf_range(-0.1, 0.1)
			droop = lerpf(0.85, 2.1, u)
			# As velhas saem mais abaixo na cabeça da coroa e mais para fora.
			p = dir * r0 * lerpf(0.4, 1.3, u) - Vector3(0.0, lerpf(0.0, 0.55, u), 0.0)
			flen *= lerpf(0.72, 1.0, sqrt(u))
		var curve := PackedVector3Array([p])
		for k in segs:
			var s2 := (float(k) + 0.5) / float(segs)
			var th := elev - droop * s2
			p += (dir * cos(th) + Vector3.UP * sin(th)) * (flen / float(segs))
			curve.append(p)
		for q in curve:
			rise = maxf(rise, q.y)
		rel_curves.append(curve)
		widths.append(w_max * rng.randf_range(0.85, 1.05))

	# --- Estipe --------------------------------------------------------------
	# A altura total da árvore é o topo das frondes: o estipe vai até h − subida.
	var top_rel := h - (1.0 if tall else clampf(rise, 0.15 * h, 0.6 * h))
	var lean_dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var perp := Vector3(-lean_dir.z, 0.0, lean_dir.x)
	var bend := (0.035 if tall else 0.06) * h * rng.randf_range(0.5, 1.0)
	var bend2 := 0.0 if tall else 0.025 * h * rng.randf_range(-1.0, 1.0)
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var n_seg := 6
	for i in n_seg + 1:
		var t := float(i) / float(n_seg)
		var off := lean_dir * bend * sin(t * PI * 0.6)
		if not tall:
			# Fênix: estipe curvo em "S" suave, como o da foto.
			off = lean_dir * bend * sin(t * PI * 0.75) + perp * bend2 * sin(t * PI * 1.5)
		pts.append(base + Vector3(0.0, top_rel * t, 0.0) + off)
		var rr := r0
		if tall:
			rr = r0 * lerpf(1.25, 0.85, sqrt(t))
		else:
			# Base alargada, fuste fino e a "cabeça" das bases das folhas.
			rr = r0 * (1.15 - 0.2 * t) + r0 * 0.55 * smoothstep(0.7, 1.0, t)
		rad.append(rr)
	_tube(bark, pts, rad, (8 if tall else 9) if high else (6 if tall else 7), ctx,
		1.0 if tall else 2.0, 0.9 if tall else 0.55)
	var top := pts[pts.size() - 1]

	# --- Frondes no lugar, dentro do envelope ----------------------------------
	var lo_y := base.y + clear
	var axis_off := Vector2(top.x - base.x, top.z - base.z).length()
	var min_frond_y := INF
	for fi in rel_curves.size():
		var curve: PackedVector3Array = rel_curves[fi]
		for i in curve.size():
			curve[i] = top + curve[i]
		# Envelope: raio horizontal (do eixo da base) e altura mínima.
		var max_h := 0.0
		var min_y := INF
		for q in curve:
			max_h = maxf(max_h, Vector2(q.x - top.x, q.z - top.z).length())
			min_y = minf(min_y, q.y)
		var limit := r - axis_off - widths[fi] * 0.55
		if max_h > limit and max_h > 0.01:
			var kh := maxf(0.1, limit) / max_h
			for i in curve.size():
				var q2 := curve[i]
				curve[i] = Vector3(top.x + (q2.x - top.x) * kh, q2.y, top.z + (q2.z - top.z) * kh)
		var floor_y := lo_y + widths[fi] * 0.3
		if min_y < floor_y and top.y > floor_y:
			var kv := (top.y - floor_y) / maxf(0.01, top.y - min_y)
			for i in curve.size():
				var q3 := curve[i]
				if q3.y < top.y:
					curve[i] = Vector3(q3.x, top.y - (top.y - q3.y) * kv, q3.z)
		for q4 in curve:
			min_frond_y = minf(min_frond_y, q4.y)
		_frond(leaves, curve, widths[fi], ctx)
	var info: Dictionary = out["info"]
	info["fronds"] = n_fronds
	info["trunk_top_y"] = top.y
	info["frond_min_y"] = min_frond_y
	info["trunk_radius"] = r0
	info["trunk_bend"] = axis_off


## Fronde: tira em "V" raso ao longo da curva da raque (dois folíolos por
## segmento, um de cada lado), textura de fronde (UV2.y = 1).
static func _frond(s: Surf, curve: PackedVector3Array, w_max: float, ctx: Dictionary) -> void:
	var n := curve.size()
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var mids := PackedVector3Array()
	var nrms := PackedVector3Array()
	var vv := PackedFloat32Array()
	# Lado fixo da fronde inteira: a raque é uma curva plana (azimute + vertical),
	# então o lado horizontal perpendicular ao azimute vale em todo ponto — mesmo
	# onde a fronde pendente passa da vertical (tangente local × UP inverteria).
	var hd := Vector3(curve[n - 1].x - curve[0].x, 0.0, curve[n - 1].z - curve[0].z)
	if hd.length_squared() < 0.0001:
		hd = Vector3(curve[1].x - curve[0].x, 0.0, curve[1].z - curve[0].z)
	if hd.length_squared() < 0.0001:
		hd = Vector3.FORWARD
	var side := hd.normalized().cross(Vector3.UP).normalized()
	for i in n:
		var t := (curve[mini(i + 1, n - 1)] - curve[maxi(i - 1, 0)]).normalized()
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
## cúpula — já larga embaixo (as pontas dos galhos pendem), mais larga a 32%
## da altura da copa, de ombro cheio e topo achatado, como a copa do ipê da foto.
const DOME_WIDEST := 0.32

static func _env_radius(env: Dictionary, y_rel: float) -> float:
	var lo := float(env["lo"])
	var hi := float(env["hi"])
	if y_rel < lo or y_rel > hi:
		return 0.0
	var t := (y_rel - lo) / maxf(0.01, hi - lo)
	var f := 0.0
	if t < DOME_WIDEST:
		f = 0.7 + 0.3 * sin(t / DOME_WIDEST * PI * 0.5)
	else:
		# Ombro cheio e topo achatado (expoente < 1 na raiz).
		var q := (t - DOME_WIDEST) / (1.0 - DOME_WIDEST)
		f = pow(maxf(0.0, 1.0 - q * q), 0.35)
	return float(env["r"]) * f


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


## Cacho: três cartões cruzados em torno do eixo "para fora".
static func _cluster(s: Surf, c: Vector3, size: float, spin: float, tilt: Vector3,
		uv_rot: int, crown_c: Vector3, r: float, half_v: float, ctx: Dictionary,
		u2: Vector2) -> void:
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
	var rel := c - crown_c
	var expo := clampf(Vector2(rel.x, rel.z).length() / maxf(0.3, r) * 0.7
		+ clampf(rel.y / half_v, -1.0, 1.0) * 0.35 + 0.15, 0.0, 1.0)
	var hu := size * 0.5
	var hv := size * 0.5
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
			us.append(uvs[(k + uv_rot) % 4])
		s.tri(corners[0], corners[1], corners[2], ns[0], ns[1], ns[2], us[0], us[1], us[2],
			cs[0], cs[1], cs[2], u2, n)
		s.tri(corners[0], corners[2], corners[3], ns[0], ns[2], ns[3], us[0], us[2], us[3],
			cs[0], cs[2], cs[3], u2, n)
