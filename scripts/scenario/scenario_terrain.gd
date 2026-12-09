extends RefCounted
class_name ScenarioTerrain
## Relevo REAL (com colisão) do cenário experimental de 100 × 100 m.
##
## Modelo "graded terrain" (como uma cidade de verdade):
##  • As VIAS, CALÇADAS, CANTEIRO e PRAÇAS de encerramento são o piso
##    GRADUADO — permanecem planas em y=0 (referência de nível da rua).
##  • Os QUADRANTES (blocos) recebem relevo suave (colinas ≤ ~1,8 m). Na BORDA
##    do bloco o terreno encontra a CALÇADA na cota do topo dela (CURB_H), de
##    modo que o gramado do quintal fica FLUSH com o cimento (sem degrau nem
##    fresta de grama sob a calçada); da borda para dentro, sobe as colinas.
##  • Cada CASA fica sobre uma PLATAFORMA plana (pad) na altura local do
##    relevo; a fundação desce até o chão. Nada flutua.
##
## Inclinação sempre < ~30°, bem abaixo do `floor_max_angle` (46°), então tudo
## é caminhável.
##
## FONTE ÚNICA de altura: a MALHA do terreno, a COLISÃO (`ConcavePolygonShape3D`)
## e o posicionamento de árvores/casas consultam `height_at()`.

## Passo da grade da malha/colisão (m). 2 m dá boa suavidade com poucos tris.
const CELL := 2.0
## Altura máxima do relevo (m) — colina suave, não serra.
const MAX_HEIGHT := 1.8
## Distância (m) da borda do bloco (junto à via) até a altura plena.
const EDGE_RAMP := 3.0
## Largura (m) da transição entre a plataforma da casa e o relevo ao redor.
const PAD_BLEND := 1.6
## Folga abaixo do solo no perímetro da malha (evita costura com o gramado).
const SKIRT := 0.08
## Rebaixo da borda do bloco em relação ao topo da calçada (m). Evita que a
## malha do terreno fique EXATAMENTE coplanar com a laje de concreto na borda
## do quarteirão (z-fighting com aparência de faixa de grama).
const EDGE_SINK := 0.012

## Blocos (quadrantes) que recebem relevo. Os corredores viários ficam planos.
var blocks: Array[Rect2] = []
## Plataformas das casas/edifícios: {center: Vector2, hx, hz, yaw, h}.
var pads: Array[Dictionary] = []


## Constrói o relevo a partir dos quadrantes (blocos) e dos lotes (casas).
static func build(plan_blocks: Array[Rect2], lots: Array = []) -> ScenarioTerrain:
	var t := ScenarioTerrain.new()
	t.blocks = plan_blocks
	for lot in lots:
		var frame := ScenarioPlan.house_frame(lot)
		var c := frame["center"] as Vector3
		var center := Vector2(c.x, c.z)
		var w := float(frame["width"])
		var d := float(frame["depth"])
		if String(lot.get("kind", "house")) == "building":
			w *= 0.92
			d *= 0.92
		var h := t._block_height(center)
		t.pads.append({
			"center": center, "hx": w * 0.5 + 0.4, "hz": d * 0.5 + 0.4,
			"yaw": float(frame["yaw"]), "h": h,
		})
	return t


# ------------------------------------------------------------ Altura ------

## Altura do relevo (m) num ponto XZ. 0 nos corredores viários (piso graduado).
func height_at(p: Vector2) -> float:
	if _in_corridor(p):
		return 0.0
	var h := _block_height(p)
	for pad in pads:
		var inf := _pad_influence(p, pad)
		if inf > 0.0:
			h = lerpf(h, float(pad["h"]), inf)
	return clampf(h, 0.0, MAX_HEIGHT)


## Altura do terreno (m) incluindo o piso graduado das vias (=0).
## Alias de `height_at` para clareza nos consumidores.
func ground_at(p: Vector2) -> float:
	return height_at(p)


## Normal aproximada do terreno (para alinhar objetos).
func normal_at(p: Vector2) -> Vector3:
	var e := 0.75
	var hl := height_at(p - Vector2(e, 0.0))
	var hr := height_at(p + Vector2(e, 0.0))
	var hd := height_at(p - Vector2(0.0, e))
	var hu := height_at(p + Vector2(0.0, e))
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


## Altura do relevo num bloco, com rampa suave nas bordas (junto à via).
##
## IMPORTANTE: na BORDA do bloco (junto à calçada) a altura é `CURB_H` (o topo
## da calçada), NÃO 0. Assim o quintal/gramado fica FLUSH com o cimento da
## calçada (mesma cota de calçada), sem degrau nem fresta de grama aparecendo
## "embaixo" do concreto. Da borda para dentro, sobe as colinas.
func _block_height(p: Vector2) -> float:
	var q := _block_of(p)
	if q.size == Vector2.ZERO:
		return ScenarioPlan.CURB_H
	var dx := minf(p.x - q.position.x, q.end.x - p.x)
	var dz := minf(p.y - q.position.y, q.end.y - p.y)
	var d_edge := minf(dx, dz)
	var edge := smoothstep(0.0, EDGE_RAMP, d_edge)
	return (ScenarioPlan.CURB_H - EDGE_SINK) + _hill(p) * edge


## Campo de colinas suave (ruído de valor de baixa frequência). A amplitude é
## limitada para que `CURB_H + hill ≤ MAX_HEIGHT` (a cota máxima total).
func _hill(p: Vector2) -> float:
	var n := _vnoise(p * 0.055)
	var n2 := _vnoise(p * 0.13 + Vector2(31.0, 17.0))
	var amp := maxf(0.0, MAX_HEIGHT - ScenarioPlan.CURB_H)
	return (0.30 + 0.70 * n) * (0.75 + 0.25 * n2) * amp * 0.92


## Influência (0..1) de uma plataforma de casa num ponto (1 = platô plano).
func _pad_influence(p: Vector2, pad: Dictionary) -> float:
	var rel := p - (pad["center"] as Vector2)
	var yaw := float(pad["yaw"])
	var ca := cos(-yaw)
	var sa := sin(-yaw)
	var lx := rel.x * ca - rel.y * sa
	var lz := rel.x * sa + rel.y * ca
	var dx := float(pad["hx"]) - absf(lx)
	var dz := float(pad["hz"]) - absf(lz)
	var inside := minf(dx, dz)
	if inside >= PAD_BLEND:
		return 1.0
	if inside <= -PAD_BLEND:
		return 0.0
	return smoothstep(-PAD_BLEND, PAD_BLEND, inside)


## Ponto dentro de algum corredor viário (piso graduado plano)?
func _in_corridor(p: Vector2) -> bool:
	var ax := absf(p.x)
	var az := absf(p.y)
	if ax <= ScenarioPlan.STREET_HALF and az <= ScenarioPlan.STREET_ASPHALT_END:
		return true
	if az <= ScenarioPlan.AVE_HALF:
		return true
	if ax <= ScenarioPlan.STREET_HALF and az >= ScenarioPlan.STREET_ASPHALT_END:
		return true
	return false


## Bloco (quadrante) que contém o ponto (Rect2 vazio se nenhum).
func _block_of(p: Vector2) -> Rect2:
	for q in blocks:
		if q.has_point(p):
			return q
	return Rect2()


# ---------------------------------------------------------- Ruído 2D ------

static func _hash(xi: int, yi: int) -> float:
	var h: int = xi * 374761393 + yi * 668265263 + 1442695041
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777215.0


## Ruído de valor 2D suave (bicúbico) — determinístico.
static func _vnoise(p: Vector2) -> float:
	var xi := int(floor(p.x))
	var yi := int(floor(p.y))
	var fx := p.x - float(xi)
	var fy := p.y - float(yi)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var a := _hash(xi, yi)
	var b := _hash(xi + 1, yi)
	var c := _hash(xi, yi + 1)
	var d := _hash(xi + 1, yi + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


# -------------------------------------------------- Malha + colisão ------

## Gera, para cada bloco, uma malha de terreno + os dados de colisão.
func build_patches() -> Array:
	var out: Array = []
	for pr in blocks:
		out.append(_build_patch(pr))
	return out


func _build_patch(pr: Rect2) -> Dictionary:
	var nx := int(ceil(pr.size.x / CELL)) + 1
	var nz := int(ceil(pr.size.y / CELL)) + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for iz in nz:
		for ix in nx:
			var x := minf(pr.position.x + float(ix) * CELL, pr.end.x)
			var z := minf(pr.position.y + float(iz) * CELL, pr.end.y)
			var p := Vector2(x, z)
			var h := height_at(p)
			# Borda do bloco: o terreno encontra a calçada na MESMA cota do topo
			# dela (CURB_H). Assim o gramado fica flush com o concreto, sem
			# degrau e sem fresta de grama sob a calçada.
			var dx := minf(x - pr.position.x, pr.end.x - x)
			var dz := minf(z - pr.position.y, pr.end.y - z)
			# O terreno encontra a calçada na cota do topo dela. Fica alguns
			# milímetros ABAIXO para não ser coplanar com a laje da calçada
			# (mesma cota = z-fighting: faixas de grama piscando sob o
			# concreto na borda do bloco).
			if minf(dx, dz) < 0.01:
				h = ScenarioPlan.CURB_H - EDGE_SINK
			verts.append(Vector3(x, h, z))
			normals.append(normal_at(p))
			uvs.append(Vector2(x, z) * 0.25)
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var faces := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		faces.append(verts[idx[i]])
		faces.append(verts[idx[i + 1]])
		faces.append(verts[idx[i + 2]])
	return {"mesh": mesh, "faces": faces, "rect": pr}