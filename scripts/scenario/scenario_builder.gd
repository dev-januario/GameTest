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
	"houses": 0, "buildings": 0, "trees": 0, "lamps": 0, "signals": 0,
	"signs": 0, "draw_nodes": 0, "collision_boxes": 0, "triangles": 0,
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
	_build_markings()
	_build_plazas()
	_build_drains()
	_build_houses()
	_build_vegetation()
	_build_lamps()
	_build_signals()
	_build_signs()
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
	var se := ScenarioPlan.STREET_ASPHALT_END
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

	# Caixa do cruzamento: preenche x[-8,8] × z[-16.1,16.1] com asfalto, para
	# que as esquinas não fiquem com grama aparecendo entre a rua e a avenida.
	# As calçadas de esquina (pads) são desenhadas por cima em _build_sidewalks.
	# O retângulo NÃO é mais duplicata do quad da rua: ele é necessário para
	# cobrir o miolo do cruzamento e as bordas fora dos quads retos.
	var cross := _m("asphalt", kit.asphalt)
	cross.quad_up(-ScenarioPlan.STREET_ASPHALT_HALF, -ScenarioPlan.AVE_HALF,
		ScenarioPlan.STREET_ASPHALT_HALF, ScenarioPlan.AVE_HALF, y)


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
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var x0 := minf(sx * wi, sx * (wi + walk_w))
		_slab(sw, Rect2(Vector2(x0, ave_half), Vector2(walk_w, se - ave_half)), top)
		_slab(sw, Rect2(Vector2(x0, -se), Vector2(walk_w, se - ave_half)), top)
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
			# Rampa de acessibilidade rebaixada no canto (cunha suave).
			_access_ramp(sw, Vector2(
				sx * (wi + (ScenarioPlan.STREET_HALF - wi) * 0.5),
				sz * (awi + (ave_half - awi) * 0.5)), sx, sz)

	# --- MEIO-FIO: volume real ao longo de cada guia, com as bocas de lobo
	#     recortadas na face (a água entra por ali). ---
	var drains := ScenarioPlan.drain_specs()
	var edge := ScenarioPlan.STREET_ASPHALT_HALF
	var cr := ScenarioPlan.CORNER_RADIUS
	# As guias RETAS param na tangente do arco (não mais no canto vivo).
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		for zr in [Vector2(ave_out + cr, se), Vector2(-se, -(ave_out + cr))]:
			var a := Vector2(sx * edge, zr.x)
			var b := Vector2(sx * edge, zr.y)
			_curb_run(curb, a, b, Vector2(sx, 0.0), _skips_for(a, b, drains))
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
## face é omitida (bocas de lobo).
##
## Gera, ao longo do trecho: pano de SARJETA com calha rebaixada, FACE
## inclinada, CHANFRO do canto e TOPO plano com juntas de dilatação.
##
## Todos os quads usam `quad_facing`, então nenhuma face sai invertida.
func _curb_run(m: ScenarioMesh, a: Vector2, b: Vector2, outward: Vector2,
		skips: Array = []) -> void:
	var prof := ScenarioPlan.curb_profile()
	var along := b - a
	var length := along.length()
	if length < 0.001:
		return
	along = along / length
	var out3 := Vector3(outward.x, 0.0, outward.y).normalized()
	# Guarda o trecho (e as bocas nele) para o escoamento da chuva.
	var drain_t: Array[float] = []
	for sk in skips:
		drain_t.append((float(sk.x) + float(sk.y)) * 0.5)
	_gutter_runs.append({
		"a": a, "b": b, "outward": outward, "drains": drain_t,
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
		for k in range(prof.size() - 1):
			var p0: Dictionary = prof[k]
			var p1: Dictionary = prof[k + 1]
			var s0 := float(p0["s"])
			var s1 := float(p1["s"])
			var y0 := float(p0["y"])
			var y1 := float(p1["y"])
			# Onde há BOCA DE LOBO abre-se um vão APENAS NO PANO DE SARJETA
			# (s ≤ 0). A face, o chanfro e o TOPO do meio-fio continuam
			# desenhados: a guia permanece contínua e o que some é só o piso
			# da sarjeta, exatamente onde a água é captada.
			if in_skip and s1 <= 0.001:
				continue
			var q0 := _curb_pt(a, along, outward, s0, z0, y0)
			var q1 := _curb_pt(a, along, outward, s1, z0, y1)
			var q2 := _curb_pt(a, along, outward, s1, z1, y1)
			var q3 := _curb_pt(a, along, outward, s0, z1, y0)
			# Normal do perfil: o segmento vai de (s0,y0) a (s1,y1) no plano
			# (outward, up). A normal para FORA do concreto é (-dy, ds)
			# normalizada — vale para o pano de sarjeta (quase horizontal), a
			# face vertical e o chanfro, sem precisar classificar o segmento.
			var ds := s1 - s0
			var dy := y1 - y0
			var n2 := Vector2(-dy, ds)
			if n2.length_squared() < 1e-12:
				n2 = Vector2(0.0, 1.0)
			n2 = n2.normalized()
			var nrm := (Vector3(outward.x, 0.0, outward.y) * n2.x
				+ Vector3.UP * n2.y).normalized()
			m.quad_facing(q0, q1, q2, q3, nrm)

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
	for zend in [0.0, length]:
		var cap_n := -along if zend == 0.0 else along
		for k in range(prof.size() - 1):
			var p0: Dictionary = prof[k]
			var p1: Dictionary = prof[k + 1]
			var s0 := float(p0["s"])
			var s1 := float(p1["s"])
			var y0 := float(p0["y"])
			var y1 := float(p1["y"])
			var e0 := _curb_pt(a, along, outward, s0, zend, y0)
			var e1 := _curb_pt(a, along, outward, s1, zend, y1)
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
	var mid := (a + b) * 0.5
	var center := mid + outward * ((s_in + s_out) * 0.5)
	_add_collision_box(center, size, ScenarioPlan.CURB_H, 0.0)


## Ponto do perfil em espaço de mundo: `a` + along*z + outward*s, na altura y.
func _curb_pt(a: Vector2, along: Vector2, outward: Vector2, s: float, z: float,
		y: float) -> Vector3:
	var p := a + along * z + outward * s
	return Vector3(p.x, y, p.y)


## Constrói o MEIO-FIO ao longo de um ARCO de esquina (concordância).
##
## `pts` é o arco amostrado (de uma tangente à outra) e `center` é o centro do
## arco (do lado da calçada). O perfil transversal (`curb_profile()`) é
## extrudado de forma CONTÍNUA: para cada par de amostras consecutivas gera-se
## uma faixa do perfil, com a normal radial (para a pista). Não há tampas
## internas — só nas duas extremidades do arco — então o meio-fio fecha com as
## guias retas sem emenda. O topo recebe juntas de dilatação como nas retas.
func _curb_arc(m: ScenarioMesh, pts: PackedVector2Array, center: Vector2) -> void:
	var prof := ScenarioPlan.curb_profile()
	var n := pts.size()
	if n < 2:
		return
	# Comprimento acumulado ao longo do arco (para as juntas de dilatação).
	var arc_len := 0.0
	var seg_len := PackedFloat32Array()
	for i in range(n - 1):
		var l := pts[i].distance_to(pts[i + 1])
		seg_len.append(l)
		arc_len += l
	# NÃO registra trecho de escoamento no arco: o escoamento é por guia reta
	# (8 trechos) e o arco não tem boca de lobo.

	var dist := 0.0
	for i in range(n - 1):
		var pa := pts[i]
		var pb := pts[i + 1]
		var mid := (pa + pb) * 0.5
		var outward := ScenarioPlan.corner_outward(center, mid)
		var along := (pb - pa)
		var l := along.length()
		if l < 1e-5:
			dist += l
			continue
		along = along / l
		var out3 := Vector3(outward.x, 0.0, outward.y).normalized()
		for k in range(prof.size() - 1):
			var p0: Dictionary = prof[k]
			var p1: Dictionary = prof[k + 1]
			var s0 := float(p0["s"])
			var s1 := float(p1["s"])
			var y0 := float(p0["y"])
			var y1 := float(p1["y"])
			var q0 := _curb_pt(pa, along, outward, s0, 0.0, y0)
			var q1 := _curb_pt(pa, along, outward, s1, 0.0, y1)
			var q2 := _curb_pt(pb, along, outward, s1, l, y1)
			var q3 := _curb_pt(pb, along, outward, s0, l, y0)
			var ds := s1 - s0
			var dy := y1 - y0
			var n2 := Vector2(-dy, ds)
			if n2.length_squared() < 1e-12:
				n2 = Vector2(0.0, 1.0)
			n2 = n2.normalized()
			var nrm := (Vector3(outward.x, 0.0, outward.y) * n2.x
				+ Vector3.UP * n2.y).normalized()
			m.quad_facing(q0, q1, q2, q3, nrm)
		# Junta de dilatação no TOPO, se cair neste segmento.
		var jz := _curb_joint_center(dist, dist + l)
		if jz >= 0.0:
			var t := (jz - dist) / l
			var jpt := pa + (pb - pa) * t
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
			var r0b := Vector3(r0.x + tang.x, r0.y, r0.z + tang.y)
			var r1a := Vector3(r1.x - tang.x, r1.y, r1.z - tang.y)
			var r1b := Vector3(r1.x + tang.x, r1.y, r1.z + tang.y)
			var f0a := Vector3(r0a.x, jy, r0a.z)
			var f1a := Vector3(r1a.x, jy, r1a.z)
			var f0b := Vector3(r0b.x, jy, r0b.z)
			var f1b := Vector3(r1b.x, jy, r1b.z)
			m.quad_facing(f0a, f1a, f1b, f0b, Vector3.UP)
			m.quad_facing(r0a, r1a, f1a, f0a, -out3)
		dist += l

	# Tampas só nas duas extremidades do arco (fecham contra as guias retas).
	for end_i in [0, n - 1]:
		var p_end := pts[end_i]
		var out_end := ScenarioPlan.corner_outward(center, p_end)
		# Direção tangente na ponta (para a normal da tampa).
		var tang2: Vector2
		if end_i == 0:
			tang2 = (pts[1] - pts[0]).normalized()
		else:
			tang2 = (pts[n - 1] - pts[n - 2]).normalized()
		var cap_n := -tang2 if end_i == 0 else tang2
		for k in range(prof.size() - 1):
			var p0: Dictionary = prof[k]
			var p1: Dictionary = prof[k + 1]
			var s0 := float(p0["s"])
			var s1 := float(p1["s"])
			var y0 := float(p0["y"])
			var y1 := float(p1["y"])
			var e0 := Vector3(p_end.x + out_end.x * s0, y0, p_end.y + out_end.y * s0)
			var e1 := Vector3(p_end.x + out_end.x * s1, y1, p_end.y + out_end.y * s1)
			m.quad_facing(
				Vector3(e0.x, y0, e0.z), Vector3(e1.x, y0, e1.z),
				Vector3(e1.x, y1, e1.z), Vector3(e0.x, y1, e0.z),
				Vector3(cap_n.x, 0.0, cap_n.y))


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


## Rampa de acessibilidade (rebaixamento de calçada) numa esquina.
func _access_ramp(m: ScenarioMesh, center: Vector2, sx: float, sz: float) -> void:
	var top := ScenarioPlan.CURB_H
	var s := 1.2
	var x0 := center.x - s * 0.5
	var x1 := center.x + s * 0.5
	var z0 := center.y - s * 0.5
	var z1 := center.y + s * 0.5
	# Cunha: sobe do nível da pista (0) no lado da esquina ao topo da calçada.
	var low_x := x0 if sx > 0.0 else x1
	var low_z := z0 if sz > 0.0 else z1
	m.quad(
		Vector3(low_x, 0.0, z0), Vector3(low_x, 0.0, z1),
		Vector3(center.x, top, z1), Vector3(center.x, top, z0))


## Canteiro central elevado (grama + calçada central), interrompido no cruzamento.
func _build_median() -> void:
	var median := _m("median", kit.median_grass)
	var walk := _m("median_walk", kit.sidewalk)
	var curb := _m("curb", kit.curb)
	var top := ScenarioPlan.CURB_H
	var half := ScenarioPlan.HALF
	var mh := ScenarioPlan.AVE_MEDIAN_HALF
	var sh := ScenarioPlan.STREET_HALF
	var walk_w := ScenarioPlan.AVE_WALK_W

	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var xa := sh * sx
		var xb := half * sx
		var x0 := minf(xa, xb)
		var x1 := maxf(xa, xb)
		# Corpo de grama do canteiro.
		_slab(median, Rect2(Vector2(x0, -mh), Vector2(x1 - x0, mh * 2.0)), top)
		# Calçada central (passarela) no meio do canteiro.
		_slab(walk, Rect2(Vector2(x0, -walk_w * 0.5), Vector2(x1 - x0, walk_w)), top + 0.01)
		# Meio-fio nas duas bordas do canteiro.
		for szv in [1.0, -1.0]:
			var sz := float(szv)
			_curb_face_axis(curb, Vector2(x0, sz * mh), Vector2(x1, sz * mh), sz, top)
		# Colisão do canteiro (bloco elevado, caminhável — topo a CURB_H).
		_add_collision_box(Vector2((x0 + x1) * 0.5, 0.0), Vector2(x1 - x0, mh * 2.0),
			top, 0.0)
		# Nariz arredondado (rampa) na ponta do canteiro junto ao cruzamento.
		var nose_x := sh * sx
		_median_nose(median, nose_x, sx)

	# Ciclovias vermelhas dos dois lados do canteiro.
	var bike := _m("bike", kit.bike_lane)
	var bi := ScenarioPlan.AVE_BIKE_INNER
	var bo := ScenarioPlan.AVE_BIKE_OUTER
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var xa := sh * sx
		var xb := half * sx
		var x0 := minf(xa, xb)
		var x1 := maxf(xa, xb)
		for szv in [1.0, -1.0]:
			var sz := float(szv)
			_bike_strip(bike, x0, x1, sz * bi, sz * bo)


## Desenha a ciclovia (faixa vermelha) e seu meio-fio baixo.
func _bike_strip(m: ScenarioMesh, x0: float, x1: float, z0: float, z1: float) -> void:
	var y := ScenarioPlan.ROAD_Y + 0.006
	var za := minf(z0, z1)
	var zb := maxf(z0, z1)
	m.quad_up(x0, za, x1, zb, y)


## "Nariz" do canteiro: um bloco triangular/arredondado na ponta.
func _median_nose(m: ScenarioMesh, nose_x: float, sx: float) -> void:
	var top := ScenarioPlan.CURB_H
	var mh := ScenarioPlan.AVE_MEDIAN_HALF
	var depth := 2.4
	var x_out := nose_x + depth * sx
	# Triângulo no plano (topo) aproximando a ponta.
	m.quad_up(minf(nose_x, x_out), -mh, maxf(nose_x, x_out), mh, top)
	# Pequenas faces laterais para não "flutuar" (normal forçada para fora).
	m.quad_facing(
		Vector3(nose_x, 0.0, -mh), Vector3(x_out, 0.0, 0.0),
		Vector3(x_out, top, 0.0), Vector3(nose_x, top, -mh), Vector3(0, 0, -1))
	m.quad_facing(
		Vector3(x_out, 0.0, 0.0), Vector3(nose_x, 0.0, mh),
		Vector3(nose_x, top, mh), Vector3(x_out, top, 0.0), Vector3(0, 0, 1))


# ------------------------------------------------------------ Marcações ----

func _build_markings() -> void:
	var yellow := _m("mark_yellow", kit.marking_yellow)
	var white := _m("mark_white", kit.marking_white)
	var y := ScenarioPlan.MARK_Y
	var sh := ScenarioPlan.STREET_ASPHALT_HALF
	var se := ScenarioPlan.STREET_ASPHALT_END
	var ave_half := ScenarioPlan.AVE_HALF

	# --- RUA: linha dupla amarela contínua no centro (fora do cruzamento) ---
	for zr in [Vector2(ave_half + 0.5, se), Vector2(-se, -ave_half - 0.5)]:
		_strip_z(yellow, -0.20, -0.06, zr.x, zr.y, y)
		_strip_z(yellow, 0.06, 0.20, zr.x, zr.y, y)

	# --- RUA: linha branca contínua delimitando a faixa de estacionamento ---
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		for zr in [Vector2(ave_half + 0.5, se), Vector2(-se, -ave_half - 0.5)]:
			_strip_z(white, sx * 2.94, sx * 3.06, zr.x, zr.y, y)

	# --- RUA: divisórias tracejadas (estacionamento/circulação) ---
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		_dashes_z(white, sx * 4.5, ave_half + 2.0, se - 1.0, y, 3.0, 4.0)

	# --- RUA: demarcação individual das vagas de estacionamento ---
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var z := ave_half + 2.5
		while z < se - 2.0:
			_strip_x(white, sx * 3.2, sx * 5.9, z - 0.06, z + 0.06, y)
			z += 5.6

	# --- RUA: linhas de retenção antes do cruzamento ---
	for zr in [ave_half + 1.2, -ave_half - 1.2]:
		_strip_x(white, -sh, sh, float(zr) - 0.18, float(zr) + 0.18, y)

	# --- RUA: faixas de pedestres (zebras) ---
	_add_zebra_across_x(white, ScenarioPlan.CROSSWALK_STREET_Z, -sh + 0.3, sh - 0.3, y)
	_add_zebra_across_x(white, -ScenarioPlan.CROSSWALK_STREET_Z, -sh + 0.3, sh - 0.3, y)

	# --- AVENIDA: divisórias tracejadas das 3 faixas por sentido ---
	var ci := ScenarioPlan.AVE_CARRIAGE_INNER
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		for lane in [1, 2]:
			var zc := sz * (ci + ScenarioPlan.AVE_LANE_W * float(lane))
			for xr in [Vector2(8.5, ScenarioPlan.HALF), Vector2(-ScenarioPlan.HALF, -8.5)]:
				_dashes_x(white, xr.x, xr.y, zc, y, 3.0, 5.0)
		# Linha sólida separando a ciclovia da faixa de veículos.
		_strip_x(white, 8.5, ScenarioPlan.HALF, sz * ci - 0.06, sz * ci + 0.06, y)
		_strip_x(white, -ScenarioPlan.HALF, -8.5, sz * ci - 0.06, sz * ci + 0.06, y)

	# --- AVENIDA: linhas de retenção ---
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		_strip_z(white, sx * 8.0 - 0.18, sx * 8.0 + 0.18,
			-ci, -ScenarioPlan.AVE_CARRIAGE_OUTER, y)
		_strip_z(white, sx * 8.0 - 0.18, sx * 8.0 + 0.18,
			ScenarioPlan.AVE_CARRIAGE_OUTER, ci, y)

	# --- AVENIDA: faixas de pedestres ---
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		_add_zebra_across_z(white, sz * ScenarioPlan.CROSSWALK_AVE_X, -13.4, 13.4, y)


## Faixa horizontal (ao longo de Z) com largura em X.
func _strip_z(m: ScenarioMesh, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	m.quad_up(minf(x0, x1), minf(z0, z1), maxf(x0, x1), maxf(z0, z1), y)


## Faixa ao longo de X com largura em Z.
func _strip_x(m: ScenarioMesh, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	m.quad_up(minf(x0, x1), minf(z0, z1), maxf(x0, x1), maxf(z0, z1), y)


func _dashes_z(m: ScenarioMesh, x: float, z0: float, z1: float, y: float,
		dash: float, gap: float) -> void:
	var z := z0
	while z < z1 - dash:
		_strip_z(m, x - 0.06, x + 0.06, z, z + dash, y)
		z += dash + gap


func _dashes_x(m: ScenarioMesh, x0: float, x1: float, z: float, y: float,
		dash: float, gap: float) -> void:
	var x := x0
	while x < x1 - dash:
		_strip_x(m, x, x + dash, z - 0.06, z + 0.06, y)
		x += dash + gap


## Zebra para pedestres atravessando a RUA (barras ao longo de Z).
func _add_zebra_across_x(m: ScenarioMesh, center_z: float, x0: float, x1: float,
		y: float) -> void:
	var depth := ScenarioPlan.CROSSWALK_DEPTH
	var z0 := center_z - depth * 0.5
	var z1 := center_z + depth * 0.5
	var x := x0
	while x < x1:
		_strip_x(m, x, minf(x + 0.45, x1), z0, z1, y)
		x += 0.45 + 0.5


## Zebra para pedestres atravessando a AVENIDA (barras ao longo de X).
func _add_zebra_across_z(m: ScenarioMesh, center_x: float, z0: float, z1: float,
		y: float) -> void:
	var depth := ScenarioPlan.CROSSWALK_DEPTH
	var x0 := center_x - depth * 0.5
	var x1 := center_x + depth * 0.5
	var z := z0
	while z < z1:
		_strip_z(m, x0, x1, z, minf(z + 0.45, z1), y)
		z += 0.45 + 0.5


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
		_slab(plaza, Rect2(Vector2(-sh, minf(za, zb)), Vector2(sh * 2.0, absf(zb - za))), top)
		_curb_face(curb, Vector2(-sh, za), Vector2(sh, za), -sz, top)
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
		var p00 := a + outward * s_in
		var p10 := b + outward * s_in
		var p11 := b + outward * s_out
		var p01 := a + outward * s_out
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

	# Garagem (algumas casas) com porta de garagem.
	if _rng.randf() < 0.55:
		var gx := (w * 0.5 - 1.8) if door_x < 0.0 else (-w * 0.5 + 1.8)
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
		var a0 := cw + b * Vector3(gx - 1.3, 0.02, near_z)
		var b0 := cw + b * Vector3(gx + 1.3, 0.02, near_z)
		var c0 := cw + b * Vector3(gx + 1.3, -pad_h + 0.16, far_z)
		var d0 := cw + b * Vector3(gx - 1.3, -pad_h + 0.16, far_z)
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

## Nível de detalhe da vegetação (0 = econômico/equilibrado, 1 = alto).
## Definido pelo preset gráfico ANTES do build (ver `ScenarioWorld`); pode ser
## alterado em runtime via `set_tree_detail()` (reconstrói só a vegetação).
var tree_detail: int = 1

## Especificações determinísticas das árvores (posição, espécie, escala…).
var _tree_specs: Array[Dictionary] = []
## Nó que agrupa as malhas da vegetação (recriado ao trocar o detalhe).
var _vegetation_root: Node3D

## Raio da copa (m) usado na checagem de colisão com edificações. Margem extra
## para garantir que NENHUMA parte da copa invada uma parede.
const TREE_CROWN_MARGIN := 0.45
## Distância mínima do tronco ao centro de um poste/semáforo/placa.
const TREE_CLEARANCE_POST := 1.6


func _build_vegetation() -> void:
	_tree_specs.clear()
	_rng.seed = 77113

	# 1) Posições candidatas, cada uma com o solo correto e o contexto.
	#    O "contexto" decide o porte e a espécie (canteiro ≠ praça ≠ quintal).
	# --- Canteiro central da avenida (grama, |z| ≈ 2,1) ---
	for p in ScenarioPlan.median_tree_positions():
		_add_tree_candidate(p, ScenarioPlan.CURB_H, 1.0, "median")
	# --- Praças de encerramento (extremidades da rua) ---
	for p in ScenarioPlan.plaza_tree_positions():
		_add_tree_candidate(p, ScenarioPlan.CURB_H, 1.05, "plaza")
	# --- Quintais frontais das casas (ENTRE a fachada e a calçada) ---
	#
	# A casa ocupa ±HOUSE_DEPTH/2 em torno do centro. O quintal frontal vai da
	# fachada (centro + front*HOUSE_DEPTH/2) até a calçada. Antes a árvore era
	# posicionada a apenas 0.55·FRONT_YARD do centro — DENTRO da casa. Agora o
	# centro do quintal é calculado explicitamente e a checagem de colisão
	# abaixo rejeita qualquer posição que ainda toque a construção.
	for lot in ScenarioPlan.lot_layout():
		if String(lot["kind"]) != "house":
			continue
		var frame := ScenarioPlan.house_frame(lot)
		var center := frame["center"] as Vector3
		var front := (lot["front"] as Vector2).normalized()
		var side := Vector2(-front.y, front.x)
		# Centro do quintal frontal: metade do caminho entre fachada e calçada.
		var yard_depth := ScenarioPlan.FRONT_YARD
		var facade_offset := ScenarioPlan.HOUSE_DEPTH * 0.5
		var yard_center := Vector2(center.x, center.z) + front * (facade_offset + yard_depth * 0.68)
		var offset := side * (_rng.randf_range(2.6, 3.6) * (1.0 if _rng.randf() < 0.5 else -1.0))
		var yard_pos := yard_center + offset
		# Quintal está no bloco (com relevo): base da árvore acompanha o terreno.
		var yard_gy := terrain.height_at(yard_pos) if terrain != null else 0.0
		_add_tree_candidate(yard_pos, yard_gy, _rng.randf_range(0.70, 0.90), "yard")
	# --- Praças verdes dos quadrantes (áreas livres, sem casas) ---
	for pr in ScenarioPlan.park_rects():
		for i in 6:
			var p := Vector2(
				_rng.randf_range(pr.position.x + 3.0, pr.end.x - 3.0),
				_rng.randf_range(pr.position.y + 3.0, pr.end.y - 3.0))
			# Sobre o relevo da praça: a base da árvore acompanha a colina.
			var gy := terrain.height_at(p) if terrain != null else 0.0
			_add_tree_candidate(p, gy, _rng.randf_range(0.85, 1.20), "park")

	_commit_vegetation()


## Registra uma árvore candidata, DESCARTANDO posições inválidas.
##
## Regras (item 6.2 do pedido):
##  • não pode intersectar o retângulo girado de nenhuma casa/edifício;
##  • não pode ficar sobre a pista, ciclovia ou dentro do cruzamento;
##  • não pode ficar em cima de poste/semáforo/placa;
##  • não pode estar fora dos limites do mapa.
## A checagem usa o RAIO DA COPA (não só o tronco), porque é a copa que invade
## as fachadas visualmente.
func _add_tree_candidate(p: Vector2, ground_y: float, scale_f: float, context: String) -> void:
	# Fora do mapa? (margem interna)
	if absf(p.x) > ScenarioPlan.HALF - 2.0 or absf(p.y) > ScenarioPlan.HALF - 2.0:
		return
	# Sobre a pista/calçada/ciclovia? Árvores só em grama, canteiro ou quintal.
	if _is_paved(p):
		return
	# Espécie e porte determinísticos.
	var species := _pick_species(context)
	var params := _tree_params(species, scale_f)
	# Checagem de oclusão contra edificações (usa raio da copa + margem).
	if _overlaps_building(p, params["crown_radius"] + TREE_CROWN_MARGIN):
		return
	# Checagem contra mobiliário urbano (postes, semáforos, placas).
	if _near_urban_furniture(p):
		return
	_tree_specs.append({
		"pos": p,
		"ground_y": ground_y,
		"species": species,
		"scale": scale_f,
		# Os PARÂMETROS geométricos NÃO são guardados: eles dependem do nível de
		# detalhe e são recalculados em `_add_tree_mesh()`. Guardar aqui faria a
		# reconstrução ao trocar de preset reaproveitar a geometria antiga.
		"phase": _rng.randf_range(0.0, TAU),
		"tilt": _rng.randf_range(-0.035, 0.035),
		"yaw": _rng.randf_range(0.0, TAU),
		"variant": _rng.randi_range(0, 3),
	})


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
	if az <= ScenarioPlan.AVE_WALK_W * 0.5 and ax >= ScenarioPlan.STREET_HALF:
		return true
	# Calçadas externas da avenida.
	if az >= ScenarioPlan.AVE_CARRIAGE_OUTER and az <= ScenarioPlan.AVE_HALF:
		return true
	# Cruzamento central (pista sobreposta).
	if az <= ScenarioPlan.AVE_HALF and ax <= ScenarioPlan.STREET_HALF:
		return true
	return false


## A posição do tronco (com raio de copa `radius`) intersecta alguma edificação?
##
## Cada casa é um retângulo girado (yaw). Testamos no referencial LOCAL da casa:
## giramos o ponto para o espaço local e comparamos com a meia-largura/profundidade
## acrescidas do raio da copa. É a mesma matemática usada para a colisão.
func _overlaps_building(p: Vector2, radius: float) -> bool:
	for lot in ScenarioPlan.lot_layout():
		var frame := ScenarioPlan.house_frame(lot)
		var c := frame["center"] as Vector3
		var yaw := float(frame["yaw"])
		var w := float(frame["width"])
		var d := float(frame["depth"])
		if String(lot["kind"]) == "building":
			w *= 0.92
			d *= 0.92
		# Ponto no referencial local da casa (inverso do yaw).
		var rel := p - Vector2(c.x, c.z)
		var ca := cos(-yaw)
		var sa := sin(-yaw)
		var lx := rel.x * ca - rel.y * sa
		var lz := rel.x * sa + rel.y * ca
		if absf(lx) <= w * 0.5 + radius and absf(lz) <= d * 0.5 + radius:
			return true
	return false


## Perto de um poste, semáforo ou placa (evita árvore atravessando o mastro).
func _near_urban_furniture(p: Vector2) -> bool:
	for spec in ScenarioPlan.lamp_specs():
		if p.distance_to(spec["pos"] as Vector2) < TREE_CLEARANCE_POST:
			return true
	for spec in ScenarioPlan.signal_specs():
		if p.distance_to(spec["pos"] as Vector2) < TREE_CLEARANCE_POST:
			return true
	for spec in ScenarioPlan.sign_specs():
		if p.distance_to(spec["pos"] as Vector2) < TREE_CLEARANCE_POST:
			return true
	return false


## Espécie por contexto (variedade controlada, identidade coerente).
func _pick_species(context: String) -> String:
	match context:
		"median":
			# Canteiro (só 6 m de largura): árvore esguia, copa estreita, para
			# não avançar sobre a pista nem sobre a ciclovia.
			return "slim" if _rng.randf() < 0.75 else "ornamental"
		"plaza":
			return "round" if _rng.randf() < 0.6 else "tall"
		"yard":
			return "ornamental" if _rng.randf() < 0.75 else "round"
		_:
			return ["round", "tall", "ornamental"][_rng.randi_range(0, 2)]


## Parâmetros geométricos da espécie (altura, copa, nº de lobos, segmentos).
##
## O nível de detalhe (`tree_detail`) escolhe a contagem de segmentos: o preset
## ALTO usa mais segmentos e mais lobos (silhueta mais rica); os presets
## inferiores mantêm a geometria anterior, mais leve.
func _tree_params(species: String, scale_f: float) -> Dictionary:
	var high := tree_detail >= 1
	# Presets baixos: geometria PRÓXIMA da anterior (custosa o bastante para
	# preservar o comportamento/custo de antes desta atualização).
	var seg_scale := 1.0 if high else 0.55
	var lobes_scale := 1.0 if high else 0.55
	var p := {
		"height": 2.6 * scale_f,
		"trunk_radius": 0.15 * scale_f,
		"crown_radius": 1.95 * scale_f,
		"crown_height": 1.35 * scale_f,
		"lobes": 4,
		"segments": 20,
		"rings": 11,
		"irregularity": 0.30,
	}
	match species:
		"tall":
			p["height"] = 4.1 * scale_f
			p["crown_radius"] = 1.55 * scale_f
			p["crown_height"] = 2.15 * scale_f
			p["lobes"] = 3
		"slim":
			# Copa estreita (cabe nos 3 m de grama do canteiro, com folga).
			p["height"] = 4.3 * scale_f
			p["crown_radius"] = 1.15 * scale_f
			p["crown_height"] = 2.35 * scale_f
			p["lobes"] = 3
			p["segments"] = 10
		"round":
			p["height"] = 2.9 * scale_f
			p["crown_radius"] = 2.15 * scale_f
			p["crown_height"] = 1.75 * scale_f
			p["lobes"] = 4
		"ornamental":
			p["height"] = 2.1 * scale_f
			p["crown_radius"] = 1.35 * scale_f
			p["crown_height"] = 1.25 * scale_f
			p["lobes"] = 3
	p["segments"] = maxi(6, int(round(float(p["segments"]) * seg_scale)))
	p["rings"] = maxi(4, int(round(float(p["rings"]) * seg_scale)))
	p["lobes"] = maxi(2, int(round(float(p["lobes"]) * lobes_scale)))
	return p


## Constrói as malhas da vegetação a partir de `_tree_specs`.
##
## Troncos e copas usam acumuladores separados por VARIANTE DE COR (poucos
## materiais compartilhados → poucas draw calls). As copas são commitadas com
## normais suavizadas para silhueta orgânica.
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
	# Semente própria e determinística: alternar o preset gráfico reconstrói a
	# vegetação EXATAMENTE com as mesmas formas (só muda a densidade).
	_rng.seed = 551_337

	var trunk_acc := ScenarioMesh.new()
	var crown_accs := {
		0: ScenarioMesh.new(), 1: ScenarioMesh.new(),
		2: ScenarioMesh.new(), 3: ScenarioMesh.new(),
	}
	for spec in _tree_specs:
		_add_tree_mesh(trunk_acc, crown_accs, spec)

	# Troncos: normais planas (estrutura com arestas).
	var trunk_mesh := trunk_acc.commit()
	if trunk_mesh != null and trunk_mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "Trees_Trunks"
		mi.mesh = trunk_mesh
		mi.material_override = kit.trunk
		_vegetation_root.add_child(mi)
		stats["draw_nodes"] += 1
		stats["triangles"] += trunk_mesh.get_faces().size() / 3

	# Copas: uma malha suavizada por variante de cor.
	var crown_mats := [kit.foliage_light, kit.foliage_mid, kit.foliage_dark, kit.foliage_olive]
	for v in 4:
		var acc: ScenarioMesh = crown_accs[v]
		if acc.is_empty():
			continue
		var mesh := acc.commit_smooth()
		var mi := MeshInstance3D.new()
		mi.name = "Trees_Crowns_%d" % v
		mi.mesh = mesh
		mi.material_override = crown_mats[v]
		_vegetation_root.add_child(mi)
		stats["draw_nodes"] += 1
		stats["triangles"] += mesh.get_faces().size() / 3


## Constrói a geometria de UMA árvore (tronco + copa de lobos orgânicos).
func _add_tree_mesh(trunk: ScenarioMesh, crowns: Dictionary, spec: Dictionary) -> void:
	var p: Vector2 = spec["pos"]
	var ground_y := float(spec["ground_y"])
	# Parâmetros geométricos recalculados com o nível de detalhe ATUAL.
	var params := _tree_params(String(spec["species"]), float(spec["scale"]))
	var phase := float(spec["phase"])
	var tilt := float(spec["tilt"])
	var yaw := float(spec["yaw"])
	var variant := int(spec["variant"])
	var h := float(params["height"])
	var cr := float(params["crown_radius"])
	var ch := float(params["crown_height"])
	var seg := int(params["segments"])
	var rings := int(params["rings"])
	var lobes := int(params["lobes"])
	var irregularity := float(params["irregularity"])

	# --- Tronco afunilado (base mais larga) ---
	var base := ground_y
	var trunk_r := float(params["trunk_radius"])
	# Inclinação discreta: desloca o topo do tronco um pouco (nunca "torto").
	var tilt_off := Vector3(cos(yaw) * tilt * h, 0.0, sin(yaw) * tilt * h)
	var trunk_top := Vector3(p.x, base + h, p.y) + tilt_off
	trunk.cylinder(Vector3(p.x, base + h * 0.5, p.y), trunk_r, h, 8 if tree_detail >= 1 else 6,
		trunk_r * 0.72)
	# Galhos: dois pequenos tubos saindo do topo do tronco (só no detalhe alto).
	if tree_detail >= 1:
		for b in 2:
			var ang := yaw + PI * float(b) + 0.6
			var tip := trunk_top + Vector3(cos(ang) * cr * 0.45, ch * 0.35, sin(ang) * cr * 0.45)
			var mid := trunk_top.lerp(tip, 0.5) + Vector3(0, 0.15, 0)
			trunk.tube(PackedVector3Array([trunk_top - Vector3(0, 0.5, 0), mid, tip]),
				func(t: float) -> float: return lerpf(trunk_r * 0.55, trunk_r * 0.22, t), 5)

	# --- Copa: CLUSTER de lobos orgânicos (nunca uma bola só) -------------
	#
	# A copa é montada como um aglomerado de N esferas deformadas de tamanhos
	# diferentes, distribuídas num padrão de "cacho" (mais juntas no topo).
	# A soma das silhuetas gera contorno irregular e "clumps" visíveis, em vez
	# de uma esfera lisa. Os lobos usam a MESMA malha por variante de cor.
	var crown_acc: ScenarioMesh = crowns[variant]
	var crown_base := Vector3(trunk_top.x, base + h * 0.78, trunk_top.z)
	var lob_r := cr * 0.60          # raio típico de cada lobo
	var lob_y := ch * 0.30          # espalhamento vertical dos lobos
	# Lobo central (o maior, define a massa principal).
	crown_acc.blob_organic(
		crown_base + Vector3(0, ch * 0.34, 0),
		lob_r * 1.16, Vector3(1.0, ch / cr * 0.92, 1.0), seg, rings,
		phase, irregularity, 0.6)
	# Lobos ao redor: anel inferior + anel superior, com jitter.
	var ring_count := maxi(3, lobes)
	for i in ring_count:
		var a := yaw + TAU * float(i) / float(ring_count) + _rng.randf_range(-0.25, 0.25)
		# Anel inferior: mais largo e mais baixo.
		var rr_low := cr * _rng.randf_range(0.58, 0.80)
		var off_low := Vector3(cos(a) * rr_low, _rng.randf_range(-0.25, 0.10) * lob_y,
			sin(a) * rr_low)
		crown_acc.blob_organic(
			crown_base + off_low + Vector3(0, ch * 0.16, 0),
			lob_r * _rng.randf_range(0.72, 0.94),
			Vector3(_rng.randf_range(0.95, 1.15), _rng.randf_range(0.80, 0.98),
				_rng.randf_range(0.95, 1.15)),
			maxi(8, int(seg * 0.55)), maxi(5, int(rings * 0.55)),
			phase + float(i) * 1.9, irregularity * 1.05, 0.5)
		# Anel superior (só alguns, para não virar "cogumelo").
		if i % 2 == 0:
			var rr_high := cr * _rng.randf_range(0.30, 0.48)
			var off_high := Vector3(cos(a + 0.7) * rr_high,
				ch * _rng.randf_range(0.48, 0.62), sin(a + 0.7) * rr_high)
			crown_acc.blob_organic(
				crown_base + off_high,
				lob_r * _rng.randf_range(0.62, 0.82),
				Vector3(1.0, 0.86, 1.0), maxi(8, int(seg * 0.5)),
				maxi(5, int(rings * 0.5)), phase + float(i) * 2.7,
				irregularity * 1.15, 0.45)

	stats["trees"] += 1


## Define o nível de detalhe da vegetação; reconstrói se mudou.
func set_tree_detail(detail: int) -> void:
	var d := 1 if detail >= 1 else 0
	if d == tree_detail:
		return
	tree_detail = d
	# Zera a contagem de árvores antes de reconstruir (as specs não mudam).
	stats["trees"] = 0
	_commit_vegetation()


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


# ----------------------------------------------------------- Semáforos ----

func _build_signals() -> void:
	var body := _m("signal_body", kit.signal_body)
	var pole := _m("pole", kit.pole)
	var red := _m("sig_red", kit.signal_red)
	var amber := _m("sig_amber", kit.signal_amber)
	var green := _m("sig_green", kit.signal_green)

	for spec in ScenarioPlan.signal_specs():
		var p: Vector2 = spec["pos"]
		var arm: Vector2 = spec["arm"]
		var face: Vector2 = spec["face"]
		var arm_len: float = spec["arm_len"]
		var gy := ScenarioPlan.CURB_H
		var pole_h := 5.4
		# Mastro.
		pole.cylinder(Vector3(p.x, gy + pole_h * 0.5, p.y), 0.15, pole_h, 6, 0.12)
		# Braço horizontal sobre a pista.
		var arm_mid := Vector3(p.x + arm.x * arm_len * 0.5, gy + pole_h - 0.1,
			p.y + arm.y * arm_len * 0.5)
		pole.box(arm_mid, Vector3(absf(arm.x) * arm_len + 0.14, 0.14,
			absf(arm.y) * arm_len + 0.14))
		# Caixa do semáforo pendurada na ponta do braço.
		var head_pos := Vector3(p.x + arm.x * (arm_len - 0.5), gy + pole_h - 0.9,
			p.y + arm.y * (arm_len - 0.5))
		body.box(head_pos, Vector3(0.42, 1.25, 0.42))
		# Três lentes na face voltada ao condutor.
		var f3 := Vector3(face.x, 0, face.y).normalized()
		var lens_center := head_pos + f3 * 0.22
		red.disc(lens_center + Vector3(0, 0.38, 0), 0.13, face, 12)
		amber.disc(lens_center + Vector3(0, 0.0, 0), 0.13, face, 12)
		green.disc(lens_center + Vector3(0, -0.38, 0), 0.13, face, 12)
		_add_collision_box(p, Vector2(0.32, 0.32), gy + pole_h, gy)
		stats["signals"] += 1


# -------------------------------------------------------------- Placas ----

func _build_signs() -> void:
	var pole := _m("sign_pole", kit.sign_pole)
	for spec in ScenarioPlan.sign_specs():
		var p: Vector2 = spec["pos"]
		var face: Vector2 = spec["face"]
		var kind := String(spec["kind"])
		var gy := _sign_ground_y(p)
		var pole_h := 2.4
		pole.cylinder(Vector3(p.x, gy + pole_h * 0.5, p.y), 0.045, pole_h, 5)
		var plate_y := gy + pole_h - 0.05
		match kind:
			"pare":
				# R-1: octógono vermelho (aproximado por disco) + tarja branca.
				var red := _m("sign_red", kit.sign_red)
				var white := _m("sign_white", kit.sign_white)
				red.disc(Vector3(p.x, plate_y, p.y), 0.42, face, 8)
				white.plate(Vector3(p.x, plate_y, p.y) + Vector3(face.x, 0, face.y) * 0.03,
					Vector2(0.62, 0.13), face, 0.02)
			"orientation":
				var blue := _m("sign_blue", kit.sign_blue)
				var white2 := _m("sign_white", kit.sign_white)
				blue.plate(Vector3(p.x, plate_y, p.y), Vector2(1.7, 0.42), face, 0.05)
				white2.plate(Vector3(p.x, plate_y, p.y) + Vector3(face.x, 0, face.y) * 0.04,
					Vector2(1.35, 0.1), face, 0.02)
			"pedestrian":
				var yellow := _m("sign_yellow", kit.sign_yellow)
				yellow.triangle_sign(Vector3(p.x, plate_y, p.y), 0.45, face)
			"speed30":
				var red2 := _m("sign_red", kit.sign_red)
				var white3 := _m("sign_white", kit.sign_white)
				red2.disc(Vector3(p.x, plate_y, p.y), 0.4, face, 16)
				white3.disc(Vector3(p.x, plate_y, p.y) + Vector3(face.x, 0, face.y) * 0.02,
					0.31, face, 16)
		_add_collision_box(p, Vector2(0.16, 0.16), gy + pole_h, gy)
		stats["signs"] += 1


## Altura do solo onde a placa é plantada: calçada (CURB_H) quando o ponto cai
## sobre uma laje elevada; gramado (0) caso contrário.
func _sign_ground_y(p: Vector2) -> float:
	var ax := absf(p.x)
	var az := absf(p.y)
	# Calçada da rua: |x| em [6,8] e fora da faixa da avenida.
	if ax >= 6.0 and ax <= 8.0 and az >= ScenarioPlan.AVE_HALF:
		return ScenarioPlan.CURB_H
	# Calçada externa da avenida: |z| em [13.6,16.1].
	if az >= ScenarioPlan.AVE_CARRIAGE_OUTER and az <= ScenarioPlan.AVE_HALF:
		return ScenarioPlan.CURB_H
	return 0.0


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
	"median_walk", "bike", "plaza", "mark_white", "mark_yellow", "path",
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
			# LOD por DISTÂNCIA (Visibility Range) nos objetos pequenos: some da
			# renderização a partir de ~150 m (o mapa tem 100 m, então quase
			# nunca some — é a margem de segurança para expansão futura).
			if VISIBILITY_RANGE_KEYS.has(String(key)):
				mi.visibility_range_end = 150.0
				mi.visibility_range_end_margin = 8.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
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


## Chaves de malha que recebem LOD por distância (Visibility Range). Objetos
## pequenos que somem a partir de ~150 m — margem para expansão da cidade.
const VISIBILITY_RANGE_KEYS := ["sign_pole", "sign_red", "sign_white",
	"sign_blue", "sign_green", "sign_yellow", "mark_white", "mark_yellow"]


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