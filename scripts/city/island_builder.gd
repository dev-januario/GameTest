extends RefCounted
class_name IslandBuilder
## Define o contorno IRREGULAR da ilha onde a cidade é construída.
##
## A cidade deixa de ser um retângulo: o litoral oeste/norte/sul ganha baías,
## penínsulas e enseadas (curvas suaves geradas por ruído senoidal com a
## semente do mundo). O lado LESTE permanece a grande praia reta já existente
## (coast.rect), por isso a ilha termina na borda interna do mar, incluindo a
## faixa de areia.
##
## Fonte única de verdade: `CityMapData.island` guarda o polígono (uso em
## geração) e uma grade booleana de ocupação (consulta O(1) em runtime, para
## is_water/water_depth). Todos os sistemas (vias, quadras, POIs, chão,
## streaming, mapa) consultam a MESMA máscara — sem estrutura paralela.

## Resolução da grade de ocupação (m por célula). 12,5 m dá ~400x400 células
## (160 kB) e boa fidelidade no contorno sem custo perceptível.
const GRID_CELL := 12.5

## Margem máxima (m) que o mar "entra" no mapa em cada lado irregular.
const EDGE_MAX_INSET := 620.0
## Margem mínima (m) para o litoral não encostar na borda jogável.
const EDGE_MIN_INSET := 60.0
## Faixa de oceano (m) que cerca a ilha nos lados oeste/norte/sul. Garante que
## a cidade seja uma ILHA de verdade (mar em volta), não um recorte no canto.
const OCEAN_MARGIN := 240.0


static func build(cfg: CityConfig, data: CityMapData) -> void:
	var b := data.bounds()
	# Terra firme já descontando o litoral leste (praia + mar).
	var land := WaterBuilder.new().land_rect(data)
	# A ilha inclui a praia: termina na borda interna do mar.
	var east_x := b.end.x - cfg.sea_depth
	var rng := RandomNumberGenerator.new()
	rng.seed = cfg.seed_value + 3131

	# Parâmetros de ruído por lado (determinísticos).
	var w_a := rng.randf_range(210.0, 380.0)
	var w_f1 := rng.randf_range(0.9, 1.7)
	var w_f2 := rng.randf_range(2.1, 3.4)
	var w_ph := rng.randf() * TAU
	var s_a := rng.randf_range(170.0, 320.0)
	var s_f1 := rng.randf_range(0.8, 1.5)
	var s_ph := rng.randf() * TAU
	var n_a := rng.randf_range(170.0, 320.0)
	var n_f1 := rng.randf_range(0.8, 1.5)
	var n_ph := rng.randf() * TAU

	var poly := PackedVector2Array()
	# Bordas com margem de oceano (a ilha flutua no mar, não encosta na borda).
	var west := land.position.x + OCEAN_MARGIN
	var south := land.position.y + OCEAN_MARGIN
	var north := land.end.y - OCEAN_MARGIN

	# Perímetro em ordem anti-horária e SEM auto-interseção. Os recuos de cada
	# lado usam sin(t*PI), que vale ZERO nas pontas: assim os quatro cantos são
	# compartilhados exatamente e o contorno fecha limpo (baías no meio de cada
	# lado, nunca "borboleta"). Ordem: OESTE → NORTE → LESTE → SUL.

	# --- Lado OESTE (de sul para norte) ----------------------------------
	var steps_w := 18
	for i in steps_w + 1:
		var t := float(i) / float(steps_w)
		var z := lerpf(south, north, t)
		var inset := (w_a * (0.6 + 0.4 * sin(t * PI * w_f1 + w_ph)) \
			+ 40.0 * sin(t * PI * w_f2 + w_ph * 1.7)) * sin(t * PI)
		inset = clampf(inset, 0.0, EDGE_MAX_INSET)
		if i == 0 or i == steps_w:
			inset = 0.0
		poly.append(Vector2(west + inset, z))

	# --- Lado NORTE (de oeste para leste) --------------------------------
	var steps_n := 14
	for i in range(1, steps_n + 1):
		var t := float(i) / float(steps_n)
		var x := lerpf(west, east_x, t)
		var inset := n_a * sin(t * PI) * (0.6 + 0.4 * sin(t * PI * n_f1 + n_ph))
		inset = clampf(inset, 0.0, EDGE_MAX_INSET)
		if i == steps_n:
			inset = 0.0
		poly.append(Vector2(x, north - inset))

	# --- Lado LESTE (de norte para sul) — praia reta ---------------------
	var steps_e := 10
	for i in range(1, steps_e + 1):
		var t := float(i) / float(steps_e)
		poly.append(Vector2(east_x, lerpf(north, south, t)))

	# --- Lado SUL (de leste para oeste) ----------------------------------
	var steps_s := 14
	for i in range(1, steps_s + 1):
		var t := float(i) / float(steps_s)
		var x := lerpf(east_x, west, t)
		var inset := s_a * sin(t * PI) * (0.6 + 0.4 * sin(t * PI * s_f1 + s_ph))
		inset = clampf(inset, 0.0, EDGE_MAX_INSET)
		if i == steps_s:
			inset = 0.0
		poly.append(Vector2(x, south + inset))

	# Remove pontos duplicados consecutivos (arestas de comprimento zero).
	var clean := PackedVector2Array()
	for p in poly:
		if clean.is_empty() or clean[clean.size() - 1].distance_to(p) > 0.5:
			clean.append(p)
	if clean.size() >= 2 and clean[0].distance_to(clean[clean.size() - 1]) < 0.5:
		clean.remove_at(clean.size() - 1)

	# --- Grade de ocupação ----------------------------------------------
	var gx := int(ceil(b.size.x / GRID_CELL))
	var gz := int(ceil(b.size.y / GRID_CELL))
	var grid := PackedByteArray()
	grid.resize(gx * gz)
	var area := 0.0
	for cz in gz:
		for cx in gx:
			var p := Vector2(
				b.position.x + (cx + 0.5) * GRID_CELL,
				b.position.y + (cz + 0.5) * GRID_CELL)
			if _point_in_polygon(p, clean):
				grid[cz * gx + cx] = 1
				area += GRID_CELL * GRID_CELL

	data.island = {
		"polygon": clean,
		"grid": grid,
		"grid_origin": b.position,
		"grid_cell": GRID_CELL,
		"grid_w": gx,
		"grid_h": gz,
		"area_m2": area,
		"east_x": east_x,
	}


## Teste ponto-em-polígono (ray casting). `poly` é o contorno da ilha.
static func _point_in_polygon(p: Vector2, poly: PackedVector2Array) -> bool:
	var n := poly.size()
	if n < 3:
		return false
	var inside := false
	var j := n - 1
	for i in n:
		var pi := poly[i]
		var pj := poly[j]
		if ((pi.y > p.y) != (pj.y > p.y)) \
				and (p.x < (pj.x - pi.x) * (p.y - pi.y) / (pj.y - pi.y) + pi.x):
			inside = not inside
		j = i
	return inside


## True se o ponto está sobre a terra da ilha (grade O(1)).
static func contains(island: Dictionary, point: Vector2) -> bool:
	if island.is_empty():
		return true
	var origin: Vector2 = island.get("grid_origin", Vector2.ZERO)
	var cell: float = float(island.get("grid_cell", GRID_CELL))
	var gw: int = int(island.get("grid_w", 0))
	var gh: int = int(island.get("grid_h", 0))
	if gw <= 0 or gh <= 0:
		return true
	var cx := int(floor((point.x - origin.x) / cell))
	var cz := int(floor((point.y - origin.y) / cell))
	if cx < 0 or cz < 0 or cx >= gw or cz >= gh:
		return false
	var grid: PackedByteArray = island["grid"]
	return grid[cz * gw + cx] == 1


## Extensão X de terra (min, max) em uma linha Z, amostrando a grade.
## Devolve Vector2(INF, -INF) quando não há terra nessa faixa.
static func x_extent_at_z(island: Dictionary, z: float) -> Vector2:
	return x_run_at_z(island, z)


## Maior trecho CONTÍGUO de terra em uma linha Z: Vector2(x0, x1).
## Usado para recortar vias horizontais sem atravessar baías de mar.
static func x_run_at_z(island: Dictionary, z: float) -> Vector2:
	if island.is_empty():
		return Vector2(INF, -INF)
	var origin: Vector2 = island.get("grid_origin", Vector2.ZERO)
	var cell: float = float(island.get("grid_cell", GRID_CELL))
	var gw: int = int(island.get("grid_w", 0))
	var gh: int = int(island.get("grid_h", 0))
	var cz := int(floor((z - origin.y) / cell))
	if cz < 0 or cz >= gh:
		return Vector2(INF, -INF)
	var grid: PackedByteArray = island["grid"]
	var base := cz * gw
	var best_x0 := INF
	var best_x1 := -INF
	var cx := 0
	while cx < gw:
		if grid[base + cx] == 0:
			cx += 1
			continue
		var start := cx
		while cx < gw and grid[base + cx] == 1:
			cx += 1
		var x0 := origin.x + start * cell
		var x1 := origin.x + cx * cell
		if x1 - x0 > best_x1 - best_x0:
			best_x0 = x0
			best_x1 = x1
	if best_x0 == INF:
		return Vector2(INF, -INF)
	return Vector2(best_x0, best_x1)


## Extensão Z de terra (min, max) em uma coluna X, amostrando a grade.
## Devolve Vector2(INF, -INF) quando não há terra nessa coluna.
static func z_extent_at_x(island: Dictionary, x: float) -> Vector2:
	return z_run_at_x(island, x)


## Maior trecho CONTÍGUO de terra em uma coluna X: Vector2(z0, z1).
## Usado para recortar vias verticais sem atravessar baías de mar.
static func z_run_at_x(island: Dictionary, x: float) -> Vector2:
	if island.is_empty():
		return Vector2(INF, -INF)
	var origin: Vector2 = island.get("grid_origin", Vector2.ZERO)
	var cell: float = float(island.get("grid_cell", GRID_CELL))
	var gw: int = int(island.get("grid_w", 0))
	var gh: int = int(island.get("grid_h", 0))
	var cx := int(floor((x - origin.x) / cell))
	if cx < 0 or cx >= gw:
		return Vector2(INF, -INF)
	var grid: PackedByteArray = island["grid"]
	var best_z0 := INF
	var best_z1 := -INF
	var cz := 0
	while cz < gh:
		if grid[cz * gw + cx] == 0:
			cz += 1
			continue
		var start := cz
		while cz < gh and grid[cz * gw + cx] == 1:
			cz += 1
		var z0 := origin.y + start * cell
		var z1 := origin.y + cz * cell
		if z1 - z0 > best_z1 - best_z0:
			best_z0 = z0
			best_z1 = z1
	if best_z0 == INF:
		return Vector2(INF, -INF)
	return Vector2(best_z0, best_z1)


## Centro do bbox do polígono da ilha (ou Vector2.ZERO se vazio).
static func center(island: Dictionary) -> Vector2:
	if island.is_empty():
		return Vector2.ZERO
	var poly: PackedVector2Array = island.get("polygon", PackedVector2Array())
	if poly.size() < 1:
		return Vector2.ZERO
	var bb := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		bb = bb.expand(p)
	return bb.get_center()


## True se a coluna X tem alguma terra.
static func column_has_land(island: Dictionary, x: float) -> bool:
	var e := z_extent_at_x(island, x)
	return e.x != INF


## True se a linha Z tem alguma terra.
static func row_has_land(island: Dictionary, z: float) -> bool:
	var e := x_extent_at_z(island, z)
	return e.x != INF


## Recorta o rio para que ele exista apenas sobre a ilha. Cada faixa do rio é
## um retângulo fino (largura ~rio) ao longo de Z; descartamos as faixas cujo
## centro cai fora da terra (mar) e limitamos X à extensão de terra daquela
## altura. Assim o rio não "entra" no oceano nas bordas irregulares da ilha.
static func clip_river_to_island(data: CityMapData) -> void:
	if data.island.is_empty():
		return
	if data.river.is_empty() or not bool(data.river.get("enabled", false)):
		return
	var kept: Array[Rect2] = []
	for water in data.river.get("water_rects", []):
		var r: Rect2 = water
		var zc := r.get_center().y
		var ext := x_extent_at_z(data.island, zc)
		if ext.x == INF:
			continue
		if not contains(data.island, Vector2(r.get_center().x, zc)):
			continue
		var new_x0 := maxf(r.position.x, ext.x)
		var new_x1 := minf(r.end.x, ext.y)
		if new_x1 - new_x0 < 4.0:
			continue
		kept.append(Rect2(Vector2(new_x0, r.position.y),
			Vector2(new_x1 - new_x0, r.size.y)))
	data.river["water_rects"] = kept