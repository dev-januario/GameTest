extends RefCounted
class_name ScenarioBuilder
## Construtor do cenário experimental v0.7.0.
##
## Recebe a planta (`ScenarioPlan`) e monta a geometria em UM `Node3D`,
## agrupando tudo por material: cada material vira UMA `MeshInstance3D`
## (poucas draw calls). A colisão é um `StaticBody3D` com caixas.
##
## Nada aqui depende do gerador antigo de 25 km²: é um cenário fechado,
## controlado e desenhado à mão a partir das medidas do plano.

var kit: ScenarioKit
var root: Node3D
var collision: StaticBody3D

var _meshes: Dictionary = {}      # key -> ScenarioMesh
var _mats: Dictionary = {}        # key -> Material
var _facade_keys: Array[String] = []

## Contadores para validação/teste.
var stats: Dictionary = {
	"houses": 0, "buildings": 0, "trees": 0, "lamps": 0,
	"draw_nodes": 0, "collision_boxes": 0, "triangles": 0,
	"drains": 0,
}

var _rng := RandomNumberGenerator.new()
## Relevo real (null = mapa plano). Cobre os blocos com colinas suaves e
## mantém as vias planas; as casas ficam sobre plataformas planas.
var terrain: ScenarioTerrain
## Raiz dos oclusores (occlusion culling).
var _occluders_root: Node3D
## Raiz dos setores (4 quadrantes) — organização + culling por setor.
var _sectors_root: Node3D
## Trechos de sarjeta construídos: {a, b, outward, drains: Array[float]}.
## Usados para gerar a película de escoamento da chuva.
var _gutter_runs: Array[Dictionary] = []
## Nó do escoamento (criado sob demanda quando começa a chover).
var gutter_flow_root: Node3D


func build(parent: Node3D, scenario_kit: ScenarioKit, seed_value: int = 20261202) -> void:
	kit = scenario_kit
	kit.ensure_built()
	_rng.seed = seed_value
	# Relevo: colinas nos QUADRANTES (blocos); as vias ficam planas (graduadas).
	# Cada casa recebe uma plataforma plana (pad) na altura local do relevo.
	terrain = ScenarioTerrain.build(ScenarioPlan.quadrant_rects(), ScenarioPlan.lot_layout())

	root = Node3D.new()
	root.name = "Scenario"
	parent.add_child(root)

	collision = StaticBody3D.new()
	collision.name = "ScenarioCollision"
	collision.collision_layer = 1
	collision.collision_mask = 0
	root.add_child(collision)

	_prepare_facade_keys()
	_build_ground()
	_build_terrain()
	_build_asphalt()
	_build_sidewalks()
	_build_median()
	_build_plazas()
	_build_drains()
	_build_houses()
	_build_vegetation()
	_build_lamps()
	_build_traffic_signals()
	_build_boundary()
	_commit_meshes()


# -------------------------------------------------------- Infraestrutura ---

func _prepare_facade_keys() -> void:
	for i in kit.facade_tints.size():
		var key := "facade_%d" % i
		_facade_keys.append(key)
		_mats[key] = kit.facade_variant(kit.facade_tints[i])


func _m(key: String, mat: Material = null) -> ScenarioMesh:
	if not _meshes.has(key):
		_meshes[key] = ScenarioMesh.new()
		if mat != null:
			_mats[key] = mat
	return _meshes[key]


## Chão de grama do cenário inteiro (100 × 100 m) + colisão.
##
## O chão visual fica um pouco ABAIXO de y=0 (GROUND_Y) e NÃO colide: onde há
## relevo, a malha do terreno cobre; onde é plano (vias), o próprio piso graduado
## (y=0) é a referência. A colisão de piso é a caixa plana (y=0) + o trimesh.
func _build_ground() -> void:
	var m := _m("ground", kit.grass)
	var b := ScenarioPlan.bounds_rect()
	# -0.10 evita z-fighting com o terreno nos pontos onde ele tende a y=0.
	m.quad_up(b.position.x, b.position.y, b.end.x, b.end.y, ScenarioPlan.GROUND_Y - 0.10)
	_add_collision_box(Vector2.ZERO, Vector2(ScenarioPlan.SIZE, ScenarioPlan.SIZE),
		ScenarioPlan.GROUND_Y, -2.0)


## Relevo real das praças verdes: uma malha de grama (com normal/triplanar) e
## uma colisão trimesh por praça. O núcleo urbano continua plano.
##
## A colisão trimesh é criada ANTES da caixa plana do chão? Não: a caixa plana
## (em `_build_ground`) cobre 100×100 m em y=0; onde o relevo sobe acima de 0,
## o jogador anda SOBRE a malha do relevo (mais alta). Onde o relevo desce
## (saia), a caixa plana continua sendo o piso. Assim não há buracos.
func _build_terrain() -> void:
	if terrain == null:
		return
	var patches := terrain.build_patches()
	if patches.is_empty():
		return
	# Nó dedicado, para a validação/localização.
	var tnode := Node3D.new()
	tnode.name = "Terrain"
	root.add_child(tnode)
	for i in patches.size():
		var patch: Dictionary = patches[i]
		var mi := MeshInstance3D.new()
		mi.name = "M_terrain_%d" % i
		mi.mesh = patch["mesh"]
		mi.material_override = kit.grass
		# O relevo RECEBE sombra (das casas/árvores) mas NÃO projeta a própria
		# sombra: as colinas são suaves e o auto-sombreamento é imperceptível,
		# enquanto projetar custa ~2 ms no mapa inteiro.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tnode.add_child(mi)
		stats["draw_nodes"] += 1
		# Colisão trimesh (mesma geometria da malha).
		var shape := CollisionShape3D.new()
		var tri := ConcavePolygonShape3D.new()
		tri.set_faces(patch["faces"])
		# Colisão pelos dois lados: garante que o piso seja sólido mesmo com
		# qualquer inversão de winding (custo desprezível para poucos tris).
		tri.backface_collision = true
		shape.shape = tri
		collision.add_child(shape)
		stats["collision_boxes"] += 1


## Lajes de asfalto: rua (eixo Z) e avenida (eixo X), evitando sobreposição.
##
## IMPORTANTE: o asfalto termina em `*_asphalt_edge()` (borda nominal menos a
## largura da sarjeta). A faixa da sarjeta é desenhada pelo MEIO-FIO
## (`_curb_run`), com a calha rebaixada. Sem isso as duas superfícies ficariam
## coplanares em y=ROAD_Y e brigariam por profundidade (z-fighting).
func _build_asphalt() -> void:
	var street := _m("asphalt", kit.asphalt)
	var y := ScenarioPlan.ROAD_Y
	var sh := ScenarioPlan.street_asphalt_edge()
	# A rua termina na borda do PANO DE SARJETA da guia da praça (45.65), não
	# na linha da guia (46): o pano ocupa os últimos GUTTER_W metros.
	var se := ScenarioPlan.street_asphalt_end_edge()
	# Rua: faixa contínua no eixo Z (atravessa o cruzamento; a mediana é
	# interrompida aqui, então o miolo do cruzamento fica todo asfaltado).
	street.quad_up(-sh, -se, sh, se, y)

	var ave := _m("asphalt_avenue", kit.asphalt_avenue)
	var half := ScenarioPlan.HALF
	var n_out := ScenarioPlan.avenue_asphalt_edge()
	var n_in := ScenarioPlan.AVE_CARRIAGE_INNER
	# Dois sentidos (faixas z[4.6,13.6] e z[-13.6,-4.6]); a mediana e as
	# ciclovias ocupam z[-4.6,4.6] e NÃO são asfalto.
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var xa := sh * sx
		var xb := half * sx
		var x0 := minf(xa, xb)
		var x1 := maxf(xa, xb)
		ave.quad_up(x0, n_in, x1, n_out, y)
		ave.quad_up(x0, -n_out, x1, -n_in, y)

	# FRENTE do canteiro no cruzamento. A laje da RUA já vai até
	# `street_asphalt_edge()` (= 5.65) em |x|, para todo z. A faixa
	# 5.65 < |x| ≤ 6.00 diante da ponta é o PANO DE SARJETA da guia do
	# canteiro (desenhado por `_curb_path`), e 3.35 ≤ |z| ≤ 4.6 é a ciclovia.
	# Só sobram os RECORTES DOS CANTOS: o quadrado [5.65, 7.2] × [1.8, 3.35]
	# menos o quarto de disco da aresta externa do pano (raio R + GW). Eles
	# encostam no pano e na laje da rua só pela aresta (nada coplanar).
	var cross := _m("asphalt", kit.asphalt)
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			cross.polygon_up(ScenarioPlan.median_corner_asphalt_polygon(
				float(sxv), float(szv)), y)


## Calçadas (topo a CURB_H) + MEIO-FIO de concreto com volume real.
##
## Composição obrigatória, do asfalto para fora: ASFALTO → SARJETA →
## MEIO-FIO (face + chanfro + topo) → CALÇADA. Não existe material
## intermediário: sarjeta, meio-fio e calçada são todos concreto.
##
## O perfil vem de `ScenarioPlan.curb_profile()` (fonte única), então a
## geometria, a colisão e os testes concordam sobre cada cota.
func _build_sidewalks() -> void:
	var sw := _m("sidewalk", kit.sidewalk)
	var curb := _m("curb", kit.curb)
	var top := ScenarioPlan.CURB_H
	var half := ScenarioPlan.HALF
	var sw_w := ScenarioPlan.STREET_SIDEWALK_W
	var sh := ScenarioPlan.STREET_HALF
	var se := ScenarioPlan.STREET_ASPHALT_END
	var ave_out := ScenarioPlan.AVE_CARRIAGE_OUTER
	var ave_half := ScenarioPlan.AVE_HALF

	# --- Calçadas da RUA (x=±[6,8]), interrompidas pela avenida. ---
	# A laje vai do fim do TOPO do meio-fio (`street_walk_inner()` = 6.20)
	# até a borda do lote (`STREET_HALF` = 8.00): largura = 1.80 m.
	# Somando os 0,20 m do topo do meio-fio, o concreto caminhável totaliza os
	# 2,00 m de `STREET_SIDEWALK_W` — a largura da calçada é PRESERVADA, apenas
	# dividida entre a guia e a laje.
	# (Bug anterior: somava `sw_w` e a laje ia até x=10.0, invadindo o lote.)
	var wi := ScenarioPlan.street_walk_inner()
	var walk_w := sh - wi
	# Invariante: topo do meio-fio + laje = largura nominal da calçada.
	assert(is_equal_approx(walk_w + ScenarioPlan.CURB_W, sw_w),
		"largura da calçada preservada: %.2f + %.2f = %.2f"
		% [walk_w, ScenarioPlan.CURB_W, sw_w])
	# A laje vai até `se + CURB_W` (46.2), onde começa a laje da praça: a guia
	# da praça agora só cobre a largura da pista (|x| <= 6) e o canto em
	# meia-esquadria; a faixa 6.2 <= |x| <= 8 em z [46, 46.2] é calçada.
	var se_walk := se + ScenarioPlan.CURB_W
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var x0 := minf(sx * wi, sx * (wi + walk_w))
		_slab(sw, Rect2(Vector2(x0, ave_half), Vector2(walk_w, se_walk - ave_half)), top)
		_slab(sw, Rect2(Vector2(x0, -se_walk), Vector2(walk_w, se_walk - ave_half)), top)
		_add_collision_box(Vector2(x0 + walk_w * 0.5, (ave_half + se) * 0.5),
			Vector2(walk_w, se - ave_half), top, 0.0)
		_add_collision_box(Vector2(x0 + walk_w * 0.5, -(ave_half + se) * 0.5),
			Vector2(walk_w, se - ave_half), top, 0.0)

	# --- Calçadas EXTERNAS da AVENIDA (z=±[13.6,16.1]), a partir de |x|=8. ---
	var awi := ScenarioPlan.avenue_walk_inner()
	var awalk_w := ave_half - awi
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		for sxv in [1.0, -1.0]:
			var sx := float(sxv)
			var xa := sh * sx
			var xb := half * sx
			var x0 := minf(xa, xb)
			var z0 := minf(sz * awi, sz * ave_half)
			_slab(sw, Rect2(Vector2(x0, z0), Vector2(absf(xb - xa), awalk_w)), top)
			_add_collision_box(Vector2(x0 + absf(xb - xa) * 0.5, z0 + awalk_w * 0.5),
				Vector2(absf(xb - xa), awalk_w), top, 0.0)

	# --- Pads de esquina: fecham o encontro rua×avenida com CINTO ARREDONDADO.
	#     A laje é o polígono convexo de `corner_slab_polygon()` (canto interno
	#     recortado pelo arco). O fillet de asfalto preenche o triângulo de
	#     pista que sobra entre a borda reta do asfalto e o arco do pano de
	#     sarjeta, de modo que nenhum ponto do canto exponha o gramado.
	var asphalt_corner := _m("asphalt", kit.asphalt)
	var road_y := ScenarioPlan.ROAD_Y
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			# 1) Fillet de asfalto (pista) — desenhado PRIMEIRO (cota menor).
			asphalt_corner.polygon_up(
				ScenarioPlan.corner_asphalt_polygon(sx, sz), road_y)
			# 2) Laje de calçada com o canto arredondado.
			var poly := ScenarioPlan.corner_slab_polygon(sx, sz)
			sw.polygon_up(poly, top)
			# Colisão da laje: duas caixas que cobrem o retângulo MENOS o
			# quadradinho do arco (as caixas finas do arco cobrem o resto).
			var r := ScenarioPlan.CORNER_RADIUS
			var xa := minf(sx * wi, sx * ScenarioPlan.STREET_HALF)
			var xb := maxf(sx * wi, sx * ScenarioPlan.STREET_HALF)
			var za := minf(sz * awi, sz * ScenarioPlan.AVE_HALF)
			var zb := maxf(sz * awi, sz * ScenarioPlan.AVE_HALF)
			# Faixa além do arco (largura cheia, comprimento total − R).
			_add_collision_box(
				Vector2((xa + xb) * 0.5, sz * (awi + (ave_half - awi + 0.0) * 0.5)),
				Vector2(xb - xa, maxf(0.05, (ave_half - awi) - r)), top, 0.0)
			# Faixa lateral (só a parte além do arco em X).
			_add_collision_box(
				Vector2(sx * (wi + (ScenarioPlan.STREET_HALF - wi) * 0.5),
					sz * (awi + r * 0.5)),
				Vector2(maxf(0.05, (ScenarioPlan.STREET_HALF - wi) - r), r),
				top, 0.0)
			# NÃO se desenha mais a "rampa de acessibilidade" aqui: ela era uma
			# cunha de y=0 até y=CURB_H sobre a laje (que já está em CURB_H), ou
			# seja, geometria MORTA enterrada sob a calçada que só aparecia como
			# uma superfície espúria em y=0 na sonda (item 4.4). A laje de
			# esquina já cobre a área e a colisão já está em CURB_H.

	# --- MEIO-FIO: volume real ao longo de cada guia, com as bocas de lobo
	#     recortadas na face (a água entra por ali). ---
	var drains := ScenarioPlan.drain_specs()
	var edge := ScenarioPlan.STREET_ASPHALT_HALF
	var cr := ScenarioPlan.CORNER_RADIUS
	# As guias RETAS param na tangente do arco (não mais no canto vivo).
	# Na ponta da PRAÇA (|z| = se) a guia da rua termina em MEIA-ESQUADRIA com
	# a guia da praça: outward (sx, ±1), a soma dos dois outwards.
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var a_n := Vector2(sx * edge, ave_out + cr)
		var b_n := Vector2(sx * edge, se)
		_curb_run(curb, a_n, b_n, Vector2(sx, 0.0), _skips_for(a_n, b_n, drains),
			true, true, true, Vector2.ZERO, Vector2(sx, 1.0))
		var a_s := Vector2(sx * edge, -se)
		var b_s := Vector2(sx * edge, -(ave_out + cr))
		_curb_run(curb, a_s, b_s, Vector2(sx, 0.0), _skips_for(a_s, b_s, drains),
			true, true, true, Vector2(sx, -1.0), Vector2.ZERO)
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		for xr in [Vector2(edge + cr, half), Vector2(-half, -(edge + cr))]:
			var a2 := Vector2(xr.x, sz * ave_out)
			var b2 := Vector2(xr.y, sz * ave_out)
			_curb_run(curb, a2, b2, Vector2(0.0, sz), _skips_for(a2, b2, drains))
	# --- MEIO-FIO DO ARCO: extrusão CONTÍNUA do perfil ao longo da curva.
	#     Feita por `_curb_arc` (sem tampas internas) para não deixar emendas
	#     entre os segmentos do arco.
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var arc := ScenarioPlan.corner_return(sx, sz)
			var center: Vector2 = arc["center"]
			var pts: PackedVector2Array = arc["points"]
			_curb_arc(curb, pts, center)
			# Colisão do arco: caixas finas por segmento (mesmo estilo da guia).
			for i in range(pts.size() - 1):
				var pa2 := pts[i]
				var pb2 := pts[i + 1]
				var seg_mid := (pa2 + pb2) * 0.5
				var seg_out := ScenarioPlan.corner_outward(center, seg_mid)
				var s_in := -0.02
				var s_out := ScenarioPlan.CURB_W
				var thick := s_out - s_in
				var seg_dir := (pb2 - pa2)
				var seg_len := seg_dir.length()
				seg_dir = seg_dir / seg_len
				# Caixa alinhada aos eixos que envolve o segmento inclinado com
				# segurança (nunca invade a pista porque o arco está recuado).
				var box_center := seg_mid + seg_out * ((s_in + s_out) * 0.5)
				var size_x := absf(seg_dir.x) * seg_len + absf(seg_out.x) * thick
				var size_z := absf(seg_dir.y) * seg_len + absf(seg_out.y) * thick
				_add_collision_box(box_center,
					Vector2(maxf(0.05, size_x), maxf(0.05, size_z)), top, 0.0)


## Intervalos (em metros ao longo do trecho a→b) onde a FACE do meio-fio deve
## ser omitida, porque ali existe uma boca de lobo.
func _skips_for(a: Vector2, b: Vector2, drains: Array[Dictionary]) -> Array:
	var along := (b - a)
	var length := along.length()
	if length < 0.001:
		return []
	along = along / length
	var out: Array = []
	for spec in drains:
		var p: Vector2 = spec["pos"]
		# Distância do centro da boca até a linha da guia.
		var rel := p - a
		var d := rel.dot(along)
		var perp := absf(rel.dot(Vector2(-along.y, along.x)))
		if perp > 0.25 or d < 0.0 or d > length:
			continue
		var hl := ScenarioPlan.DRAIN_LEN * 0.5
		out.append(Vector2(maxf(0.0, d - hl), minf(length, d + hl)))
	return out


## Constrói um TRECHO DE MEIO-FIO com volume de concreto.
##
## `a` e `b` são as extremidades da guia (borda nominal da pista, em XZ) e
## `outward` aponta da pista para a CALÇADA. `skips` são os intervalos onde a
## FACE do meio-fio é omitida (bocas de lobo).
##
## Gera, ao longo do trecho: pano de SARJETA com calha rebaixada, FACE
## inclinada, CHANFRO do canto e TOPO plano com juntas de dilatação.
##
## Compartilha a MESMA primitiva (`swept_sections`) e a MESMA seção
## transversal (`_curb_section`) do arco de esquina, para que a emenda
## reta↔arco herde o mesmo anel e não haja degrau nem cunha na tangência.
## `with_gutter`: emite o pano de SARJETA (s <= 0). `register_flow`: registra
## o trecho para o escoamento da chuva.
##
## `miter_a` / `miter_b`: quando diferentes de zero, são o outward da seção da
## ponta `a` / `b`, e a tampa daquela ponta é omitida. Num canto vivo entre duas
## guias, passar a SOMA (não normalizada) dos dois outwards faz cada ponto
## `estação + miter*s` cair exatamente na interseção das duas retas deslocadas
## de `s`: as duas guias geram a mesma seção diagonal (meia-esquadria) e fecham
## sem vão e sem sobreposição.
func _curb_run(m: ScenarioMesh, a: Vector2, b: Vector2, outward: Vector2,
		skips: Array = [], with_gutter: bool = true,
		register_flow: bool = true, with_collision: bool = true,
		miter_a: Vector2 = Vector2.ZERO, miter_b: Vector2 = Vector2.ZERO) -> void:
	var prof := ScenarioPlan.curb_profile()
	var along := b - a
	var length := along.length()
	if length < 0.001:
		return
	along = along / length
	var out3 := Vector3(outward.x, 0.0, outward.y).normalized()
	if register_flow:
		# Guarda o trecho (e as bocas nele) para o escoamento da chuva.
		var drain_t: Array[float] = []
		for sk in skips:
			drain_t.append((float(sk.x) + float(sk.y)) * 0.5)
		_gutter_runs.append({
			"a": a, "b": b, "outward": outward, "drains": drain_t,
			"miter_a": miter_a, "miter_b": miter_b,
		})

	# Cortes ao longo do trecho: subdivide para que as bocas de lobo caiam em
	# fronteiras exatas (nada de face atravessando o vão da grade).
	var cuts: Array[float] = [0.0, length]
	var n_steps := maxi(1, int(ceil(length / 1.5)))
	for i in range(n_steps + 1):
		cuts.append(length * float(i) / float(n_steps))
	for sk in skips:
		cuts.append(clampf(float(sk.x), 0.0, length))
		cuts.append(clampf(float(sk.y), 0.0, length))
	cuts.sort()

	# Indices de FAIXA do perfil que pertencem ao pano de sarjeta (s <= 0).
	# A boca de lobo abre vão APENAS nessas faixas: a face, o chanfro e o TOPO
	# continuam desenhados, então a guia permanece contínua e o que some é só o
	# piso da sarjeta, exatamente onde a água é captada.
	var gutter_bands: Array = []
	if with_gutter:
		for k in range(prof.size() - 1):
			if float((prof[k + 1] as Dictionary)["s"]) <= 0.001:
				gutter_bands.append(k)
	else:
		# Sem pano de sarjeta: omite as faixas ABAIXO do pe da guia. A face, o
		# chanfro e o topo continuam, entao o perfil de acabamento e o mesmo.
		for k in range(prof.size() - 1):
			if float((prof[k + 1] as Dictionary)["s"]) <= 0.001:
				gutter_bands.append(k)

	for ci in range(cuts.size() - 1):
		var z0 := cuts[ci]
		var z1 := cuts[ci + 1]
		if z1 - z0 < 0.0005:
			continue
		var zc := (z0 + z1) * 0.5
		var in_skip := false
		for sk in skips:
			if zc > float(sk.x) and zc < float(sk.y):
				in_skip = true
				break

		# Duas seções (nas duas extremidades do corte), calculadas UMA vez.
		# Nas pontas em meia-esquadria a seção usa o outward diagonal.
		var o0 := miter_a if (z0 <= 1e-6 and miter_a != Vector2.ZERO) else outward
		var o1 := miter_b if (z1 >= length - 1e-6 and miter_b != Vector2.ZERO) \
			else outward
		var sec0 := _curb_section(a + along * z0, o0, outward)
		var sec1 := _curb_section(a + along * z1, o1, outward)
		# O pano de sarjeta e omitido quando:
		#  - a borda NAO tem sarjeta (`with_gutter = false`: canteiro, praca), ou
		#  - este corte cai dentro de uma BOCA DE LOBO (a agua entra ali).
		var skip_bands: Array = gutter_bands if (not with_gutter or in_skip) \
			else []
		m.swept_sections([sec0, sec1], skip_bands)

		# Junta de dilatação: rebaixo estreito no TOPO do meio-fio.
		var jz := _curb_joint_center(z0, z1)
		if jz >= 0.0:
			var jw := ScenarioPlan.CURB_JOINT_W * 0.5
			var s_top0 := ScenarioPlan.CURB_BATTER + ScenarioPlan.CURB_CHAMFER
			var s_top1 := ScenarioPlan.CURB_W
			var jy := ScenarioPlan.CURB_H - 0.006
			var r0 := _curb_pt(a, along, outward, s_top0, jz - jw, ScenarioPlan.CURB_H)
			var r1 := _curb_pt(a, along, outward, s_top1, jz - jw, ScenarioPlan.CURB_H)
			var r2 := _curb_pt(a, along, outward, s_top1, jz + jw, ScenarioPlan.CURB_H)
			var r3 := _curb_pt(a, along, outward, s_top0, jz + jw, ScenarioPlan.CURB_H)
			# Fundo do rebaixo (deslocado para baixo) + paredes laterais.
			var f0 := Vector3(r0.x, jy, r0.z)
			var f1 := Vector3(r1.x, jy, r1.z)
			var f2 := Vector3(r2.x, jy, r2.z)
			var f3 := Vector3(r3.x, jy, r3.z)
			m.quad_facing(f0, f1, f2, f3, Vector3.UP)
			m.quad_facing(r0, r1, f1, f0, -out3)

	# Fechamentos das duas extremidades do trecho (evita "casca aberta").
	# Ponta em meia-esquadria não tem tampa: a guia vizinha continua dali.
	for zend in [0.0, length]:
		if (zend == 0.0 and miter_a != Vector2.ZERO) \
				or (zend != 0.0 and miter_b != Vector2.ZERO):
			continue
		var cap_n := -along if zend == 0.0 else along
		var sec_end := _curb_section(a + along * zend, outward)
		var cap_pts: PackedVector3Array = sec_end["points"]
		for k in range(prof.size() - 1):
			var y0 := float((prof[k] as Dictionary)["y"])
			var y1 := float((prof[k + 1] as Dictionary)["y"])
			var e0 := cap_pts[k]
			var e1 := cap_pts[k + 1]
			m.quad_facing(
				Vector3(e0.x, y0, e0.z), Vector3(e1.x, y0, e1.z),
				Vector3(e1.x, y1, e1.z), Vector3(e0.x, y1, e0.z),
				Vector3(cap_n.x, 0.0, cap_n.y))

	# Colisão: só a FACE do meio-fio é degrau. O pano de sarjeta é
	# caminhável (a calha é rasa, ~2 cm), então a caixa de colisão
	# começa no pé da guia (s=-0.02) e não invade a pista. Se ela
	# incluísse a sarjeta, o jogador seria barrado 35 cm antes da guia.
	var is_along_z := absf(along.y) > absf(along.x)
	var half_len := length * 0.5
	var s_in := -0.02
	var s_out := ScenarioPlan.CURB_W
	var thick := s_out - s_in
	# Guia ao longo de Z: fina em X (thick) e comprida em Z (length).
	# Guia ao longo de X: comprida em X (length) e fina em Z (thick).
	var size := Vector2(thick, half_len * 2.0) if is_along_z \
		else Vector2(half_len * 2.0, thick)
	if with_collision:
		var mid := (a + b) * 0.5
		var center := mid + outward * ((s_in + s_out) * 0.5)
		_add_collision_box(center, size, ScenarioPlan.CURB_H, 0.0)


## Ponto do perfil em espaço de mundo: `a` + along*z + outward*s, na altura y.
func _curb_pt(a: Vector2, along: Vector2, outward: Vector2, s: float, z: float,
		y: float) -> Vector3:
	var p := a + along * z + outward * s
	return Vector3(p.x, y, p.y)


## Seção transversal do meio-fio numa ESTAÇÃO, pronta para `swept_sections()`.
##
## `station` é o ponto da borda nominal da pista (onde fica o pé da guia) e
## `outward` aponta da pista para a calçada. Devolve os pontos do perfil já em
## espaço de mundo e a normal de cada ponto.
##
## Esta é a FONTE ÚNICA da seção transversal: tanto o trecho reto
## (`_curb_run`) quanto o arco (`_curb_arc`) a usam, para que a emenda reta↔arco
## herde o mesmo anel e não haja degrau nem cunha na tangência.
##
## `outward` pode ser NÃO unitário (meia-esquadria de `_curb_run`): a posição
## usa o vetor como veio, e a normal usa a direção normalizada.
##
## `band_normals`: normal de SOMBREAMENTO de cada faixa do perfil (k..k+1)
## nesta estação, girada pelo outward da estação. `swept_sections` a usa por
## vértice, então segmentos vizinhos de uma curva compartilham a normal na
## estação comum. `normal_outward` (opcional) substitui o outward só nessas
## normais: na meia-esquadria a seção é diagonal, mas a guia continua plana
## até o canto vivo, sem arredondar a quina.
func _curb_section(station: Vector2, outward: Vector2,
		normal_outward: Vector2 = Vector2.ZERO) -> Dictionary:
	var prof := ScenarioPlan.curb_profile()
	var out_n := outward.normalized()
	var band_out := (normal_outward if normal_outward != Vector2.ZERO
		else outward).normalized()
	var band_nrms := PackedVector3Array()
	for k in range(prof.size() - 1):
		var segn := _profile_seg_normal(prof, k)
		band_nrms.append((Vector3(band_out.x, 0.0, band_out.y) * segn.x
			+ Vector3.UP * segn.y).normalized())
	var pts := PackedVector3Array()
	var nrms := PackedVector3Array()
	for k in prof.size():
		var p: Dictionary = prof[k]
		var sv := float(p["s"])
		var yv := float(p["y"])
		# Normal do perfil: no plano (outward, up) a normal para FORA do
		# concreto é a média das normais dos segmentos vizinhos, o que suaviza
		# o chanfro sem classificar cada trecho do perfil.
		var n2 := _profile_normal(prof, k)
		var w := station + outward * sv
		pts.append(Vector3(w.x, yv, w.y))
		nrms.append((Vector3(out_n.x, 0.0, out_n.y) * n2.x
			+ Vector3.UP * n2.y).normalized())
	return {"points": pts, "normals": nrms, "band_normals": band_nrms}


## Normal 2D (outward, up) do perfil no ponto `k`, média dos segmentos vizinhos.
func _profile_normal(prof: Array, k: int) -> Vector2:
	var acc := Vector2.ZERO
	if k > 0:
		acc += _profile_seg_normal(prof, k - 1)
	if k < prof.size() - 1:
		acc += _profile_seg_normal(prof, k)
	if acc.length_squared() < 1e-12:
		return Vector2(0.0, 1.0)
	return acc.normalized()


## Normal 2D do segmento `k` do perfil (de k para k+1), apontando para fora.
func _profile_seg_normal(prof: Array, k: int) -> Vector2:
	var p0: Dictionary = prof[k]
	var p1: Dictionary = prof[k + 1]
	var ds := float(p1["s"]) - float(p0["s"])
	var dy := float(p1["y"]) - float(p0["y"])
	var n2 := Vector2(-dy, ds)
	if n2.length_squared() < 1e-12:
		return Vector2(0.0, 1.0)
	return n2.normalized()


## Constrói o MEIO-FIO ao longo de um ARCO de esquina (concordância).
##
## `pts` é o arco amostrado (de uma tangente à outra) e `center` é o centro do
## arco (do lado da calçada).
##
## CORREÇÃO IMPORTANTE: a seção transversal é calculada UMA VEZ POR ESTAÇÃO
## (radial exato `station - center`) e REUTILIZADA pelos dois segmentos que
## compartilham aquela estação. Antes o perfil era recalculado por segmento,
## com o radial do ponto médio, e segmentos vizinhos tinham radiais diferentes
## — o que abria cunhas em cada junta (26,2 mm na borda interna do topo do
## meio-fio, 45,8 mm na borda externa do pano de sarjeta, para R=1,2 m e 12
## segmentos) e deixava o gramado aparecer por baixo. Agora o vão é zero por
## construção, porque a topologia é compartilhada.
##
## Não há tampas internas — só nas duas extremidades do arco — então o
## meio-fio fecha com as guias retas sem emenda. O topo recebe juntas de
## dilatação como nas retas.
func _curb_arc(m: ScenarioMesh, pts: PackedVector2Array, center: Vector2) -> void:
	# Radial EXATO em cada estação (o arco é circular). NÃO registra trecho de
	# escoamento: o escoamento é por guia reta (8 trechos) e o arco não tem
	# boca de lobo.
	var outs := PackedVector2Array()
	for p in pts:
		outs.append(ScenarioPlan.corner_outward(center, p))
	_curb_path(m, pts, outs, true)


## Meio-fio ao longo de um CAMINHO qualquer (polilinha de estações), com uma
## seção transversal por estação COMPARTILHADA entre segmentos vizinhos.
##
## `outs[i]` aponta da pista para o topo da guia na estação `pts[i]`. É a
## rotina usada pelo arco das esquinas (`_curb_arc`) e pela guia do canteiro
## (laterais + cantos + ponta numa sequência só), garantindo malha sem cunha
## nas emendas reta↔arco.
##
## `with_gutter = false` omite as faixas do pano de sarjeta (s <= 0): a face,
## o chanfro e o topo continuam iguais aos da rua.
func _curb_path(m: ScenarioMesh, pts: PackedVector2Array, outs: PackedVector2Array,
		with_gutter: bool) -> void:
	var prof := ScenarioPlan.curb_profile()
	var n := pts.size()
	if n < 2 or outs.size() != n:
		return

	# --- 1) Uma seção por estação, compartilhada entre segmentos vizinhos. ---
	var sections: Array = []
	for i in n:
		sections.append(_curb_section(pts[i], outs[i]))

	# --- 2) Fita contínua: nenhuma face interna, nenhuma cunha. ---
	var skip_bands: Array = []
	if not with_gutter:
		for k in range(prof.size() - 1):
			if float((prof[k + 1] as Dictionary)["s"]) <= 0.001:
				skip_bands.append(k)
	m.swept_sections(sections, skip_bands)

	# --- 3) Juntas de dilatação no TOPO, ao longo do comprimento do caminho. ---
	var dist := 0.0
	var sp := ScenarioPlan.CURB_JOINT_SPACING
	for i in range(n - 1):
		var pa := pts[i]
		var pb := pts[i + 1]
		var l := pa.distance_to(pb)
		if l < 1e-5:
			continue
		var along := (pb - pa) / l
		var jz := ceilf(dist / sp) * sp if sp > 0.0 else INF
		while jz < dist + l:
			if jz > dist:
				var t := (jz - dist) / l
				var jpt := pa + (pb - pa) * t
				var outward := outs[i].lerp(outs[i + 1], t).normalized()
				_curb_joint_at(m, jpt, along, outward)
			jz += sp
		dist += l

	# --- 4) Tampas só nas duas extremidades do caminho. Usam a MESMA seção da
	#        estação, garantindo continuidade. ---
	for end_i in [0, n - 1]:
		var sec: Dictionary = sections[end_i]
		var tang2: Vector2
		if end_i == 0:
			tang2 = (pts[1] - pts[0]).normalized()
		else:
			tang2 = (pts[n - 1] - pts[n - 2]).normalized()
		var cap_n := -tang2 if end_i == 0 else tang2
		var cap_pts: PackedVector3Array = sec["points"]
		for k in range(prof.size() - 1):
			if skip_bands.has(k):
				continue
			var y0 := float((prof[k] as Dictionary)["y"])
			var y1 := float((prof[k + 1] as Dictionary)["y"])
			var a := cap_pts[k]
			var b := cap_pts[k + 1]
			m.quad_facing(
				Vector3(a.x, y0, a.z), Vector3(b.x, y0, b.z),
				Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z),
				Vector3(cap_n.x, 0.0, cap_n.y))


## Junta de dilatação (rebaixo estreito no TOPO da guia) num ponto do caminho.
func _curb_joint_at(m: ScenarioMesh, jpt: Vector2, along: Vector2,
		outward: Vector2) -> void:
	var out3 := Vector3(outward.x, 0.0, outward.y).normalized()
	var jw := ScenarioPlan.CURB_JOINT_W * 0.5
	var s_top0 := ScenarioPlan.CURB_BATTER + ScenarioPlan.CURB_CHAMFER
	var s_top1 := ScenarioPlan.CURB_W
	var jy := ScenarioPlan.CURB_H - 0.006
	var r0 := Vector3(jpt.x + outward.x * s_top0, ScenarioPlan.CURB_H,
		jpt.y + outward.y * s_top0)
	var r1 := Vector3(jpt.x + outward.x * s_top1, ScenarioPlan.CURB_H,
		jpt.y + outward.y * s_top1)
	var tang := along * jw
	var r0a := Vector3(r0.x - tang.x, r0.y, r0.z - tang.y)
	var r1a := Vector3(r1.x - tang.x, r1.y, r1.z - tang.y)
	var r0b := Vector3(r0.x + tang.x, r0.y, r0.z + tang.y)
	var r1b := Vector3(r1.x + tang.x, r1.y, r1.z + tang.y)
	var f0a := Vector3(r0a.x, jy, r0a.z)
	var f1a := Vector3(r1a.x, jy, r1a.z)
	var f0b := Vector3(r0b.x, jy, r0b.z)
	var f1b := Vector3(r1b.x, jy, r1b.z)
	m.quad_facing(f0a, f1a, f1b, f0b, Vector3.UP)
	m.quad_facing(r0a, r1a, f1a, f0a, -out3)


## Centro de uma junta de dilatação dentro do intervalo [z0,z1], ou -1 se não
## houver junta neste trecho.
func _curb_joint_center(z0: float, z1: float) -> float:
	var sp := ScenarioPlan.CURB_JOINT_SPACING
	if sp <= 0.0:
		return -1.0
	var n := ceilf(z0 / sp)
	var c := n * sp
	if c > z0 and c < z1:
		return c
	return -1.0


## Canteiro central elevado (grama + passarela central), interrompido no
## cruzamento.
##
## A PONTA do canteiro fica na linha da guia da rua (`median_end_x()` = 6,0),
## alinhada com as calçadas da avenida, e seus dois cantos são arredondados
## com o MESMO raio e o MESMO perfil das esquinas da rua. A guia inteira
## (lateral sul → canto → ponta → canto → lateral norte) é UMA sequência de
## estações extrudada por `_curb_path`, sem cunha nas emendas.
##
## Dentro do topo da guia: passarela (|z| <= AVE_WALK_W/2) e duas faixas de
## grama, todas em CURB_H e SEM sobreposição (antes a passarela ficava 1 cm
## acima de uma laje de grama de largura total e atravessava até a ponta,
## saindo para fora do nariz em semicírculo).
func _build_median() -> void:
	var median := _m("median", kit.median_grass)
	var walk := _m("median_walk", kit.sidewalk)
	var curb := _m("curb", kit.curb)
	var top := ScenarioPlan.CURB_H
	var half := ScenarioPlan.HALF
	var ex := ScenarioPlan.median_end_x()
	var inner_x := ex + ScenarioPlan.CURB_W
	var wz := ScenarioPlan.AVE_WALK_W * 0.5

	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		# Guia do canteiro: perfil COMPLETO, com o pano de sarjeta do lado da
		# pista (ciclovia nas laterais, rua na ponta). A ciclovia começa na
		# borda externa do pano (`bike_paint_inner()`) e o asfalto da frente
		# contorna o pano nos cantos (`median_corner_asphalt_polygon`).
		var path := ScenarioPlan.median_curb_path(sx)
		_curb_path(curb, path["points"], path["outward"], true)
		# Passarela central: da borda interna do topo da ponta até o fim.
		var wa := minf(sx * inner_x, sx * half)
		var wb := maxf(sx * inner_x, sx * half)
		walk.quad_up(wa, -wz, wb, wz, top)
		# Faixas de grama com o canto da ponta arredondado.
		for szv in [1.0, -1.0]:
			median.polygon_up(ScenarioPlan.median_grass_polygon(sx, float(szv)), top)
		_median_collision(sx)
	_build_bike_lanes()
	_build_intersection_paint()
	_build_street_class_paint()


## Ciclovias vermelhas dos dois lados do canteiro: UMA faixa contínua por lado,
## de ponta a ponta da avenida, atravessando o cruzamento sobre o asfalto da
## rua (antes parava em |x| = 8 e as duas metades da avenida não se ligavam).
##
## A tinta começa em `bike_paint_inner()` (borda externa do pano de sarjeta do
## canteiro): a largura nominal `AVE_BIKE_W` inclui o pano, como nas faixas da
## rua. As DUAS bordas ganham uma SAIA vertical de ROAD_Y até a cota da tinta,
## voltada para fora da tinta (canteiro na interna, avenida na externa): sem
## ela, a fresta de 6 mm entre a pista (ROAD_Y) e a tinta deixa ver o plano de
## grama por baixo da ciclovia — na borda externa a linha verde aparecia até
## com a câmera do jogador em pé (1,42 m).
##
## SINALIZAÇÃO (change `add-bike-lane-markings`): linha de bordo branca junto a
## cada borda e linha central amarela tracejada. As linhas ficam na MESMA cota
## da tinta vermelha, e o vermelho é RECORTADO onde elas passam (bandas
## longitudinais e, na banda central, os espaços entre os traços): cada ponto
## da faixa tem uma única superfície, sem par coplanar nem z-fighting. As
## margens externas são vermelhas, então as saias continuam em `M_bike`.
func _build_bike_lanes() -> void:
	var bike := _m("bike", kit.bike_lane)
	var white := _m("paint_white", kit.road_paint_white)
	var yellow := _m("paint_yellow", kit.road_paint_yellow)
	var half := ScenarioPlan.HALF
	var bi := ScenarioPlan.bike_paint_inner()
	var bo := ScenarioPlan.AVE_BIKE_OUTER
	var y0 := ScenarioPlan.ROAD_Y
	var y1 := ScenarioPlan.ROAD_Y + 0.006
	var bands := ScenarioPlan.bike_line_bands()
	var dashes := ScenarioPlan.bike_dash_spans()
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		# Vermelho entre as linhas (de dentro para fora).
		var z_prev := bi
		for band in bands:
			_bike_strip(bike, -half, half, sz * z_prev, sz * float(band["z0"]))
			z_prev = float(band["z1"])
		_bike_strip(bike, -half, half, sz * z_prev, sz * bo)
		# Linhas.
		for band in bands:
			var za := sz * float(band["z0"])
			var zb := sz * float(band["z1"])
			if String(band["kind"]) == "edge":
				_bike_strip(white, -half, half, za, zb)
				continue
			var x_prev := -half
			for d in dashes:
				if d.x > x_prev + 1e-4:
					_bike_strip(bike, x_prev, d.x, za, zb)
				_bike_strip(yellow, d.x, d.y, za, zb)
				x_prev = d.y
			if half > x_prev + 1e-4:
				_bike_strip(bike, x_prev, half, za, zb)
		# Saias das duas bordas (vermelhas).
		var zi := sz * bi
		bike.quad_facing(Vector3(-half, y0, zi), Vector3(half, y0, zi),
			Vector3(half, y1, zi), Vector3(-half, y1, zi), Vector3(0.0, 0.0, -sz))
		var zo := sz * bo
		bike.quad_facing(Vector3(-half, y0, zo), Vector3(half, y0, zo),
			Vector3(half, y1, zo), Vector3(-half, y1, zo), Vector3(0.0, 0.0, sz))


## PINTURA DO CRUZAMENTO (change `add-crosswalks-and-box-junction`).
##
## Faixas de pedestre (listras brancas) e área de conflito (borda e diagonais
## amarelas) como uma CAMADA sobre o asfalto, na mesma cota da ciclovia
## (`ROAD_Y + 0,006`: os 6 mm já são estáveis contra z-fighting com a câmera do
## jogador). Debaixo da tinta só há asfalto, então a fresta lateral mostra
## asfalto e não precisa de saia. A tinta nunca encosta na ciclovia (folga
## `PAINT_CLEAR`), então não existe par coplanar com ela.
func _build_intersection_paint() -> void:
	var white := _m("paint_white", kit.road_paint_white)
	var y := ScenarioPlan.ROAD_Y + 0.006
	for r in ScenarioPlan.crosswalk_stripes():
		white.quad_up(r.position.x, r.position.y, r.end.x, r.end.y, y)
	# A área de conflito amarela (quadriculado no centro do cruzamento) foi
	# removida a pedido do usuário: o cruzamento fica só com asfalto.


## Sinalização de cada braço de rua e de avenida, decidida pela classe dele
## (`StreetClass`):
## mesmas malhas e mesma cota da pintura do cruzamento.
func _build_street_class_paint() -> void:
	var meshes := {
		"white": _m("paint_white", kit.road_paint_white),
		"yellow": _m("paint_yellow", kit.road_paint_yellow),
	}
	var y := ScenarioPlan.ROAD_Y + 0.006
	for arm in ScenarioPlan.street_arms() + ScenarioPlan.avenue_arms():
		for piece in StreetClass.markings(arm):
			(meshes[piece["color"]] as ScenarioMesh).polygon_up(piece["poly"], y)


## Colisão do canteiro: segue o contorno arredondado da guia.
##
## Uma caixa cobrindo o retângulo além dos cantos, uma caixa na faixa reta da
## ponta (entre os dois cantos) e, em cada canto, uma caixa GIRADA por
## segmento do arco, indo da face da guia até o centro do arco. Uma caixa
## retangular até a ponta criaria paredes invisíveis de 15 cm nos recortes de
## asfalto dos cantos.
func _median_collision(sx: float) -> void:
	var top := ScenarioPlan.CURB_H
	var half := ScenarioPlan.HALF
	var mh := ScenarioPlan.AVE_MEDIAN_HALF
	var r := ScenarioPlan.CORNER_RADIUS
	var ex := ScenarioPlan.median_end_x()
	var cx := ex + r
	# Corpo: de x = cx (tangente dos cantos) até o fim, largura total.
	_add_collision_box(Vector2(sx * (cx + half) * 0.5, 0.0),
		Vector2(half - cx, mh * 2.0), top, 0.0)
	# Faixa reta da ponta: x de ex a cx, |z| <= mh - R.
	_add_collision_box(Vector2(sx * (ex + cx) * 0.5, 0.0),
		Vector2(r, (mh - r) * 2.0), top, 0.0)
	# Cantos: caixas giradas por segmento, da face da guia (s = -0.02) ao centro.
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var c := ScenarioPlan.median_corner_center(sx, sz)
		var arc := ScenarioPlan.arc_points(c, r, sz * PI * 0.5,
			(PI * 0.5) * sx * sz)
		var depth := r + 0.02
		for i in range(arc.size() - 1):
			var pa := arc[i]
			var pb := arc[i + 1]
			var d := pb - pa
			var seg_len := d.length()
			if seg_len < 1e-5:
				continue
			var mid := (pa + pb) * 0.5
			var inward := (c - mid).normalized()
			var center := mid + inward * (depth * 0.5 - 0.02)
			var yaw := atan2(-d.y, d.x)
			_add_collision_rot(center, Vector2(seg_len, depth), yaw, top, 0.0)


## Desenha a ciclovia (faixa vermelha) e seu meio-fio baixo.
func _bike_strip(m: ScenarioMesh, x0: float, x1: float, z0: float, z1: float) -> void:
	var y := ScenarioPlan.ROAD_Y + 0.006
	var za := minf(z0, z1)
	var zb := maxf(z0, z1)
	m.quad_up(x0, za, x1, zb, y)


# ------------------------------------------------------------- Praças -----

## Encerramento das extremidades da rua: praça elevada com árvores.
func _build_plazas() -> void:
	var plaza := _m("plaza", kit.grass)
	var curb := _m("curb", kit.curb)
	var top := ScenarioPlan.CURB_H
	var sh := ScenarioPlan.STREET_HALF
	var se := ScenarioPlan.STREET_ASPHALT_END
	var half := ScenarioPlan.HALF
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var za := se * sz
		var zb := half * sz
		# A laje da praca recua CURB_W da borda: o TOPO do meio-fio (agora com
		# perfil completo) ocupa essa faixa. Sem o recuo, o topo do meio-fio
		# fica COPLANAR sobre a laje em y=CURB_H (z-fighting medido pela sonda
		# de area no ponto seam_z46_10).
		var p_edge := za + sz * ScenarioPlan.CURB_W
		_slab(plaza, Rect2(Vector2(-sh, minf(p_edge, zb)),
			Vector2(sh * 2.0, absf(zb - p_edge))), top)
		# Borda da praça com o MESMO perfil de meio-fio da rua: pano de
		# sarjeta (o asfalto da rua termina em `street_asphalt_end_edge()`),
		# face, chanfro e topo. Vai só de guia a guia da rua (|x| <= 6) e
		# fecha em MEIA-ESQUADRIA com elas nas duas pontas. Sem escoamento e
		# sem colisão própria (a caixa da praça e o chão cobrem).
		# outward = +sz: o topo do meio-fio vai para DENTRO da praca.
		var eh := ScenarioPlan.STREET_ASPHALT_HALF
		_curb_run(curb, Vector2(-eh, za), Vector2(eh, za), Vector2(0.0, sz),
			[], true, false, false, Vector2(-1.0, sz), Vector2(1.0, sz))
		_add_collision_box(Vector2(0.0, (za + zb) * 0.5),
			Vector2(sh * 2.0, absf(zb - za)), top, 0.0)


# ---------------------------------------------------------- Drenagem ------

## BOCAS DE LOBO: caixa de concreto rebaixada na sarjeta + grade metálica.
##
## Posicionadas por `ScenarioPlan.drain_specs()` (junto ao pé do meio-fio,
## a montante das esquinas e repetidas em trechos extensos).
##
## A geometria NÃO fica "pousada" sobre o asfalto: a sarjeta e a face do
## meio-fio já vêm recortadas por `_skips_for()`; aqui desenhamos o interior
## da caixa (fundo + paredes) ABAIXO do nível da rua, a moldura de concreto e
## as barras da grade, de modo que se vê profundidade real.
func _build_drains() -> void:
	var frame := _m("curb", kit.curb)          # moldura: mesmo concreto da guia
	var grate := _m("metal_dark", kit.metal_dark)
	var void_mat := _m("drain_void", kit.drain_void)

	for spec in ScenarioPlan.drain_specs():
		var p: Vector2 = spec["pos"]
		var axis := String(spec["axis"])
		var inward: Vector2 = spec["dir"]          # da guia para dentro da pista
		# Direção ao longo da guia.
		var along := Vector2(0.0, 1.0) if axis == "z" else Vector2(1.0, 0.0)
		var hl := ScenarioPlan.DRAIN_LEN * 0.5
		var span := ScenarioPlan.DRAIN_SPAN
		# Topo da caixa no nível do PANO DE SARJETA (rebaixado), não na cota da
		# rua — assim a moldura/grades não sobressaem acima da sarjeta.
		var top := ScenarioPlan.ROAD_Y - ScenarioPlan.GUTTER_DIP
		var bottom := top - ScenarioPlan.DRAIN_DEPTH
		var fr := ScenarioPlan.DRAIN_FRAME

		# --- 1) Interior da caixa: fundo + 4 paredes (para dentro). ---
		var iu := hl - fr * 0.35
		var iv := span - fr * 0.35
		void_mat.quad_facing(_drain_pt(p, along, inward, -iu, 0.0, bottom),
			_drain_pt(p, along, inward, iu, 0.0, bottom),
			_drain_pt(p, along, inward, iu, iv, bottom),
			_drain_pt(p, along, inward, -iu, iv, bottom), Vector3.UP)
		void_mat.quad_facing(_drain_pt(p, along, inward, -iu, 0.0, top),
			_drain_pt(p, along, inward, iu, 0.0, top),
			_drain_pt(p, along, inward, iu, 0.0, bottom),
			_drain_pt(p, along, inward, -iu, 0.0, bottom),
			Vector3(along.x, 0.0, along.y))
		void_mat.quad_facing(_drain_pt(p, along, inward, iu, 0.0, top),
			_drain_pt(p, along, inward, iu, iv, top),
			_drain_pt(p, along, inward, iu, iv, bottom),
			_drain_pt(p, along, inward, iu, 0.0, bottom),
			Vector3(-inward.x, 0.0, -inward.y))
		void_mat.quad_facing(_drain_pt(p, along, inward, iu, iv, top),
			_drain_pt(p, along, inward, -iu, iv, top),
			_drain_pt(p, along, inward, -iu, iv, bottom),
			_drain_pt(p, along, inward, iu, iv, bottom),
			Vector3(-along.x, 0.0, -along.y))
		void_mat.quad_facing(_drain_pt(p, along, inward, -iu, iv, top),
			_drain_pt(p, along, inward, -iu, 0.0, top),
			_drain_pt(p, along, inward, -iu, 0.0, bottom),
			_drain_pt(p, along, inward, -iu, iv, bottom),
			Vector3(inward.x, 0.0, inward.y))

		# --- 2) MOLDURA de concreto INTEGRADA À SARJETA (não uma chapa na pista).
		# Antes a moldura era um anel PLANO na cota da rua (ROAD_Y), que se
		# estendia sobre o asfalto (z-fighting + borda mais larga que a
		# calçada). Agora a moldura é o próprio PANO DE SARJETA em volta do
		# bocal: fica DENTRO da faixa da sarjeta (nunca sobre a pista) e segue
		# o perfil rebaixado da sarjeta, casando com o pano desenhado por
		# `_curb_run` nas bordas u=±hl e com a face do meio-fio em v=0.
		#
		# Convenção de `v` (via `_drain_pt`): v=0 no pé da face do meio-fio;
		# v cresce para DENTRO da pista. A sarjeta ocupa v∈[0, GUTTER_W-0.02].
		var v_lo := 0.0
		# A borda da pista fica em `GUTTER_W - 0.02` porque a boca é colocada
		# 2 cm dentro da calçada (`STREET_ASPHALT_HALF - 0.02`); assim a moldura
		# termina EXATAMENTE na borda do asfalto (sem faixa de grama nem
		# sobreposição coplanar).
		var v_hi := ScenarioPlan.GUTTER_W - 0.02
		var ou := iu                      # borda u do bocal (abertura)
		var ov := iv                      # borda v do bocal (abertura)
		var ylo := _gutter_y(v_lo)
		var yhi := _gutter_y(v_hi)
		var yov := _gutter_y(ov)
		# Tira de fundo (curb→bocal) NÃO existe: a abertura encosta na guia.
		# Tira lateral +u (do bocal até a ponta do recorte, largura cheia).
		frame.quad_facing(
			_drain_pt(p, along, inward, ou, v_lo, ylo),
			_drain_pt(p, along, inward, hl, v_lo, ylo),
			_drain_pt(p, along, inward, hl, v_hi, yhi),
			_drain_pt(p, along, inward, ou, v_hi, yhi), Vector3.UP)
		# Tira lateral -u.
		frame.quad_facing(
			_drain_pt(p, along, inward, -hl, v_lo, ylo),
			_drain_pt(p, along, inward, -ou, v_lo, ylo),
			_drain_pt(p, along, inward, -ou, v_hi, yhi),
			_drain_pt(p, along, inward, -hl, v_hi, yhi), Vector3.UP)
		# Tira do lado da PISTA (entre o bocal e a borda do asfalto).
		frame.quad_facing(
			_drain_pt(p, along, inward, -ou, ov, yov),
			_drain_pt(p, along, inward, ou, ov, yov),
			_drain_pt(p, along, inward, ou, v_hi, yhi),
			_drain_pt(p, along, inward, -ou, v_hi, yhi), Vector3.UP)

		# --- 3) GRADE metálica: barras longitudinais elevadas. ---
		var bars := ScenarioPlan.DRAIN_BARS
		var bar_h := ScenarioPlan.DRAIN_BAR_H
		# As barras cobrem o BOCAL (dentro da abertura) e ficam logo abaixo da
		# sarjeta, apoiadas no topo da caixa — visíveis de cima, sem
		# sobressair ao piso.
		var usable := ov
		for bi in bars:
			var v := usable * (float(bi) + 0.5) / float(bars)
			var bw := usable / float(bars) * 0.46
			var y1 := ScenarioPlan.ROAD_Y - ScenarioPlan.GUTTER_DIP - 0.004
			var y0 := y1 - bar_h
			var s0 := _drain_pt(p, along, inward, -ou, v - bw * 0.5, y0)
			var s1 := _drain_pt(p, along, inward, ou, v - bw * 0.5, y0)
			var s2 := _drain_pt(p, along, inward, ou, v + bw * 0.5, y0)
			var s3 := _drain_pt(p, along, inward, -ou, v + bw * 0.5, y0)
			grate.quad_facing(s0, s1, s2, s3, Vector3.DOWN)
			var t0 := Vector3(s0.x, y1, s0.z)
			var t1 := Vector3(s1.x, y1, s1.z)
			var t2 := Vector3(s2.x, y1, s2.z)
			var t3 := Vector3(s3.x, y1, s3.z)
			grate.quad_facing(t0, t1, t2, t3, Vector3.UP)
			grate.quad_facing(s0, s1, t1, t0, Vector3(-inward.x, 0.0, -inward.y))
			grate.quad_facing(s3, s2, t2, t3, Vector3(inward.x, 0.0, inward.y))

		# Colisão: a boca é rasa o bastante para o jogador andar por cima.
		var csize := Vector2(hl * 2.0, span) if axis == "z" else Vector2(span, hl * 2.0)
		_add_collision_box(p + inward * (span * 0.5), csize, top, 0.0)
		stats["drains"] = int(stats.get("drains", 0)) + 1


## Ponto de uma boca de lobo: `u` ao longo da guia, `v` para dentro da pista.
func _drain_pt(p: Vector2, along: Vector2, inward: Vector2, u: float, v: float,
		y: float) -> Vector3:
	var w := p + along * u + inward * v
	return Vector3(w.x, y, w.y)


## Altura (y) do PANO DE SARJETA na distância `v` do pé da face do meio-fio
## (v=0 no pé, v>0 para dentro da pista). Interpola o trecho de sarjeta do
## perfil `curb_profile()` — os dois primeiros pontos, s∈[-GUTTER_W, -0.02],
## que vão de ROAD_Y (borda da pista) até ROAD_Y-GUTTER_DIP (fundo da calha).
func _gutter_y(v: float) -> float:
	var s := -v   # `v` cresce para dentro da pista; `s` do perfil é o oposto.
	var prof := ScenarioPlan.curb_profile()
	# Pontos do pano de sarjeta: prof[0] (s=-GUTTER_W, y=ROAD_Y) e
	# prof[1] (s=-0.12, y=ROAD_Y-GUTTER_DIP) e prof[2] (s=-0.02, idem).
	var g0: Dictionary = prof[0]
	var g1: Dictionary = prof[1]
	var g2: Dictionary = prof[2]
	var s0 := float(g0["s"])
	var y0 := float(g0["y"])
	# Fundo plano entre prof[1] e prof[2]; rampa entre prof[0] e prof[1].
	if s >= float(g1["s"]):
		return float(g1["y"])
	if s <= s0:
		return y0
	var t := (s - s0) / (float(g1["s"]) - s0)
	return lerpf(y0, float(g1["y"]), clampf(t, 0.0, 1.0))

# ------------------------------------------------ Escoamento da chuva -----

## Constrói (uma vez) a película de água que corre pela sarjeta e a
## atualiza a cada chuva.
##
## Cada trecho de guia recebe uma faixa fina de água sobre o pano de
## sarjeta. O shader `gutter_flow.gdshader` anima estrias que descem até a
## BOCA DE LOBO mais próxima, de modo que o escoamento converge para a
## captação. A intensidade segue `wetness` do sistema de clima: seca com o
## tempo, sem nenhuma simulação hidráulica.
func build_gutter_flow() -> void:
	if gutter_flow_root != null:
		return
	var shader: Shader = load("res://shaders/gutter_flow.gdshader")
	if shader == null:
		return
	gutter_flow_root = Node3D.new()
	gutter_flow_root.name = "GutterFlow"
	gutter_flow_root.visible = false
	root.add_child(gutter_flow_root)
	for run in _gutter_runs:
		var a: Vector2 = run["a"]
		var b: Vector2 = run["b"]
		var outward: Vector2 = run["outward"]
		var drains: Array = run["drains"]
		var along := (b - a)
		var length := along.length()
		if length < 0.5:
			continue
		along = along / length
		# Faixa sobre o pano de sarjeta (dentro da pista, largura GUTTER_W).
		var s_in := -ScenarioPlan.GUTTER_W + 0.04
		var s_out := -0.03
		var y := ScenarioPlan.ROAD_Y + 0.004
		var mesh := ArrayMesh.new()
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		# Ponta em MEIA-ESQUADRIA: os cantos seguem o outward diagonal da seção
		# da guia (`estação + miter*s`), então a película termina sobre a
		# diagonal e não invade a sarjeta da guia vizinha (praça).
		var oa: Vector2 = run.get("miter_a", Vector2.ZERO)
		var ob: Vector2 = run.get("miter_b", Vector2.ZERO)
		if oa == Vector2.ZERO:
			oa = outward
		if ob == Vector2.ZERO:
			ob = outward
		var p00 := a + oa * s_in
		var p10 := b + ob * s_in
		var p11 := b + ob * s_out
		var p01 := a + oa * s_out
		verts.append(Vector3(p00.x, y, p00.y))
		verts.append(Vector3(p10.x, y, p10.y))
		verts.append(Vector3(p11.x, y, p11.y))
		verts.append(Vector3(p01.x, y, p01.y))
		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 1.0))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		var mat := ShaderMaterial.new()
		mat.shader = shader
		# A boca de lobo mais próxima do MEIO do trecho define a convergência.
		var mid_t := length * 0.5
		if not drains.is_empty():
			var best := float(drains[0])
			for dt in drains:
				if absf(float(dt) - mid_t) < absf(best - mid_t):
					best = float(dt)
			mid_t = best
		var drain_world := a + along * mid_t
		# Fluxo aponta do início do trecho para a captação.
		var flow := (drain_world - (a + along * (mid_t * 0.5)))
		if flow.length_squared() < 1e-6:
			flow = along
		flow = flow.normalized()
		mat.set_shader_parameter("flow_dir", flow)
		mat.set_shader_parameter("drain_pos", drain_world)
		mat.set_shader_parameter("run_length", length)
		mat.set_shader_parameter("wetness", 0.0)

		var mi := MeshInstance3D.new()
		mi.name = "M_gutter_flow_%d" % gutter_flow_root.get_child_count()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Fora da camada de chão: a água deve RECEBER a luz dos postes.
		mi.layers = 1
		gutter_flow_root.add_child(mi)


## Atualiza a intensidade do escoamento a partir da molhagem atual (0..1).
func update_gutter_flow(wet: float) -> void:
	if gutter_flow_root == null:
		build_gutter_flow()
	if gutter_flow_root == null:
		return
	var on := wet > 0.02
	gutter_flow_root.visible = on
	if not on:
		return
	for c in gutter_flow_root.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		var mat := mi.material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("wetness", wet)


# ------------------------------------------------------------- Casas ------

func _build_houses() -> void:
	var lots := ScenarioPlan.lot_layout()
	for lot in lots:
		var frame := ScenarioPlan.house_frame(lot)
		var idx := int(lot["index"])
		_rng.seed = 20261202 + idx * 7919
		if String(lot["kind"]) == "building":
			_build_small_building(frame, idx)
			stats["buildings"] += 1
		else:
			_build_house(frame, idx)
			stats["houses"] += 1


## Casa independente estilo subúrbio norte-americano (fachada aberta, gramado).
func _build_house(frame: Dictionary, idx: int) -> void:
	var tint_i := idx % _facade_keys.size()
	var body := _m(_facade_keys[tint_i])
	var roof_key := "roof_tile" if _rng.randf() < 0.62 else "roof_dark"
	var roof_mat := kit.roof_tile if roof_key == "roof_tile" else kit.roof_dark
	var roof := _m(roof_key, roof_mat)
	var trim := _m("trim", kit.concrete)
	var door := _m("door", kit.door)
	var garage := _m("garage", kit.garage)
	var glass := _m("glass", kit.glass)
	# Metais de fachada (guarda-corpo, rufos, calhas) — geometria real.
	var metal := _m("metal_dark", kit.metal_dark)

	var w := float(frame["width"])
	var d := float(frame["depth"])
	var stories := 1 if _rng.randf() < 0.62 else 2
	var floor_h := _rng.randf_range(2.8, 3.2)
	var h := floor_h * float(stories)
	var base := 0.12
	var yaw := float(frame["yaw"])
	var center := frame["center"] as Vector3
	# Altura do relevo sob a casa (plataforma plana). A casa é erguida nessa
	# altura; a fundação desce até y=0 para cobrir o desnível.
	var pad_h := terrain.height_at(Vector2(center.x, center.z)) if terrain != null else 0.0

	# Cada material tem seu próprio acumulador (e sua própria pilha de
	# transformação). A casa é autorada em espaço local, então TODOS os
	# acumuladores usados aqui precisam receber a mesma transformação do lote.
	var parts: Array[ScenarioMesh] = [body, roof, trim, door, garage, glass, metal]
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(center.x, pad_h, center.z))
	for m in parts:
		m.push_transform(xf)

	# Fundação: do solo (y=0) até a base da casa (pad_h + 0.12). Como o terreno
	# sob a casa é uma plataforma plana em `pad_h`, a fundação fica enterrada
	# exceto no topo — e cobre qualquer desnível nas bordas.
	trim.box_on_ground(Vector2.ZERO, Vector3(w + 0.3, pad_h + 0.12, d + 0.3), -pad_h)
	# Corpo principal (o shader de fachada desenha janelas por matemática).
	body.box(Vector3(0, base + h * 0.5, 0), Vector3(w, h, d))

	# Telhado: duas águas ou quatro águas.
	var roof_h := _rng.randf_range(1.3, 2.1)
	var roof_center := Vector3(0, base + h, 0)
	if _rng.randf() < 0.55:
		roof.gable_roof(roof_center, Vector3(w, roof_h, d), 0.4)
	else:
		roof.hip_roof(roof_center, Vector3(w, roof_h, d), 0.4)

	# Porta de entrada (frente = -Z local), deslocada para um lado.
	var door_x := (-w * 0.5 + 1.2) if _rng.randf() < 0.5 else (w * 0.5 - 1.2)
	door.box(Vector3(door_x, base + 1.05, -d * 0.5 - 0.03), Vector3(0.95, 2.1, 0.1))
	# Batente/moldura da porta em relevo (duas ombreiras + padieira).
	var df_z := -d * 0.5 - 0.09
	trim.box(Vector3(door_x - 0.56, base + 1.05, df_z), Vector3(0.12, 2.24, 0.16))
	trim.box(Vector3(door_x + 0.56, base + 1.05, df_z), Vector3(0.12, 2.24, 0.16))
	trim.box(Vector3(door_x, base + 2.22, df_z), Vector3(1.24, 0.14, 0.16))
	# Soleira / degrau da porta.
	trim.box(Vector3(door_x, 0.09, -d * 0.5 - 0.35), Vector3(1.4, 0.18, 0.7))

	# --- GEOMETRIA AGRESSIVA DE FACHADA (profundidade real) ------------------
	# 1) Rodapé/socado na base de toda a fachada (mais escuro e saliente).
	trim.box(Vector3(0, base + 0.18, -d * 0.5 - 0.05), Vector3(w + 0.06, 0.36, 0.12))
	# 2) Cornija (beirada saliente no topo da parede, sob o telhado).
	trim.box(Vector3(0, base + h - 0.10, -d * 0.5 - 0.12), Vector3(w + 0.34, 0.20, 0.30))
	trim.box(Vector3(0, base + h - 0.10, d * 0.5 + 0.12), Vector3(w + 0.34, 0.20, 0.30))
	trim.box(Vector3(-w * 0.5 - 0.12, base + h - 0.10, 0), Vector3(0.30, 0.20, d + 0.34))
	trim.box(Vector3(w * 0.5 + 0.12, base + h - 0.10, 0), Vector3(0.30, 0.20, d + 0.34))
	# 3) Faixa/laje entre pavimentos (casa de 2 andares).
	if stories == 2:
		for sz in [-1.0, 1.0]:
			trim.box(Vector3(0, base + floor_h, float(sz) * (d * 0.5 + 0.06)),
				Vector3(w + 0.20, 0.14, 0.12))
		for sx in [-1.0, 1.0]:
			trim.box(Vector3(float(sx) * (w * 0.5 + 0.06), base + floor_h, 0),
				Vector3(0.12, 0.14, d + 0.20))
	# 4) Pilastras de canto (colunas salientes que emolduram a fachada).
	for sx in [-1.0, 1.0]:
		trim.box(Vector3(float(sx) * (w * 0.5 - 0.10), base + h * 0.5,
			-d * 0.5 - 0.10), Vector3(0.26, h - 0.30, 0.20))
	# 5) Calha/rufo vertical (cano de águas pluviais) num canto frontal.
	var pipe_x := (w * 0.5 - 0.22) if door_x < 0.0 else (-w * 0.5 + 0.22)
	metal.cylinder(Vector3(pipe_x, base + h * 0.5, -d * 0.5 - 0.11), 0.055, h - 0.3, 6)
	# 6) NOTA: as janelas continuam sendo desenhadas pelo SHADER (grade contínua
	#    em espaço de mundo). Não adicionamos molduras geométricas por janela
	#    aqui porque elas desalinhariam da grade do shader (que é world-space e
	#    contínua nas 4 faces) e gerariam "janelas duplas". A profundidade real
	#    vem do soco, cornija, faixas de pavimento, pilastras, batentes, calhas
	#    e guarda-corpo abaixo — todos estruturais e independentes da grade.
	# 7) Sacada com GUARDA-CORPO de metal (casa de 2 andares).
	if stories == 2:
		var bx := (w * 0.5 - 1.35) if door_x < 0.0 else (-w * 0.5 + 1.35)
		var by := base + floor_h + 0.05
		trim.box(Vector3(bx, by, -d * 0.5 - 0.55), Vector3(1.8, 0.12, 1.0))
		# Guarda-corpo: duas travessas + montantes verticais.
		var rail_z := -d * 0.5 - 1.02
		metal.box(Vector3(bx, by + 0.95, rail_z), Vector3(1.8, 0.06, 0.06))
		metal.box(Vector3(bx, by + 0.55, rail_z), Vector3(1.8, 0.04, 0.04))
		for i in 9:
			var rx := bx - 0.8 + 0.2 * float(i)
			metal.box(Vector3(rx, by + 0.5, rail_z), Vector3(0.03, 1.0, 0.03))
		# Laterais do guarda-corpo.
		for sx3 in [-1.0, 1.0]:
			metal.box(Vector3(bx + float(sx3) * 0.9, by + 0.55,
				-d * 0.5 - 0.55), Vector3(0.04, 1.0, 0.9))

	# Garagem (algumas casas) com porta de garagem. O sorteio é o MESMO de
	# antes (um randf), só guardado numa variável para registrar a entrada.
	var has_garage := _rng.randf() < 0.55
	var garage_x := (w * 0.5 - 1.8) if door_x < 0.0 else (-w * 0.5 + 1.8)
	# Entradas da casa (improve-urban-trees, D6): a árvore do quintal usa isto
	# para não ficar na frente da porta, da garagem ou da rampa.
	_lot_entrances[idx] = {
		"center": Vector2(center.x, center.z),
		"yaw": yaw,
		"width": w,
		"depth": d,
		"door_x": door_x,
		"has_garage": has_garage,
		"garage_x": garage_x,
	}
	if has_garage:
		var gx := garage_x
		garage.box(Vector3(gx, base + 1.15, -d * 0.5 - 0.04), Vector3(2.7, 2.3, 0.1))
		# Moldura da garagem (ombreiras salientes).
		trim.box(Vector3(gx - 1.42, base + 1.15, -d * 0.5 - 0.10), Vector3(0.12, 2.4, 0.18))
		trim.box(Vector3(gx + 1.42, base + 1.15, -d * 0.5 - 0.10), Vector3(0.12, 2.4, 0.18))
		trim.box(Vector3(gx, base + 2.33, -d * 0.5 - 0.10), Vector3(2.96, 0.14, 0.18))
		# Caminho de entrada da garagem até a calçada: RAMPA que acompanha o
		# relevo (da altura da casa `pad_h` até o topo da calçada). Construído em
		# espaço de MUNDO para não depender da pilha de transformação.
		var b := Basis(Vector3.UP, yaw)
		var cw := Vector3(center.x, pad_h, center.z)
		var near_z := -d * 0.5 - 0.02
		var far_z := -d * 0.5 - ScenarioPlan.FRONT_YARD
		var path_m := _m("path", kit.concrete)
		# A borda de RUA da rampa tem de assentar EXATAMENTE no topo da
		# calçada (CURB_H). Antes usava +0.16, que fica 10 mm ACIMA do topo
		# (CURB_H = 0.15) — um limiar visível na junta concreto↔rampa.
		var a0 := cw + b * Vector3(gx - 1.3, 0.02, near_z)
		var b0 := cw + b * Vector3(gx + 1.3, 0.02, near_z)
		var c0 := cw + b * Vector3(gx + 1.3, -pad_h + ScenarioPlan.CURB_H, far_z)
		var d0 := cw + b * Vector3(gx - 1.3, -pad_h + ScenarioPlan.CURB_H, far_z)
		path_m.quad(d0, c0, b0, a0)

	body.pop_transform()
	roof.pop_transform()
	trim.pop_transform()
	door.pop_transform()
	garage.pop_transform()
	glass.pop_transform()
	metal.pop_transform()
	# Colisão do corpo da casa (caixa girada). O jogador não atravessa paredes.
	# Topo em `pad_h + base + h` (altura real da casa sobre a plataforma).
	_add_collision_rot(Vector2(center.x, center.z), Vector2(w, d), yaw,
		pad_h + base + h, 0.0)
	# Oclusor (occlusion culling): a casa bloqueia a visão do que está atrás.
	_add_box_occluder(Vector2(center.x, center.z), Vector2(w, d), yaw,
		pad_h + base, pad_h + base + h)


## Pequeno edifício residencial (20% da composição) — 3 pavimentos, mais alto.
func _build_small_building(frame: Dictionary, idx: int) -> void:
	var tint_i := idx % _facade_keys.size()
	var body := _m(_facade_keys[tint_i])
	var trim := _m("trim", kit.concrete)
	var glass := _m("glass", kit.glass)
	var roof := _m("roof_dark", kit.roof_dark)
	var metal := _m("metal_dark", kit.metal_dark)

	var w := float(frame["width"]) * 0.92
	var d := float(frame["depth"]) * 0.92
	var stories := 3
	var h := 3.1 * float(stories)
	var base := 0.12
	var yaw := float(frame["yaw"])
	var center := frame["center"] as Vector3
	var pad_h := terrain.height_at(Vector2(center.x, center.z)) if terrain != null else 0.0

	var parts: Array[ScenarioMesh] = [body, trim, glass, roof, metal]
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(center.x, pad_h, center.z))
	for m in parts:
		m.push_transform(xf)
	trim.box_on_ground(Vector2.ZERO, Vector3(w + 0.4, pad_h + 0.14, d + 0.4), -pad_h)
	body.box(Vector3(0, base + h * 0.5, 0), Vector3(w, h, d))
	# Platibanda (borda no topo) em vez de telhado inclinado.
	roof.box(Vector3(0, base + h + 0.18, 0), Vector3(w + 0.3, 0.36, d + 0.3))
	# Cornija saliente sob a platibanda (todas as faces).
	trim.box(Vector3(0, base + h - 0.06, -d * 0.5 - 0.14), Vector3(w + 0.34, 0.22, 0.34))
	trim.box(Vector3(0, base + h - 0.06, d * 0.5 + 0.14), Vector3(w + 0.34, 0.22, 0.34))
	trim.box(Vector3(-w * 0.5 - 0.14, base + h - 0.06, 0), Vector3(0.34, 0.22, d + 0.34))
	trim.box(Vector3(w * 0.5 + 0.14, base + h - 0.06, 0), Vector3(0.34, 0.22, d + 0.34))
	# Faixas entre pavimentos (todas as faces) — leitura clara de 3 andares.
	for fl in range(1, stories):
		var fy := base + 3.1 * float(fl)
		for sz in [-1.0, 1.0]:
			trim.box(Vector3(0, fy, float(sz) * (d * 0.5 + 0.07)), Vector3(w + 0.22, 0.16, 0.14))
		for sx in [-1.0, 1.0]:
			trim.box(Vector3(float(sx) * (w * 0.5 + 0.07), fy, 0), Vector3(0.14, 0.16, d + 0.22))
	# Pilastras de canto (fachada frontal).
	for sx in [-1.0, 1.0]:
		trim.box(Vector3(float(sx) * (w * 0.5 - 0.12), base + h * 0.5,
			-d * 0.5 - 0.12), Vector3(0.30, h - 0.24, 0.24))
	# Entrada com dossel (marquise) sustentado por dois montantes.
	trim.box(Vector3(0, base + 2.5, -d * 0.5 - 0.9), Vector3(2.4, 0.16, 1.8))
	metal.box(Vector3(-1.05, base + 1.25, -d * 0.5 - 1.7), Vector3(0.08, 2.5, 0.08))
	metal.box(Vector3(1.05, base + 1.25, -d * 0.5 - 1.7), Vector3(0.08, 2.5, 0.08))
	glass.box(Vector3(0, base + 1.2, -d * 0.5 - 0.04), Vector3(1.6, 2.2, 0.08))
	# Vitrine/entrada emoldurada.
	trim.box(Vector3(-0.9, base + 1.2, -d * 0.5 - 0.10), Vector3(0.12, 2.4, 0.16))
	trim.box(Vector3(0.9, base + 1.2, -d * 0.5 - 0.10), Vector3(0.12, 2.4, 0.16))
	trim.box(Vector3(0, base + 2.34, -d * 0.5 - 0.10), Vector3(1.92, 0.14, 0.16))
	# NOTA: janelas pintadas pelo shader (grade world-space); sem molduras
	# geométricas por janela para não desalinhar da grade.
	for m in parts:
		m.pop_transform()
	_add_collision_rot(Vector2(center.x, center.z), Vector2(w, d), yaw,
		pad_h + base + h + 0.36, 0.0)
	_add_box_occluder(Vector2(center.x, center.z), Vector2(w, d), yaw,
		pad_h + base, pad_h + base + h + 0.36)


# --------------------------------------------------------- Vegetação ------
#
# Árvores urbanas (change `improve-urban-trees`). A geometria vem de
# `TreeGenerator`; aqui ficam o POSICIONAMENTO (D6), a colisão do tronco (D5),
# a montagem nas 5 malhas fixas (D3) e o vento repassado aos materiais (D4).

## Nível de detalhe da vegetação (0 = econômico/equilibrado, 1 = alto).
## Definido pelo preset gráfico ANTES do build (ver `ScenarioWorld`); pode ser
## alterado em runtime via `set_tree_detail()` (reconstrói só a vegetação, com
## as mesmas árvores nos mesmos lugares).
var tree_detail: int = 1

## Árvores posicionadas (determinísticas). Cada uma tem: pos, ground_y,
## context ("median", "plaza", "yard", "park"), species, height,
## crown_nominal, crown_radius (já ajustado ao entorno), clear (folha mais
## baixa acima da base), seed, yaw, phase (0..1), shade (0..2: tom verde das
## folhas e frondes; as flores vão sempre para a malha 3) e lot (índice do
## lote, só nos quintais; senão -1).
var _tree_specs: Array[Dictionary] = []
## Nó que agrupa as malhas da vegetação (recriado ao trocar o detalhe).
var _vegetation_root: Node3D
## Entradas das casas, gravadas em `_build_house`: índice do lote →
## {center, yaw, width, depth, door_x, has_garage, garage_x}.
var _lot_entrances: Dictionary = {}
## Pontos de mobiliário que a copa não pode tocar: {"pos": Vector3, "pad": float}.
var _furniture_points: Array[Dictionary] = []
## Vento atual das árvores (0..1), repassado aos materiais.
var _tree_wind: float = 0.12

## Copa a pelo menos isto (m) de qualquer edificação.
const TREE_CROWN_MARGIN := 0.45
## Distância mínima do tronco ao centro de um poste de luz ou de semáforo.
const TREE_CLEARANCE_POST := 1.6
## Copa a pelo menos isto de luminárias e de cabeças e braços de semáforo.
const TREE_FURNITURE_CLEAR := 0.5
## Copa a pelo menos isto do bordo da pista.
const TREE_CARRIAGE_CLEAR := 0.2
## Tronco da árvore do quintal a pelo menos isto (além do raio) dos corredores
## da porta e da garagem.
const TREE_ENTRANCE_CLEAR := 1.0
## Meia largura dos corredores de entrada: degrau da porta (1,4 m) e rampa da
## garagem (2,6 m).
const DOOR_CORRIDOR_HALF := 0.7
const GARAGE_CORRIDOR_HALF := 1.3
## Troncos vizinhos a pelo menos esta fração da soma dos raios das copas.
const TREE_SPACING := 0.7
## Quando o entorno pede copa menor, ela encolhe até esta fração do nominal;
## abaixo disso a árvore é descartada (não é deslocada para outro lugar).
const TREE_MIN_CROWN_FRACTION := 0.8
## Altura da colisão do tronco acima da base (spec: ≥ 2,5 m).
const TREE_COLLISION_H := 2.6
## Mínimo de árvores de cada florada (rosa e amarela).
const TREE_MIN_BLOOM := 2


func _build_vegetation() -> void:
	_tree_specs.clear()
	_rng.seed = 77113
	_furniture_points = _collect_furniture_points()

	# Ordem de prioridade: canteiro, praças, quintais e, por último, parques
	# (que se acomodam ao que já existe).
	# Canteiro: jerivás e árvores verdes alternados.
	var mi := 0
	for p in ScenarioPlan.median_tree_positions():
		var sp := TreeGenerator.PALM_TALL if mi % 2 == 0 else TreeGenerator.ROUNDED
		_fit_tree(_new_tree("median", p, ScenarioPlan.CURB_H, sp), INF)
		mi += 1
	for p in ScenarioPlan.plaza_tree_positions():
		_fit_tree(_new_tree("plaza", p, ScenarioPlan.CURB_H), INF)
	for lot in ScenarioPlan.lot_layout():
		if String(lot["kind"]) == "house":
			_yard_tree(lot)
	for pr in ScenarioPlan.park_rects():
		for i in 6:
			var p := Vector2(
				_rng.randf_range(pr.position.x + 3.0, pr.end.x - 3.0),
				_rng.randf_range(pr.position.y + 3.0, pr.end.y - 3.0))
			var gy := terrain.height_at(p) if terrain != null else 0.0
			_fit_tree(_new_tree("park", p, gy), INF)

	# Floradas: se o sorteio deixou menos de duas árvores rosa ou amarelas,
	# árvores verdes de quintal ou parque viram a florada que falta (a copa já
	# ajustada ao entorno não muda).
	for want in [TreeGenerator.PINK, TreeGenerator.YELLOW]:
		var count := 0
		for t in _tree_specs:
			if String(t["species"]) == want:
				count += 1
		for t in _tree_specs:
			if count >= TREE_MIN_BLOOM:
				break
			if String(t["species"]) == TreeGenerator.ROUNDED and String(t["context"]) != "median":
				t["species"] = want
				count += 1

	# Fase do vento (D4): cada árvore pega, entre 16 fases, a mais distante das
	# fases das vizinhas já definidas (até 15 m). Assim árvores lado a lado
	# nunca balançam em sincronia, o que um sorteio puro não garante.
	for i in _tree_specs.size():
		var ti := _tree_specs[i]
		var best_ph := 0.0
		var best_gap := -1.0
		for k in 16:
			var ph := (float(k) + 0.5) / 16.0
			var gap := 1.0
			for j in i:
				var tj := _tree_specs[j]
				if (ti["pos"] as Vector2).distance_to(tj["pos"] as Vector2) < 15.0:
					var dph := absf(ph - float(tj["phase"]))
					gap = minf(gap, minf(dph, 1.0 - dph))
			if gap > best_gap + 0.0001:
				best_gap = gap
				best_ph = ph
		ti["phase"] = best_ph

	# Colisão do tronco (D5): caixa do diâmetro da base, do chão até 2,6 m.
	for t in _tree_specs:
		var side := maxf(0.30, 2.0 * TreeGenerator.base_radius(String(t["species"]),
			float(t["height"])))
		var gy2 := float(t["ground_y"])
		_add_collision_box(t["pos"], Vector2(side, side), gy2 + TREE_COLLISION_H, gy2)

	_commit_vegetation()


## Sorteia espécie, porte e variação de uma árvore no contexto dado (D2).
## `forced` fixa a espécie (canteiro alternado).
func _new_tree(context: String, p: Vector2, ground_y: float, forced: String = "") -> Dictionary:
	var species := TreeGenerator.ROUNDED
	var roll := _rng.randf()
	var hroll := _rng.randf()
	match context:
		"median":
			species = forced
		"plaza":
			species = TreeGenerator.PALM_TALL
		"yard":
			if roll < 0.45:
				species = TreeGenerator.ROUNDED
			elif roll < 0.72:
				species = TreeGenerator.PINK
			else:
				species = TreeGenerator.YELLOW
		_:
			if roll < 0.30:
				species = TreeGenerator.ROUNDED
			elif roll < 0.50:
				species = TreeGenerator.PINK
			elif roll < 0.70:
				species = TreeGenerator.YELLOW
			elif roll < 0.88:
				species = TreeGenerator.PALM_SHORT
			else:
				species = TreeGenerator.PALM_TALL
	var h := 0.0
	if species == TreeGenerator.PALM_SHORT:
		h = lerpf(5.5, 6.5, hroll)
	elif species == TreeGenerator.PALM_TALL:
		h = lerpf(8.5, 10.0, hroll) if context == "median" else lerpf(9.0, 12.0, hroll)
	elif context == "median":
		h = lerpf(7.0, 9.0, hroll)
	elif context == "yard":
		h = lerpf(5.6, 7.0, hroll)
	else:
		h = lerpf(8.0, 12.0, hroll)
	var nominal := float(TreeGenerator.shape(species)["radius"]) * h \
		* _rng.randf_range(0.92, 1.08)
	if context == "yard":
		# O quintal só tem ~2,4 m entre a árvore e o limite da copa (fachada e
		# calçada): uma copa nominal maior seria sempre cortada abaixo de 80% e o
		# lote ficaria sem árvore.
		nominal = minf(nominal, 2.75)
	if context == "median" or context == "plaza":
		# Canteiro de 6 m e praças (a 2,4 m do fim do asfalto): copa estreita e
		# alta, que não alcança a pista.
		nominal = _rng.randf_range(2.3, 2.6)
	return {
		"pos": p,
		"ground_y": ground_y,
		"context": context,
		"species": species,
		"height": h,
		"crown_nominal": nominal,
		"crown_radius": nominal,
		"clear": TreeGenerator.nominal_clear(species, h),
		"seed": _rng.randi(),
		"yaw": _rng.randf_range(0.0, TAU),
		"phase": _rng.randf(),
		"shade": _rng.randi_range(0, 2),
		"lot": -1,
	}


## Árvore do quintal (D6): no máximo uma por lote, perto da calçada, fora dos
## corredores da porta e da garagem; se não couber, o lote fica sem árvore.
func _yard_tree(lot: Dictionary) -> void:
	var idx := int(lot["index"])
	var t := _new_tree("yard", Vector2.ZERO, 0.0)
	var from_walk := _rng.randf_range(1.0, 1.3)
	var jitter := _rng.randf_range(-0.25, 0.25)
	if not _lot_entrances.has(idx):
		return
	var e: Dictionary = _lot_entrances[idx]
	var rt := TreeGenerator.base_radius(String(t["species"]), float(t["height"]))
	var w := float(e["width"])
	var d := float(e["depth"])
	var half_lot := (w + 1.6) * 0.5
	var free: Array[Vector2] = [Vector2(-half_lot + 0.8, half_lot - 0.8)]
	for c in lot_entrance_corridors(idx):
		var grow := TREE_ENTRANCE_CLEAR + rt
		free = _subtract_interval(free, float(c["x0"]) - grow, float(c["x1"]) + grow)
	var best := Vector2.ZERO
	var best_w := -1.0
	for iv in free:
		if iv.y - iv.x > best_w:
			best_w = iv.y - iv.x
			best = iv
	if best_w < 0.0:
		return
	var lx := (best.x + best.y) * 0.5 + jitter * best_w
	var lz := -d * 0.5 - ScenarioPlan.FRONT_YARD + from_walk
	var p := lot_local_to_world(idx, Vector2(lx, lz))
	t["pos"] = p
	t["ground_y"] = terrain.height_at(p) if terrain != null else 0.0
	t["lot"] = idx
	# A copa não pode chegar à fachada da própria casa.
	_fit_tree(t, ScenarioPlan.FRONT_YARD - from_walk - TREE_CROWN_MARGIN)


## Corredores de entrada do lote em coordenadas LOCAIS da casa (frente em -Z):
## [{kind, x0, x1, z0, z1}], da fachada até a borda da calçada.
func lot_entrance_corridors(idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _lot_entrances.has(idx):
		return out
	var e: Dictionary = _lot_entrances[idx]
	var d := float(e["depth"])
	var z_facade := -d * 0.5
	var z_walk := -d * 0.5 - ScenarioPlan.FRONT_YARD
	var dx := float(e["door_x"])
	out.append({"kind": "door", "x0": dx - DOOR_CORRIDOR_HALF, "x1": dx + DOOR_CORRIDOR_HALF,
		"z0": z_walk, "z1": z_facade})
	if bool(e["has_garage"]):
		var gx := float(e["garage_x"])
		out.append({"kind": "garage", "x0": gx - GARAGE_CORRIDOR_HALF,
			"x1": gx + GARAGE_CORRIDOR_HALF, "z0": z_walk, "z1": z_facade})
	return out


## Ponto local da casa do lote `idx` → mundo (XZ).
func lot_local_to_world(idx: int, local: Vector2) -> Vector2:
	var e: Dictionary = _lot_entrances[idx]
	var v := Basis(Vector3.UP, float(e["yaw"])) * Vector3(local.x, 0.0, local.y)
	var c: Vector2 = e["center"]
	return Vector2(c.x + v.x, c.y + v.z)


## Mundo (XZ) → ponto local da casa do lote `idx`.
func lot_world_to_local(idx: int, world: Vector2) -> Vector2:
	var e: Dictionary = _lot_entrances[idx]
	var c: Vector2 = e["center"]
	var v := Basis(Vector3.UP, float(e["yaw"])).inverse() \
		* Vector3(world.x - c.x, 0.0, world.y - c.y)
	return Vector2(v.x, v.z)


static func _subtract_interval(ivs: Array[Vector2], a: float, b: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for iv in ivs:
		if b <= iv.x or a >= iv.y:
			out.append(iv)
			continue
		if a > iv.x:
			out.append(Vector2(iv.x, a))
		if b < iv.y:
			out.append(Vector2(b, iv.y))
	return out


## Aceita a árvore se ela couber; encolhe a copa até 80% do nominal para
## respeitar o entorno e descarta se nem assim couber.
func _fit_tree(t: Dictionary, cap: float) -> bool:
	var p: Vector2 = t["pos"]
	var h := float(t["height"])
	var gy := float(t["ground_y"])
	# Tronco a ≥ 1,2 m do paredão do perímetro (as palmeiras das praças ficam
	# a 1,6 m dele; a copa pode passar por cima do muro).
	if absf(p.x) > ScenarioPlan.HALF - 1.2 or absf(p.y) > ScenarioPlan.HALF - 1.2:
		return false
	if _is_paved(p) or _near_urban_furniture(p):
		return false
	var species := String(t["species"])
	# A palmeira baixa tem frondes abaixo de 2,4 m: só onde a copa não alcança
	# nenhuma superfície de passeio (na prática, dentro dos parques).
	if species == TreeGenerator.PALM_SHORT \
			and _paved_distance(p) < float(t["crown_nominal"]) + 0.3:
		return false
	var rt := TreeGenerator.base_radius(species, h)
	var bdist := _building_distance(p)
	if bdist < rt + 0.3:
		return false
	var r := minf(float(t["crown_nominal"]), cap)
	r = minf(r, _carriage_distance(p) - TREE_CARRIAGE_CLEAR)
	r = minf(r, bdist - TREE_CROWN_MARGIN)
	r = minf(r, _furniture_crown_limit(p, gy + float(t["clear"]) - 0.5, gy + h + 0.6))
	for o in _tree_specs:
		var od := p.distance_to(o["pos"] as Vector2)
		if od < rt + TreeGenerator.base_radius(String(o["species"]), float(o["height"])) + 0.8:
			return false
		r = minf(r, od / TREE_SPACING - float(o["crown_radius"]))
	if r < float(t["crown_nominal"]) * TREE_MIN_CROWN_FRACTION:
		return false
	t["crown_radius"] = r
	_tree_specs.append(t)
	return true


## Distância (XZ) aproximada do ponto à superfície de passeio mais próxima:
## varre um anel de pontos e testa `_is_paved`.
func _paved_distance(p: Vector2) -> float:
	if _is_paved(p):
		return 0.0
	for ring in range(1, 13):
		var rr := float(ring) * 0.5
		for k in 16:
			var a := TAU * float(k) / 16.0
			if _is_paved(p + Vector2(cos(a), sin(a)) * rr):
				return rr
	return INF


## Distância (XZ) do ponto à pista mais próxima (avenida e rua).
func _carriage_distance(p: Vector2) -> float:
	var rects: Array[Rect2] = [
		Rect2(-ScenarioPlan.HALF, ScenarioPlan.AVE_CARRIAGE_INNER,
			ScenarioPlan.SIZE, ScenarioPlan.AVE_CARRIAGE_W),
		Rect2(-ScenarioPlan.HALF, -ScenarioPlan.AVE_CARRIAGE_OUTER,
			ScenarioPlan.SIZE, ScenarioPlan.AVE_CARRIAGE_W),
		Rect2(-ScenarioPlan.STREET_ASPHALT_HALF, -ScenarioPlan.STREET_ASPHALT_END,
			ScenarioPlan.STREET_ASPHALT_W, ScenarioPlan.STREET_ASPHALT_END * 2.0),
	]
	var best := INF
	for rc in rects:
		var dx := maxf(maxf(rc.position.x - p.x, 0.0), p.x - rc.end.x)
		var dz := maxf(maxf(rc.position.y - p.y, 0.0), p.y - rc.end.y)
		best = minf(best, Vector2(dx, dz).length())
	return best


## Distância (XZ) do ponto à edificação mais próxima (0 se estiver dentro).
## Usa o retângulo inteiro do lote construído (mais largo que o corpo dos
## prédios pequenos), então é conservadora.
func _building_distance(p: Vector2) -> float:
	var best := INF
	for lot in ScenarioPlan.lot_layout():
		var frame := ScenarioPlan.house_frame(lot)
		var c := frame["center"] as Vector3
		var yaw := float(frame["yaw"])
		var w := float(frame["width"])
		var d := float(frame["depth"])
		var rel := p - Vector2(c.x, c.z)
		var ca := cos(-yaw)
		var sa := sin(-yaw)
		var lx := rel.x * ca - rel.y * sa
		var lz := rel.x * sa + rel.y * ca
		var dx := maxf(absf(lx) - w * 0.5, 0.0)
		var dz := maxf(absf(lz) - d * 0.5, 0.0)
		best = minf(best, Vector2(dx, dz).length())
	return best


## A posição do tronco (com raio de copa `radius`) intersecta alguma edificação?
func _overlaps_building(p: Vector2, radius: float) -> bool:
	return _building_distance(p) < radius


## Perto de um poste de iluminação ou de semáforo (evita árvore atravessando
## o mastro).
func _near_urban_furniture(p: Vector2) -> bool:
	for spec in ScenarioPlan.lamp_specs():
		if p.distance_to(spec["pos"] as Vector2) < TREE_CLEARANCE_POST:
			return true
	for spec in ScenarioPlan.signal_specs():
		if p.distance_to(spec["pole"] as Vector2) < TREE_CLEARANCE_POST:
			return true
	return false


## Pontos de luminárias, braços e postes de luz e de cabeças, braços e postes
## de semáforo. `pad` é o meio-tamanho da peça em torno do ponto.
func _collect_furniture_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		var dir: Vector2 = (spec["dir"] as Vector2).normalized()
		var gy := ScenarioPlan.ground_y(p)
		var lum := p + dir * 2.62
		out.append({"pos": Vector3(lum.x, gy + 7.30, lum.y), "pad": 0.35, "kind": "luminaire"})
		for k in [0.3, 0.9, 1.5, 2.1]:
			var a := p + dir * float(k)
			out.append({"pos": Vector3(a.x, gy + 7.25, a.y), "pad": 0.08, "kind": "lamp_arm"})
		for y in [2.5, 3.5, 4.5, 5.5, 6.5]:
			out.append({"pos": Vector3(p.x, gy + float(y), p.y), "pad": 0.12, "kind": "lamp_pole"})
	for spec in ScenarioPlan.signal_specs():
		var xf := TrafficSignalJunction.head_transform(spec, ScenarioPlan.ROAD_Y)
		var o := xf.origin
		var v := int(spec["variant"])
		for y in [o.y + TrafficSignalGeometry.housing_bottom(v), o.y,
				o.y + TrafficSignalGeometry.HOUSING_TOP]:
			out.append({"pos": Vector3(o.x, float(y), o.z), "pad": 0.45, "kind": "signal_head"})
		var pole: Vector2 = spec["pole"]
		var arm_y := o.y + TrafficSignalGeometry.ARM_Y
		for k in 6:
			var a2 := pole.lerp(Vector2(o.x, o.z), float(k) / 5.0)
			out.append({"pos": Vector3(a2.x, arm_y, a2.y), "pad": 0.1, "kind": "signal_arm"})
		var gy2 := float(spec["ground_y"])
		for y in [2.5, 3.5, 4.5, 5.5]:
			out.append({"pos": Vector3(pole.x, gy2 + float(y), pole.y), "pad": 0.12,
				"kind": "signal_pole"})
	return out


## Maior raio de copa que mantém a copa (entre `y_lo` e `y_hi`) a
## `TREE_FURNITURE_CLEAR` do mobiliário.
func _furniture_crown_limit(p: Vector2, y_lo: float, y_hi: float) -> float:
	var r := INF
	for fp in _furniture_points:
		var q: Vector3 = fp["pos"]
		if q.y < y_lo or q.y > y_hi:
			continue
		var d := Vector2(q.x - p.x, q.z - p.y).length()
		r = minf(r, d - TREE_FURNITURE_CLEAR - float(fp["pad"]))
	return r


## Ponto sobre superfície pavimentada (pista, ciclovia, passarela, calçada)?
##
## Árvores só podem ficar em GRAMA: canteiro (faixas de grama), praças, quintais.
## A checagem é explícita por faixa, porque a avenida tem pista, ciclovia e
## calçada central dentro do mesmo intervalo de Z.
func _is_paved(p: Vector2) -> bool:
	var ax := absf(p.x)
	var az := absf(p.y)
	# --- Rua residencial (eixo Z), só até o fim do asfalto (praça depois) ---
	if az < ScenarioPlan.STREET_ASPHALT_END:
		if ax <= ScenarioPlan.STREET_HALF:   # pista + calçadas
			return true
	# --- Avenida (eixo X) ---
	# Pista de rolamento (duas faixas por sentido).
	if az >= ScenarioPlan.AVE_CARRIAGE_INNER and az <= ScenarioPlan.AVE_CARRIAGE_OUTER:
		return true
	# Ciclovias.
	if az >= ScenarioPlan.AVE_BIKE_INNER and az <= ScenarioPlan.AVE_BIKE_OUTER:
		return true
	# Calçada central do canteiro (passarela de pedestres).
	if az <= ScenarioPlan.AVE_WALK_W * 0.5 and ax >= ScenarioPlan.median_end_x():
		return true
	# Calçadas externas da avenida.
	if az >= ScenarioPlan.AVE_CARRIAGE_OUTER and az <= ScenarioPlan.AVE_HALF:
		return true
	# Cruzamento central (pista sobreposta).
	if az <= ScenarioPlan.AVE_HALF and ax <= ScenarioPlan.STREET_HALF:
		return true
	return false


## Constrói as malhas da vegetação a partir de `_tree_specs`: uma malha de
## casca e uma de folhas por tom (D3), todas não indexadas.
func _commit_vegetation() -> void:
	if _vegetation_root != null and is_instance_valid(_vegetation_root):
		# Remove IMEDIATAMENTE da árvore antes do queue_free: caso contrário o
		# nó antigo ainda existe neste frame e o novo "Vegetation" colidiria de
		# nome (viraria "Vegetation2"), quebrando o caminho Scenario/Vegetation.
		if _vegetation_root.get_parent() != null:
			_vegetation_root.get_parent().remove_child(_vegetation_root)
		_vegetation_root.queue_free()
	_vegetation_root = Node3D.new()
	_vegetation_root.name = "Vegetation"
	root.add_child(_vegetation_root)

	var bark := TreeGenerator.Surf.new()
	var crowns: Array = []
	for v in 4:
		crowns.append(TreeGenerator.Surf.new())
	for t in _tree_specs:
		var g := TreeGenerator.generate(t, tree_detail)
		bark.append(g["bark"])
		(crowns[int(t["shade"])] as TreeGenerator.Surf).append(g["leaves"])
		(crowns[3] as TreeGenerator.Surf).append(g["flowers"])
		stats["trees"] += 1

	if not bark.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Trees_Trunks"
		mi.mesh = bark.to_mesh()
		mi.material_override = kit.tree_bark
		_vegetation_root.add_child(mi)
		stats["draw_nodes"] += 1
		stats["triangles"] += bark.tri_count()
	for v in 4:
		var acc: TreeGenerator.Surf = crowns[v]
		if acc.is_empty():
			continue
		var mi2 := MeshInstance3D.new()
		mi2.name = "Trees_Crowns_%d" % v
		mi2.mesh = acc.to_mesh()
		mi2.material_override = kit.tree_leaves[v]
		_vegetation_root.add_child(mi2)
		stats["draw_nodes"] += 1
		stats["triangles"] += acc.tri_count()
	set_tree_wind(_tree_wind)


## Define o nível de detalhe da vegetação; reconstrói se mudou.
func set_tree_detail(detail: int) -> void:
	var d := 1 if detail >= 1 else 0
	if d == tree_detail:
		return
	tree_detail = d
	# Zera a contagem de árvores antes de reconstruir (as specs não mudam).
	stats["trees"] = 0
	_commit_vegetation()


## Vento das árvores (0..1, mesma escala do `wind` do clima). Só escreve o
## uniform dos 5 materiais; o balanço é calculado no shader.
func set_tree_wind(value: float) -> void:
	_tree_wind = clampf(value, 0.0, 1.0)
	if kit == null or kit.tree_bark == null:
		return
	kit.tree_bark.set_shader_parameter("wind", _tree_wind)
	for m in kit.tree_leaves:
		m.set_shader_parameter("wind", _tree_wind)


func tree_wind() -> float:
	return _tree_wind


# --------------------------------------------------------- Iluminação -----

## Poste de iluminação padronizado (modelo de referência): base tronco-cônica
## com plinto, poste esbelto com anéis, braço curvo (tipo "cobra") e luminária
## afilada com difusor amarelo. SEMPRE com o braço voltado para a via.
##
## O modelo é autorado em espaço LOCAL com o braço apontando para -Z; o `yaw`
## gira o conjunto para que -Z aponte na direção `dir` (do poste para a pista).
func _build_lamps() -> void:
	var metal := _m("lamp_pole", kit.lamp_pole)
	var lens := _m("lamp_lens", kit.lamp_lens)
	for spec in ScenarioPlan.lamp_specs():
		var p: Vector2 = spec["pos"]
		var dir: Vector2 = (spec["dir"] as Vector2).normalized()
		var gy := ScenarioPlan.ground_y(p)
		# yaw para que -Z local aponte em `dir` (mesma convenção das casas).
		var yaw := atan2(-dir.x, -dir.y)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, gy, p.y))
		metal.push_transform(xf)
		lens.push_transform(xf)
		_lamp_local(metal, lens)
		metal.pop_transform()
		lens.pop_transform()
		# Colisão do poste (só o mastro; a luminária fica alta).
		_add_collision_box(Vector2(p.x, p.y), Vector2(0.34, 0.34), gy + 6.8, gy)
		stats["lamps"] += 1


## Semáforos do cruzamento (add-traffic-signal-placement): um controlador de
## três estágios (avenida 30 s, rua norte 20 s, rua sul 20 s) e todas as cabeças,
## braços e postes mesclados num `TrafficSignalJunction` (14 malhas fixas).
## O controlador roda em segundos reais e para quando a árvore pausa.
func _build_traffic_signals() -> void:
	var node := Node3D.new()
	node.name = "TrafficSignals"
	root.add_child(node)
	var ctl := TrafficSignalController.new()
	ctl.name = "Controller"
	ctl.group_greens = PackedFloat64Array([30.0, 20.0, 20.0])
	node.add_child(ctl)
	var junction := TrafficSignalJunction.new()
	junction.name = "Junction"
	node.add_child(junction)
	var specs := ScenarioPlan.signal_specs()
	junction.build(specs, ctl, ScenarioPlan.ROAD_Y)
	# Colisão: só o poste, até o topo (braço e cabeça ficam fora do alcance).
	for i in specs.size():
		var gy: float = specs[i]["ground_y"]
		_add_collision_box(specs[i]["pole"], Vector2(0.30, 0.30), junction.pole_top_y(i), gy)
	for c in junction.get_children():
		if c is MeshInstance3D:
			stats["draw_nodes"] += 1
			stats["triangles"] += (c as MeshInstance3D).mesh.get_faces().size() / 3
	stats["signals"] = specs.size()


## Geometria do poste em espaço LOCAL (braço em -Z). Altura total ≈ 7,6 m.
func _lamp_local(metal: ScenarioMesh, lens: ScenarioMesh) -> void:
	# --- Base tronco-cônica + plinto ---
	metal.cylinder(Vector3(0, 0.06, 0), 0.30, 0.12, 8)            # plinto
	metal.cylinder(Vector3(0, 0.36, 0), 0.30, 0.48, 8, 0.15)     # tronco da base
	metal.cylinder(Vector3(0, 0.60, 0), 0.17, 0.10, 8)           # colar da base
	# --- Mastro esbelto (duas seções + anéis de emenda) ---
	metal.cylinder(Vector3(0, 2.80, 0), 0.082, 4.3, 7)           # seção inferior
	metal.cylinder(Vector3(0, 2.80, 0), 0.105, 0.09, 7)          # anel de emenda
	metal.cylinder(Vector3(0, 6.00, 0), 0.070, 2.1, 7)           # seção superior
	metal.cylinder(Vector3(0, 4.95, 0), 0.092, 0.09, 7)          # anel de emenda
	metal.cylinder(Vector3(0, 6.95, 0), 0.11, 0.16, 7)           # topo (tampão)
	# --- Braço curvo tipo "cobra" (sai do topo e dobra sobre a via) ---
	var top := Vector3(0, 6.78, 0)
	var arm := PackedVector3Array([
		top,
		Vector3(0, 7.16, -0.30),
		Vector3(0, 7.34, -0.95),
		Vector3(0, 7.36, -1.70),
		Vector3(0, 7.32, -2.35),
	])
	metal.tube(arm, func(t: float) -> float: return lerpf(0.072, 0.050, t), 6)
	# --- Luminária afilada na ponta do braço ---
	_lamp_head(metal, lens, Vector3(0, 7.30, -2.62))


## Luminária: corpo afilado (mais alto/estreito atrás, achatado na frente) e
## difusor amarelo na face inferior voltada à pista.
func _lamp_head(metal: ScenarioMesh, lens: ScenarioMesh, c: Vector3) -> void:
	var y0 := c.y - 0.10
	var y1 := c.y + 0.12
	var back_z := c.z + 0.34
	var front_z := c.z - 0.36
	var hw_back := 0.11
	var hw_front := 0.19
	# Topo (levemente inclinado para baixo na frente).
	metal.quad(
		Vector3(-hw_back, y1, back_z), Vector3(hw_back, y1, back_z),
		Vector3(hw_front, y1 - 0.02, front_z), Vector3(-hw_front, y1 - 0.02, front_z))
	# Traseira (fecha o corpo).
	metal.quad(
		Vector3(-hw_back, y0, back_z), Vector3(hw_back, y0, back_z),
		Vector3(hw_back, y1, back_z), Vector3(-hw_back, y1, back_z))
	# Laterais.
	metal.quad(
		Vector3(-hw_back, y0, back_z), Vector3(-hw_front, y0 + 0.02, front_z),
		Vector3(-hw_front, y1 - 0.02, front_z), Vector3(-hw_back, y1, back_z))
	metal.quad(
		Vector3(hw_front, y0 + 0.02, front_z), Vector3(hw_back, y0, back_z),
		Vector3(hw_back, y1, back_z), Vector3(hw_front, y1 - 0.02, front_z))
	# Frente.
	metal.quad(
		Vector3(-hw_front, y0 + 0.02, front_z), Vector3(hw_front, y0 + 0.02, front_z),
		Vector3(hw_front, y1 - 0.02, front_z), Vector3(-hw_front, y1 - 0.02, front_z))
	# Difusor amarelo (face inferior), recuado um pouco da borda.
	var ly := y0 + 0.03
	var lz0 := front_z + 0.05
	var lz1 := back_z - 0.06
	var lw_b := hw_back - 0.02
	var lw_f := hw_front - 0.03
	lens.quad(
		Vector3(-lw_b, ly, lz1), Vector3(-lw_f, ly + 0.01, lz0),
		Vector3(lw_f, ly + 0.01, lz0), Vector3(lw_b, ly, lz1))


# ---------------------------------------------------------- Paredão -------

## Paredão de contenção ao redor de todo o perímetro (fora da área jogável).
func _build_boundary() -> void:
	var wall := _m("wall", kit.wall)
	var half := ScenarioPlan.HALF
	var h := ScenarioPlan.WALL_H
	var t := ScenarioPlan.WALL_T
	var outer := half + t * 0.5
	# Quatro lados, centrados FORA do limite de 100 m (face interna em ±50).
	var sides := [
		[Vector2(0.0, -outer), Vector2(ScenarioPlan.SIZE + t * 2.0, t)],
		[Vector2(0.0, outer), Vector2(ScenarioPlan.SIZE + t * 2.0, t)],
		[Vector2(-outer, 0.0), Vector2(t, ScenarioPlan.SIZE)],
		[Vector2(outer, 0.0), Vector2(t, ScenarioPlan.SIZE)],
	]
	for s in sides:
		var c: Vector2 = s[0]
		var size: Vector2 = s[1]
		wall.box(Vector3(c.x, h * 0.5, c.y), Vector3(size.x, h, size.y))
		_add_collision_box(c, size, h, 0.0)
		# Faixa de topo mais escura (acabamento).
		_m("wall_cap", kit.concrete_dark).box(
			Vector3(c.x, h + 0.06, c.y), Vector3(size.x + 0.1, 0.12, size.y + 0.1))


# ------------------------------------------------------- Helpers vários ----

## Laje elevada (topo em `top`, faces laterais até y=0).
##
## As faces laterais usam `wall()` (normal forçada para FORA do sólido). Antes
## eram escritas "à mão" e todas ficavam com a normal para DENTRO — o backface
## culling as descartava e, na transição asfalto→calçada, aparecia o gramado
## que está atrás (a "faixa verde" relatada).
func _slab(m: ScenarioMesh, rect: Rect2, top: float) -> void:
	var x0 := rect.position.x
	var z0 := rect.position.y
	var x1 := rect.end.x
	var z1 := rect.end.y
	m.quad_up(x0, z0, x1, z1, top)
	# Faces laterais (fecham a espessura até o solo), normais para fora.
	m.wall(Vector2(x0, z1), Vector2(x1, z1), 0.0, top, Vector2(0, 1))
	m.wall(Vector2(x1, z0), Vector2(x0, z0), 0.0, top, Vector2(0, -1))
	m.wall(Vector2(x0, z0), Vector2(x0, z1), 0.0, top, Vector2(-1, 0))
	m.wall(Vector2(x1, z1), Vector2(x1, z0), 0.0, top, Vector2(1, 0))


## Face vertical de meio-fio entre o asfalto (y=0) e o topo da calçada, ao
## longo de Z. `side` aponta para fora da pista (direção da normal).
##
## MANTIDA por compatibilidade: a geometria de meio-fio agora é construída por
## `_curb_run()`, que gera o volume real (sarjeta + face + chanfro + topo).
## Esta versão corrige o bug em que `side` era multiplicado por 0.0 e a normal
## saía sempre para +X, deixando metade das guias invertidas.
func _curb_face(m: ScenarioMesh, a: Vector2, b: Vector2, side: float, top: float) -> void:
	m.wall(a, b, 0.0, top, Vector2(side, 0.0))


## Face vertical de meio-fio ao longo de X (z constante).
func _curb_face_axis(m: ScenarioMesh, a: Vector2, b: Vector2, side: float, top: float) -> void:
	m.wall(a, b, 0.0, top, Vector2(0.0, side))


## Colisão: caixa estática com topo em `top` e base em `bottom`.
func _add_collision_box(center_xz: Vector2, size_xz: Vector2, top: float,
		bottom: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(0.05, size_xz.x), maxf(0.05, top - bottom), maxf(0.05, size_xz.y))
	shape.shape = box
	shape.position = Vector3(center_xz.x, (top + bottom) * 0.5, center_xz.y)
	collision.add_child(shape)
	stats["collision_boxes"] += 1


## Colisão girada (casas orientadas para a via).
func _add_collision_rot(center_xz: Vector2, size_xz: Vector2, yaw: float,
		top: float, bottom: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(0.05, size_xz.x), maxf(0.05, top - bottom), maxf(0.05, size_xz.y))
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, yaw),
		Vector3(center_xz.x, (top + bottom) * 0.5, center_xz.y))
	collision.add_child(shape)
	stats["collision_boxes"] += 1


## Oclusor de OCCLUSION CULLING (caixa) — permite que o renderer descarte
## objetos escondidos atrás da casa. Um único `BoxOccluder3D` por prédio é
## barato e funciona sem bake no editor.
func _add_box_occluder(center_xz: Vector2, size_xz: Vector2, yaw: float,
		bottom: float, top: float) -> void:
	if _occluders_root == null:
		_occluders_root = Node3D.new()
		_occluders_root.name = "Occluders"
		root.add_child(_occluders_root)
	var occ := OccluderInstance3D.new()
	var box := BoxOccluder3D.new()
	box.size = Vector3(maxf(0.1, size_xz.x), maxf(0.1, top - bottom), maxf(0.1, size_xz.y))
	occ.occluder = box
	occ.transform = Transform3D(Basis(Vector3.UP, yaw),
		Vector3(center_xz.x, (top + bottom) * 0.5, center_xz.y))
	_occluders_root.add_child(occ)
	stats["occluders"] = int(stats.get("occluders", 0)) + 1


## Converte cada acumulador em MeshInstance3D pendurada na raiz.
##
## As SUPERFÍCIES HORIZONTAIS grandes (chão, asfalto, calçada, canteiro,
## ciclovia, praças) são divididas em TILES pequenos para que a iluminação
## noturna as alcance por completo (o Compatibility limita luzes por objeto).
## Os demais meshes (casas, postes, placas, árvores) ficam inteiros.
## Tamanho do tile por superfície (m). Superfícies que precisam de luz
## precisa (pista, calçada, canteiro, ciclovia) usam tiles pequenos; o gramado
## do chão e os meios-fios usam tiles maiores (iluminação menos crítica e
## menos draw calls).
##
## IMPORTANTE (Forward+): o Forward+ usa iluminação CLUSTERED — cada mesh
## recebe TODAS as luzes que o afetam, sem o limite de 8 luzes por objeto do
## Compatibility. Por isso, a divisão em tiles (que existia só para driblar
## aquele limite) deixou de ser necessária e apenas multiplicava draw calls.
## `MERGE_GROUND_TILES = true` funde cada superfície numa única malha.
const MERGE_GROUND_TILES := true
const SURFACE_TILE_SIZE := {
	"ground": 25.0,
	"asphalt": 10.0,
	"asphalt_avenue": 10.0,
	"sidewalk": 10.0,
	"curb": 20.0,
	"median": 10.0,
	"median_walk": 10.0,
	"bike": 10.0,
	"paint_white": 10.0,
	"paint_yellow": 10.0,
	"plaza": 10.0,
}

## Superfícies horizontais que RECEBEM luz dos postes mas NÃO devem projetar
## sombra. Elas são geometria de chão praticamente plana e, com as SpotLights
## dos postes quase verticais, se AUTO-SOMBREAVAM (shadow acne): a poça de luz
## ganhava um bloco escuro retangular do tamanho do tile. Desligar o
## `cast_shadow` delas elimina o artefato e não muda nada do que se espera
## (mastro, luminária, árvores, carros e casas continuam projetando sombra no
## chão). Marcações e meios-fios entram junto: são planos e também acneavam.
const SURFACE_NO_CAST_SHADOW := [
	"ground", "asphalt", "asphalt_avenue", "sidewalk", "curb", "median",
	"median_walk", "bike", "plaza", "path", "paint_white", "paint_yellow",
	# Bocas de lobo: geometria rasa e coplanar com a sarjeta; projetar
	# sombra só geraria acne em volta da moldura.
	"drain_void",
]

## Geometria da ILUMINAÇÃO PÚBLICA que não deve projetar sombra.
##
## A SpotLight de cada poste nasce praticamente DENTRO do corpo da luminária
## (o difusor está a poucos centímetros da luz). Com `cast_shadow` ligado, o
## housing — que é uma caixa retangular — projetava no chão um RETÂNGULO
## escuro enorme e de borda dura logo abaixo do poste, que é a "sombra
## estranha" relatada. Como a fonte de luz é o próprio difusor, o corpo do
## poste não pode bloquear a própria luz; portanto mastro e difusor ficam
## fora da projeção de sombra. A sombra útil (luz atravessando fachadas,
## árvores etc.) continua funcionando normalmente.
const LAMP_NO_CAST_SHADOW := ["lamp_pole", "lamp_lens"]

## CAMADA DE RENDER DAS SUPERFÍCIES HORIZONTAIS DE CHÃO.
##
## As `SpotLight3D` dos postes têm `cull_mask` que EXCLUI esta camada. Assim a
## luz dinâmica do pool NÃO ilumina o chão: quem ilumina o chão é SEMPRE a
## poça aditiva (decal), que acende globalmente pela fotocélula.
##
## Por que: a luz real só existe nos ~6 postes mais próximos (pool de
## performance). Se ela também iluminasse o chão, o piso mudaria de brilho
## quando o jogador se aproximasse — o poste "acenderia" ao chegar perto.
## Com esta separação o chão é 100% visual/global e o pool só reforça o
## personagem, os veículos e as fachadas, o que é imperceptível.
##
## A camada 1 continua sendo a padrão; a 2 fica reservada para o chão.
const GROUND_RENDER_LAYER := 2

func _commit_meshes() -> void:
	for key in _meshes.keys():
		var sm: ScenarioMesh = _meshes[key]
		if sm.is_empty():
			continue
		var mat: Material = _mats.get(key, null)
		var no_cast := SURFACE_NO_CAST_SHADOW.has(String(key)) \
			or LAMP_NO_CAST_SHADOW.has(String(key))
		if SURFACE_TILE_SIZE.has(key) and not MERGE_GROUND_TILES:
			_commit_tiled(String(key), sm, mat, float(SURFACE_TILE_SIZE[key]), no_cast)
		elif SECTOR_KEYS.has(String(key)):
			_commit_sectored(String(key), sm, mat, no_cast)
		else:
			# Folhagem (copas) usa normais suavizadas para forma orgânica; o
			# restante mantém normais planas (estruturas com arestas vivas).
			var mesh := sm.commit_smooth() if key == "foliage" else sm.commit()
			var mi := MeshInstance3D.new()
			mi.name = "M_" + String(key)
			mi.mesh = mesh
			mi.material_override = mat
			if no_cast:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			stats["draw_nodes"] += 1
			stats["triangles"] += mesh.get_faces().size() / 3


## Chaves de malha divididas em SETORES (4 quadrantes). Dá frustum + occlusion
## culling independentes por setor e organiza o cenário para expansão futura.
## Só as malhas PESADAS entram aqui (fachadas, telhados, molduras); as pequenas
## (porta, garagem, vidro, caminho) ficam mescladas para não inflar draw calls.
const SECTOR_KEYS := [
	"trim", "roof_tile", "roof_dark",
] + ["facade_0", "facade_1", "facade_2", "facade_3", "facade_4",
	"facade_5", "facade_6", "facade_7", "facade_8"]


## Emite uma malha dividida nos 4 SETORES (quadrantes). Cada setor vira um
## MeshInstance3D sob `Scenario/Sectors/<q>`, permitindo que o renderer descarte
## setores fora do frustum/céu (culling por setor).
func _commit_sectored(key: String, sm: ScenarioMesh, mat: Material,
		no_cast: bool) -> void:
	if _sectors_root == null:
		_sectors_root = Node3D.new()
		_sectors_root.name = "Sectors"
		root.add_child(_sectors_root)
	var rects := ScenarioPlan.quadrant_rects()
	for qi in rects.size():
		var mesh := sm.commit_in_rect(rects[qi])
		if mesh.get_surface_count() == 0:
			continue
		var qnode := _sectors_root.get_node_or_null("Q%d" % qi) as Node3D
		if qnode == null:
			qnode = Node3D.new()
			qnode.name = "Q%d" % qi
			_sectors_root.add_child(qnode)
		var mi := MeshInstance3D.new()
		mi.name = "M_%s" % String(key)
		mi.mesh = mesh
		mi.material_override = mat
		if no_cast:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		qnode.add_child(mi)
		stats["draw_nodes"] += 1
		stats["triangles"] += mesh.get_faces().size() / 3


## Emite uma malha em tiles (grade XZ) — cada tile é um MeshInstance3D.
func _commit_tiled(key: String, sm: ScenarioMesh, mat: Material, tile: float,
		no_cast_shadow: bool = false) -> void:
	var tiles := sm.commit_tiled(tile)
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		var mi := MeshInstance3D.new()
		mi.name = "M_%s_t%d" % [key, i]
		mi.mesh = t["mesh"]
		mi.material_override = mat
		# Chão vai para a camada dedicada: as luzes dos postes a excluem no
		# `cull_mask`, então só a poça (decal) ilumina o piso.
		if no_cast_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if SURFACE_NO_CAST_SHADOW.has(key):
			mi.layers = 1 << (GROUND_RENDER_LAYER - 1)
		root.add_child(mi)
		stats["draw_nodes"] += 1
		stats["triangles"] += (t["mesh"] as ArrayMesh).get_faces().size() / 3