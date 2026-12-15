extends RefCounted
class_name ScenarioPlan
## Planta do cenário experimental da v0.7.0 — FONTE ÚNICA das medidas.
##
## Este arquivo não desenha nada: só descreve a geometria em números, para que
## o construtor (`ScenarioBuilder`), os testes (`validate_scenario`) e qualquer
## consulta futura concordem exatamente sobre onde fica cada coisa.
##
## ESCALA: 1 unidade Godot = 1 metro. O cenário ocupa exatamente 100 × 100 m
## (x e z de -50 a +50). A avenida principal corre no eixo X (leste-oeste) e a
## rua residencial no eixo Z (norte-sul), cruzando-se em (0,0).
##
## SEÇÃO TRANSVERSAL DA RUA (4 faixas × 3 m = 12 m de pista + 2 calçadas × 2 m):
##   calçada | estacion. | circulação | circulação | estacion. | calçada
##   x: [-8,-6] | [-6,-3] | [-3,0] | [0,3] | [3,6] | [6,8]
##
## SEÇÃO TRANSVERSAL DA AVENIDA (6 faixas × 3 m = 18 m + canteiro + ciclovias):
##   calçada | estacion. | circ. | circ. | ciclovia | canteiro | ciclovia | ...
##   z: 16.1 ← 13.6 ← 4.6 ← 3.0 → 0 → 3.0 → 4.6 → 13.6 → 16.1

# ---------------------------------------------------------------- Escala ---

const SIZE := 100.0
const HALF := SIZE * 0.5

## Ponto de nascimento do jogador (calçada leste da rua, olhando ao cruzamento).
const SPAWN := Vector3(7.0, 0.75, 26.0)

# ------------------------------------------------- Rua residencial (eixo Z) --

const STREET_LANE_W := 3.0
const STREET_LANES := 4
const STREET_ASPHALT_W := 12.0            # 4 × 3 m
const STREET_ASPHALT_HALF := 6.0
const STREET_SIDEWALK_W := 2.0
const STREET_HALF := 8.0                  # pista + calçada de um lado
## O asfalto reto vai até aqui; além disso começa a praça de encerramento.
const STREET_ASPHALT_END := 46.0
const STREET_PARKING_W := 3.0
const STREET_CIRC_W := 3.0

# ------------------------------------------------- Avenida principal (eixo X) --

const AVE_LANE_W := 3.0
const AVE_LANES_PER_SIDE := 3
const AVE_CARRIAGE_W := 9.0               # 3 × 3 m por sentido
const AVE_MEDIAN_W := 6.0
const AVE_MEDIAN_HALF := AVE_MEDIAN_W * 0.5           # 3.0
const AVE_BIKE_W := 1.6
const AVE_SIDEWALK_W := 2.5
const AVE_WALK_W := 2.4                   # calçada central dentro do canteiro
const AVE_BIKE_INNER := AVE_MEDIAN_HALF                # 3.0
const AVE_BIKE_OUTER := AVE_MEDIAN_HALF + AVE_BIKE_W   # 4.6
const AVE_CARRIAGE_INNER := AVE_BIKE_OUTER             # 4.6
const AVE_CARRIAGE_OUTER := AVE_BIKE_OUTER + AVE_CARRIAGE_W  # 13.6
const AVE_HALF := AVE_CARRIAGE_OUTER + AVE_SIDEWALK_W        # 16.1
const AVE_END := HALF

# ------------------------------------------------------------- Alturas -----

const GROUND_Y := 0.0
const ROAD_Y := 0.02          # topo do asfalto (acima da grama)
const MARK_Y := 0.045         # pintura sobre o asfalto
const CURB_H := 0.15          # altura do meio-fio / calçada / canteiro
const WALL_H := 4.0           # altura do paredão de contenção
const WALL_T := 1.0           # espessura do paredão

# ------------------------------------------------ Meio-fio e sarjeta -------
#
# O meio-fio é um VOLUME de concreto, não uma faixa pintada. O perfil
# transversal (ver `curb_profile()`) é, do asfalto para a calçada:
#
#   SARJETA (pano de concreto) → FACE do meio-fio → CHANFRO → TOPO
#
# A sarjeta ocupa parte da PISTA (o asfalto cede `GUTTER_W` metros na borda),
# e o topo do meio-fio ocupa parte da CALÇADA (`CURB_W` metros). Assim a
# largura total de pista + calçada NÃO muda — só a divisão de materiais.

## Largura do pano de sarjeta, medida DENTRO da pista (m).
const GUTTER_W := 0.35
## Rebaixo da sarjeta junto ao pé do meio-fio (m). Dá a "calha" que conduz a
## água ao longo da guia até a boca de lobo.
const GUTTER_DIP := 0.018
## Largura do topo do meio-fio, medida DENTRO da calçada (m).
const CURB_W := 0.20
## Inclinação da face do meio-fio: quanto o topo recua em relação ao pé (m).
## Evita a face perfeitamente vertical ("plástica") de meio-fios reais.
const CURB_BATTER := 0.028
## Chanfro do canto superior (m): arredonda a aresta viva do concreto.
const CURB_CHAMFER := 0.022
## Espaçamento das juntas de dilatação no topo do meio-fio (m).
const CURB_JOINT_SPACING := 1.8
## Largura da junta de dilatação (m).
const CURB_JOINT_W := 0.016

## Raio da concordância (curva) nas esquinas do cruzamento (m).
##
## As quatro esquinas deixam de ser cantos vivos de 90° e passam a ter um
## ARCO tangente às duas guias (rua e avenida). O arco é a fonte única da
## geometria de esquina: o meio-fio, o pano de sarjeta, a laje de calçada e a
## colisão derivam todos dele.
const CORNER_RADIUS := 1.2
## Número de segmentos retos que aproximam cada arco de esquina.
const CORNER_SEGMENTS := 12

# ------------------------------------------------ Drenagem urbana ---------

## Boca de lobo: comprimento ao longo da guia (m).
const DRAIN_LEN := 0.80
## Boca de lobo: largura transversal (da face do meio-fio para dentro da
## sarjeta, m). Precisa caber DENTRO do pano de sarjeta (`GUTTER_W`), senão
## o bocal avança sobre o asfalto.
const DRAIN_SPAN := 0.30
## Profundidade visual da caixa (m), medida a partir do TOPO da caixa (que
## fica no pano de sarjeta, y = ROAD_Y - GUTTER_DIP). Precisa deixar o FUNDO
## da caixa ACIMA do plano visual do gramado (`GROUND_Y - 0.10`); se ficar
## abaixo, o gramado fica mais próximo da câmera e aparece dentro do bocal.
## Com topo em 0.002 e profundidade 0.09, o fundo fica em -0.088 (> -0.10).
const DRAIN_DEPTH := 0.09
## Moldura de concreto em volta do bocal (m).
const DRAIN_FRAME := 0.10
## Altura das barras da grade (m).
const DRAIN_BAR_H := 0.045
## Número de barras da grade.
const DRAIN_BARS := 6
## Afastamento mínimo de uma boca de lobo em relação a esquinas/cruzamentos
## (m) — precisa sobrar calçada e faixa de pedestres.
const DRAIN_EDGE_CLEAR := 2.2
## Espaçamento máximo entre dispositivos num trecho extenso (m).
## Cada trecho é medido entre dois pontos de captação OBRIGATÓRIOS
## (junto à esquina e junto à praça/limite), não através do
## cruzamento — o cruzamento tem bocas nas quatro esquinas.
const DRAIN_SPACING := 24.0

# ------------------------------------------------------------ Lotes --------

const HOUSE_DEPTH := 8.0
const FRONT_YARD := 4.0
const LOT_BACK_YARD := 2.0
const LOT_DEPTH := FRONT_YARD + HOUSE_DEPTH + LOT_BACK_YARD   # 14.0

const STREET_ROW_INNER := STREET_HALF                 # 8.0
const STREET_ROW_OUTER := STREET_HALF + LOT_DEPTH     # 22.0
const AVE_ROW_INNER := AVE_HALF                       # 16.1
const AVE_ROW_OUTER := AVE_HALF + LOT_DEPTH           # 30.1

# ------------------------------------------------------------ API ----------

static func bounds_rect() -> Rect2:
	return Rect2(Vector2(-HALF, -HALF), Vector2(SIZE, SIZE))


## Layout de todos os lotes residenciais.
static func lot_layout() -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	var qi := 0
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			# --- Fileira da RUA RESIDENCIAL (frente voltada para x=0) ---
			var z_start := AVE_HALF
			var z_end := HALF
			var n_street := 3
			var w_street := (z_end - z_start) / float(n_street)
			for i in n_street:
				var zc := sz * (z_start + w_street * (float(i) + 0.5))
				var x_in := sx * STREET_ROW_INNER
				var x_out := sx * STREET_ROW_OUTER
				var rect := Rect2(
					Vector2(minf(x_in, x_out), zc - w_street * 0.5),
					Vector2(LOT_DEPTH, w_street))
				lots.append({
					"rect": rect,
					"front": Vector2(-sx, 0.0),
					"front_edge": Vector2(x_in, zc),
					"width": w_street,
					"kind": "house",
					"quadrant": qi,
					"index": lots.size(),
				})
			# --- Fileira da AVENIDA (frente voltada para z=0) ---
			var x_start := STREET_ROW_OUTER
			var x_end := HALF
			var n_ave := 2
			var w_ave := (x_end - x_start) / float(n_ave)
			for i in n_ave:
				var xc := sx * (x_start + w_ave * (float(i) + 0.5))
				var z_in := sz * AVE_ROW_INNER
				var z_out := sz * AVE_ROW_OUTER
				var rect2 := Rect2(
					Vector2(xc - w_ave * 0.5, minf(z_in, z_out)),
					Vector2(w_ave, LOT_DEPTH))
				lots.append({
					"rect": rect2,
					"front": Vector2(0.0, -sz),
					"front_edge": Vector2(xc, z_in),
					"width": w_ave,
					"kind": ("building" if i == 1 else "house"),
					"quadrant": qi,
					"index": lots.size(),
				})
			qi += 1
	return lots


## Praça verde no miolo de cada quadrante (sem frente de rua).
static func park_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var x0 := sx * STREET_ROW_OUTER
			var x1 := sx * HALF
			var z0 := sz * AVE_ROW_OUTER
			var z1 := sz * HALF
			out.append(Rect2(
				Vector2(minf(x0, x1), minf(z0, z1)),
				Vector2(absf(x1 - x0), absf(z1 - z0))))
	return out


## Transformação (centro + yaw) de uma casa a partir do lote.
## A casa é autorada com a FRENTE em -Z local; `yaw` gira -Z para a via.
static func house_frame(lot: Dictionary) -> Dictionary:
	var front: Vector2 = lot["front"]
	var edge: Vector2 = lot["front_edge"]
	var center2: Vector2 = edge - front * (FRONT_YARD + HOUSE_DEPTH * 0.5)
	var yaw := atan2(-front.x, -front.y)
	var width: float = maxf(4.0, float(lot["width"]) - 1.6)
	return {
		"center": Vector3(center2.x, 0.0, center2.y),
		"yaw": yaw,
		"width": width,
		"depth": HOUSE_DEPTH,
	}


## Pegada (retângulo no plano XZ) da casa ou do edifício de um lote — a mesma
## largura/profundidade que o construtor usa (edifícios = 92 % do lote). As
## frentes são alinhadas aos eixos, então a pegada é um Rect2.
static func building_footprint(lot: Dictionary) -> Rect2:
	var frame := house_frame(lot)
	var scale := 0.92 if String(lot.get("kind", "")) == "building" else 1.0
	var w := float(frame["width"]) * scale
	var d := float(frame["depth"]) * scale
	var front: Vector2 = lot["front"]
	var size := Vector2(w, d) if absf(front.y) >= absf(front.x) else Vector2(d, w)
	var c: Vector3 = frame["center"]
	return Rect2(Vector2(c.x, c.z) - size * 0.5, size)


## Árvores do canteiro central (nas FAIXAS DE GRAMA, z = ±2,1).
##
## Antes as árvores ficavam em z = 0 — no meio da calçada central do canteiro
## (pedestres passavam por dentro da copa). Agora ficam nas faixas de grama
## laterais, alternando de lado, longe da passarela central.
static func median_tree_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var side := 1.0
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		for xv in [12.0, 21.0, 30.0, 39.0, 47.0]:
			out.append(Vector2(sx * float(xv), 2.1 * side))
			side = -side
	return out


## Árvores das praças de encerramento (extremidades da rua).
static func plaza_tree_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		for xv in [-3.6, 0.0, 3.6]:
			out.append(Vector2(float(xv), sz * 48.4))
	return out


## Altura do solo (topo da superfície) num ponto do plano — FONTE ÚNICA
## consultada pela geometria dos postes E pelo sistema de luzes. Garante que o
## mastro e a luminária fiquem na mesma altura de referência.
static func ground_y(p: Vector2) -> float:
	var ax := absf(p.x)
	var az := absf(p.y)
	# Calçadas externas da avenida: |z| em [13.6, 16.1].
	if az >= AVE_CARRIAGE_OUTER and az <= AVE_HALF:
		return CURB_H
	# Calçadas da rua: |x| em [6, 8], fora da faixa da avenida.
	if ax >= 6.0 and ax <= 8.0 and az >= AVE_HALF:
		return CURB_H
	# Praças de encerramento (|z| em [46, 50]).
	if az >= STREET_ASPHALT_END and ax <= STREET_HALF:
		return CURB_H
	# Canteiro central (|z| < 3) a partir da ponta (linha da guia da rua).
	if az <= AVE_MEDIAN_HALF and ax >= median_end_x():
		return CURB_H
	return 0.0


## Postes de iluminação pública (plano XZ) — compatibilidade.
static func lamp_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for spec in lamp_specs():
		out.append(spec["pos"])
	return out


## Postes de iluminação com a DIREÇÃO do braço.
##
## `dir` é o vetor unitário (plano XZ) para onde o braço/luminária aponta —
## SEMPRE para o meio da via, nunca para a calçada. A posição fica na calçada
## (ou no canteiro), afastada da guia, e o braço se estende sobre o asfalto.
static func lamp_specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# --- Avenida (eixo X): calçadas externas em z = ±14.85 ---
	for xv in [-45.0, -31.0, -17.0, 17.0, 31.0, 45.0]:
		# Lado sul (z positivo): braço aponta para -z (para o eixo da avenida).
		out.append({"pos": Vector2(float(xv), 14.85), "dir": Vector2(0.0, -1.0)})
		# Lado norte (z negativo): braço aponta para +z.
		out.append({"pos": Vector2(float(xv), -14.85), "dir": Vector2(0.0, 1.0)})
	# --- Rua residencial (eixo Z): calçadas em x = ±7.7 ---
	for zv in [-38.0, -26.0, 26.0, 38.0]:
		# Calçada leste (x positivo): braço aponta para -x (para o eixo da rua).
		out.append({"pos": Vector2(7.7, float(zv)), "dir": Vector2(-1.0, 0.0)})
		# Calçada oeste (x negativo): braço aponta para +x.
		out.append({"pos": Vector2(-7.7, float(zv)), "dir": Vector2(1.0, 0.0)})
	# --- Canteiro central da avenida (z = 0), alinhado com as árvores ---
	# Os postes ficam nas FAIXAS DE GRAMA do canteiro (|z| ≈ 2,1), fora da
	# calçada central (|z| < 1,2), para não obstruir a circulação de pedestres.
	# O braço aponta para a pista do seu lado; alterna de lado a cada poste,
	# de modo que as DUAS pistas da avenida recebam iluminação.
	var median_side := 1.0
	for xv in [-44.0, -35.0, -26.0, -17.0, 17.0, 26.0, 35.0, 44.0]:
		out.append({"pos": Vector2(float(xv), 2.1 * median_side),
			"dir": Vector2(0.0, median_side)})
		median_side = -median_side
	# --- Esquinas do cruzamento: iluminação complementar do centro ---
	# O centro do cruzamento fica longe de todos os postes; sem isso a região
	# central da interseção ficava escura. Estes 4 postes ficam nas CALÇADAS
	# das esquinas (fora da pista e do fluxo) e têm braço apontando para o
	# centro do cruzamento, cobrindo a área central sem depender de um só poste.
	out.append({"pos": Vector2(8.4, 15.6), "dir": Vector2(-1.0, -1.0)})
	out.append({"pos": Vector2(-8.4, 15.6), "dir": Vector2(1.0, -1.0)})
	out.append({"pos": Vector2(8.4, -15.6), "dir": Vector2(-1.0, 1.0)})
	out.append({"pos": Vector2(-8.4, -15.6), "dir": Vector2(1.0, 1.0)})
	return out


## Semáforos do cruzamento avenida × rua (add-traffic-signal-placement, D1).
##
## Cada cabeça fica DEPOIS do cruzamento, de frente para quem chega, com o poste
## à direita de quem chega (o braço sai sobre a via):
##   - avenida: centro da pista de 3 faixas (|z| = 9,1), logo depois da faixa de
##     pedestre do outro lado (|x| = 12,0); poste na calçada, 0,8 m além da guia;
##   - rua: centro da faixa de circulação rumo à avenida (|x| = 1,5), sobre o
##     eixo do canteiro (z = 0); poste na ponta do canteiro, 0,5 m além da guia.
## Grupos: 0 = A (avenida, os dois sentidos), 1 = B (rua norte), 2 = C (rua sul).
##
## Devolve `{variant, group, head: Vector2, facing: Vector3, pole: Vector2,
## ground_y}` (variant: 0 = AVENUE, 1 = STREET, como `TrafficSignalGeometry`).
static func signal_specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ave_z := (AVE_CARRIAGE_INNER + AVE_CARRIAGE_OUTER) * 0.5            # 9,1
	var ave_x := STREET_ASPHALT_HALF + CORNER_RADIUS + CROSSWALK_SETBACK \
			+ CROSSWALK_LEN + SIGNAL_PAST_CROSSWALK                          # 12,0
	var ave_pole_z := AVE_CARRIAGE_OUTER + SIGNAL_AVE_POLE_SETBACK           # 14,4
	var lane_x := STREET_LANE_W * 0.5                                       # 1,5
	var nose_pole_x := median_end_x() + CURB_W + SIGNAL_NOSE_POLE_SETBACK    # 6,7
	# Avenida sentido oeste (pista z < 0, anda em −X): cabeça a oeste, olha +X.
	out.append({"variant": 0, "group": 0, "head": Vector2(-ave_x, -ave_z),
		"facing": Vector3(1, 0, 0), "pole": Vector2(-ave_x, -ave_pole_z)})
	# Avenida sentido leste (pista z > 0, anda em +X): cabeça a leste, olha −X.
	out.append({"variant": 0, "group": 0, "head": Vector2(ave_x, ave_z),
		"facing": Vector3(-1, 0, 0), "pole": Vector2(ave_x, ave_pole_z)})
	# Rua norte (vem em +Z pela faixa x < 0): olha −Z.
	out.append({"variant": 1, "group": 1, "head": Vector2(-lane_x, 0.0),
		"facing": Vector3(0, 0, -1), "pole": Vector2(-nose_pole_x, 0.0)})
	# Rua sul (vem em −Z pela faixa x > 0): olha +Z.
	out.append({"variant": 1, "group": 2, "head": Vector2(lane_x, 0.0),
		"facing": Vector3(0, 0, 1), "pole": Vector2(nose_pole_x, 0.0)})
	for spec in out:
		spec["ground_y"] = ground_y(spec["pole"])
	return out


## Quadrantes como retângulos (para os "blocos" do mapa e validação).
static func quadrant_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for sxv in [1.0, -1.0]:
		for szv in [1.0, -1.0]:
			var sx := float(sxv)
			var sz := float(szv)
			var x0 := sx * STREET_HALF
			var x1 := sx * HALF
			var z0 := sz * AVE_HALF
			var z1 := sz * HALF
			out.append(Rect2(
				Vector2(minf(x0, x1), minf(z0, z1)),
				Vector2(absf(x1 - x0), absf(z1 - z0))))
	return out


# ------------------------------------------------------ Perfil do meio-fio --

## Perfil transversal do meio-fio, em coordenadas LOCAIS ao eixo da guia.
##
## Convenção: `s` é a distância medida da BORDA DA PISTA para DENTRO DA
## CALÇADA (s=0 na borda nominal, s<0 dentro da pista, s>0 dentro da calçada).
## Devolve uma lista de pontos `{s, y}` do ASFALTO até o TOPO da calçada, já
## incluindo a sarjeta (dentro da pista) e o chanfro superior.
##
## FONTE ÚNICA do perfil: o construtor desenha exatamente esta sequência e os
## testes conferem que o volume segue a mesma tabela.
##
## Sequência (do asfalto para a calçada):
##   s=-GUTTER_W  y=ROAD_Y             asfalto → início do pano de sarjeta
##   s=-0.12      y=ROAD_Y-GUTTER_DIP  fundo da calha (mais baixo)
##   s=-0.02      y=ROAD_Y-GUTTER_DIP  pé do meio-fio (base da face)
##   s=+BATTER    y=CURB_H-CHAMFER     topo da face, recuado pelo talude
##   s=+BATTER+CHAMFER y=CURB_H        fim do chanfro (topo plano)
##   s=+CURB_W    y=CURB_H             borda interna do topo (= calçada)
static func curb_profile() -> Array[Dictionary]:
	return [
		{"s": -GUTTER_W, "y": ROAD_Y},
		{"s": -0.12, "y": ROAD_Y - GUTTER_DIP},
		{"s": -0.02, "y": ROAD_Y - GUTTER_DIP},
		{"s": CURB_BATTER, "y": CURB_H - CURB_CHAMFER},
		{"s": CURB_BATTER + CURB_CHAMFER, "y": CURB_H},
		{"s": CURB_W, "y": CURB_H},
	]


## Borda do ASFALTO depois de descontar a sarjeta (m, em |x| para a rua).
static func street_asphalt_edge() -> float:
	return STREET_ASPHALT_HALF - GUTTER_W


## Borda do ASFALTO da avenida depois de descontar a sarjeta (|z|).
static func avenue_asphalt_edge() -> float:
	return AVE_CARRIAGE_OUTER - GUTTER_W


## Fim do ASFALTO da rua junto à praça (|z|), depois de descontar a sarjeta
## da guia da praça (que fica em |z| = STREET_ASPHALT_END).
static func street_asphalt_end_edge() -> float:
	return STREET_ASPHALT_END - GUTTER_W


## Onde começa a PINTURA da ciclovia (|z|). `AVE_BIKE_INNER` é a linha da guia
## do canteiro; a faixa nominal de `AVE_BIKE_W` inclui o pano de sarjeta da
## guia (como a faixa da rua inclui a sua), então a tinta vermelha começa na
## borda externa do pano e encosta nele sem cobri-lo.
static func bike_paint_inner() -> float:
	return AVE_BIKE_INNER + GUTTER_W


## SINALIZAÇÃO DA CICLOVIA (change `add-bike-lane-markings`): linha de bordo
## branca contínua junto a cada borda da tinta vermelha e linha central amarela
## tracejada no eixo da TINTA (não no eixo nominal da faixa, que inclui o pano
## de sarjeta e ficaria deslocado para o canteiro).
const BIKE_LINE_W := 0.10        # largura das três linhas
const BIKE_LINE_MARGIN := 0.05   # vermelho entre a linha de bordo e a borda
const BIKE_DASH := 1.0           # traço da linha central
const BIKE_GAP := 1.0            # espaço da linha central


## Eixo da tinta vermelha (|z|): 3,975.
static func bike_paint_axis() -> float:
	return (bike_paint_inner() + AVE_BIKE_OUTER) * 0.5


## Faixas das linhas em |z|, de dentro para fora:
## `{"z0", "z1", "kind"}` com kind "edge" (branca) ou "center" (amarela).
static func bike_line_bands() -> Array[Dictionary]:
	var p_in := bike_paint_inner()
	var po := AVE_BIKE_OUTER
	var ax := bike_paint_axis()
	var w := BIKE_LINE_W
	var m := BIKE_LINE_MARGIN
	return [
		{"z0": p_in + m, "z1": p_in + m + w, "kind": "edge"},
		{"z0": ax - w * 0.5, "z1": ax + w * 0.5, "kind": "center"},
		{"z0": po - m - w, "z1": po - m, "kind": "edge"},
	]


## PINTURA DO CRUZAMENTO (change `add-crosswalks-and-box-junction`): faixas de
## pedestre zebradas nos quatro braços e área de conflito amarela quadriculada
## no miolo. A tinta fica só sobre o asfalto, com folga de `PAINT_CLEAR` até
## sarjetas e ciclovia.
const CROSSWALK_STRIPE := 0.40   # largura da listra
const CROSSWALK_GAP := 0.60      # espaço entre listras
const CROSSWALK_LEN := 4.0       # comprimento da faixa no sentido do tráfego
const CROSSWALK_SETBACK := 0.2   # depois do fim do arco da esquina
const PAINT_CLEAR := 0.2         # folga da tinta até sarjeta e ciclovia

# --- Semáforos (add-traffic-signal-placement) ---
const SIGNAL_PAST_CROSSWALK := 0.6    # cabeça da avenida depois da faixa de pedestre
const SIGNAL_AVE_POLE_SETBACK := 0.8  # poste da avenida: da face da guia para a calçada
const SIGNAL_NOSE_POLE_SETBACK := 0.5 # poste da rua: além da guia da ponta do canteiro


## Áreas das 6 faixas de pedestre. `{"rect": Rect2 (XZ), "across": "x"|"z"}`:
## `across` é o eixo ao longo do qual as listras se repetem (o eixo da
## travessia); cada listra ocupa o comprimento inteiro no outro eixo.
##   rua (norte/sul): |z| de 15,0 a 19,0, listras ao longo de x (|x| ≤ 5,45)
##   avenida (leste/oeste, cada pista): |x| de 7,4 a 11,4, listras ao longo
##   de z (4,8 ≤ |z| ≤ 13,05)
static func crosswalk_areas() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r := CORNER_RADIUS
	var xa := street_asphalt_edge() - PAINT_CLEAR
	var z0 := AVE_CARRIAGE_OUTER + r + CROSSWALK_SETBACK
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		var za := minf(sz * z0, sz * (z0 + CROSSWALK_LEN))
		out.append({"rect": Rect2(-xa, za, xa * 2.0, CROSSWALK_LEN), "across": "x"})
	var x0 := STREET_ASPHALT_HALF + r + CROSSWALK_SETBACK
	var zi := AVE_BIKE_OUTER + PAINT_CLEAR
	var zo := avenue_asphalt_edge() - PAINT_CLEAR
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		var xl := minf(sx * x0, sx * (x0 + CROSSWALK_LEN))
		for szv in [1.0, -1.0]:
			var sz := float(szv)
			var zl := minf(sz * zi, sz * zo)
			out.append({"rect": Rect2(xl, zl, CROSSWALK_LEN, zo - zi), "across": "z"})
	return out


## Listras de todas as faixas de pedestre (retângulos XZ). Em cada faixa cabe o
## maior número de listras com o padrão CENTRADO no vão.
static func crosswalk_stripes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var period := CROSSWALK_STRIPE + CROSSWALK_GAP
	for area in crosswalk_areas():
		var rc: Rect2 = area["rect"]
		var along_x := String(area["across"]) == "x"
		var span := rc.size.x if along_x else rc.size.y
		var n := int(floor((span + CROSSWALK_GAP) / period + 1e-6))
		var total := n * CROSSWALK_STRIPE + (n - 1) * CROSSWALK_GAP
		var start := (rc.position.x if along_x else rc.position.y) + (span - total) * 0.5
		for i in n:
			var s0 := start + i * period
			if along_x:
				out.append(Rect2(s0, rc.position.y, CROSSWALK_STRIPE, rc.size.y))
			else:
				out.append(Rect2(rc.position.x, s0, rc.size.x, CROSSWALK_STRIPE))
	return out


## BRAÇOS DA RUA (change `add-avenue-street-class-markings`): cada lado da rua
## a partir do cruzamento, com a sua classe (`StreetClass`) e as distâncias de
## que a classe precisa, medidas ao longo de `dir` (que aponta para longe da
## avenida) a partir do centro do cruzamento.
static func street_arms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cw_end := AVE_CARRIAGE_OUTER + CORNER_RADIUS + CROSSWALK_SETBACK + CROSSWALK_LEN
	for szv in [1.0, -1.0]:
		out.append({
			"class": StreetClass.AVENUE_CONNECTED,
			"dir": Vector2(0.0, float(szv)),
			"lane_w": STREET_CIRC_W,                    # 3,0
			"asphalt_edge": street_asphalt_edge(),      # 5,65
			"avenue_alignment": AVE_HALF,               # 16,1
			"crosswalk_end": cw_end,                    # 19,0
			"asphalt_end": street_asphalt_end_edge(),   # 45,65
		})
	return out


## BRAÇOS DA AVENIDA (change `add-avenue-lane-markings`): cada lado do
## cruzamento ao longo da avenida, com as duas pistas, na classe
## `StreetClass.AVENUE`. Distâncias ao longo de `dir` (= |x|) a partir do centro.
static func avenue_arms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cw_end := STREET_ASPHALT_HALF + CORNER_RADIUS + CROSSWALK_SETBACK + CROSSWALK_LEN
	for sxv in [1.0, -1.0]:
		out.append({
			"class": StreetClass.AVENUE,
			"dir": Vector2(float(sxv), 0.0),
			"bike_outer": AVE_BIKE_OUTER,               # 4,6
			"lane_w": AVE_LANE_W,                       # 3,0
			"asphalt_edge": avenue_asphalt_edge(),      # 13,25
			"street_alignment": STREET_HALF,            # 8,0
			"crosswalk_end": cw_end,                    # 11,4
			"road_end": AVE_END,                        # 50,0
		})
	return out


## Trechos em x dos TRAÇOS da linha central, recortados em [-HALF, HALF]. Um
## traço fica centrado em x = 0 (o tracejado é simétrico no cruzamento); as
## pontas da avenida podem terminar em meio traço.
static func bike_dash_spans() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var period := BIKE_DASH + BIKE_GAP
	var k_max := int(ceil(HALF / period))
	for k in range(-k_max, k_max + 1):
		var x0 := maxf(k * period - BIKE_DASH * 0.5, -HALF)
		var x1 := minf(k * period + BIKE_DASH * 0.5, HALF)
		if x1 - x0 > 1e-4:
			out.append(Vector2(x0, x1))
	return out


## Onde a CALÇADA começa (|x|), depois do topo do meio-fio. A laje da calçada
## é desenhada a partir daqui para não sobrepor o topo do meio-fio (os dois
## ficam na mesma cota CURB_H e se sobrepor geraria z-fighting).
static func street_walk_inner() -> float:
	return STREET_ASPHALT_HALF + CURB_W


## Idem para a calçada externa da avenida (|z|).
static func avenue_walk_inner() -> float:
	return AVE_CARRIAGE_OUTER + CURB_W


# ------------------------------------------------------ Concordância ------

## Concordância (curb return) de UMA esquina do cruzamento.
##
## A esquina deixa de ser um canto vivo de 90°. O meio-fio segue uma CURVA
## (arco de raio `CORNER_RADIUS`) tangente às duas guias — a da rua
## (|x| = STREET_ASPHALT_HALF) e a da avenida (|z| = AVE_CARRIAGE_OUTER).
##
## `sx` e `sz` são os sinais do quadrante (+1/-1). Devolve:
##   center : Vector2  — centro do arco (dentro do bloco de calçada)
##   a      : Vector2  — ponto de tangência na guia da RUA (x = sx*ASPHALT_HALF)
##   b      : Vector2  — ponto de tangência na guia da AVENIDA (z = sz*AVE_OUT)
##   points : PackedVector2Array — arco amostrado de `a` até `b` (inclusive),
##            com `CORNER_SEGMENTS + 1` pontos
##
## O arco "empurra" para dentro do cruzamento (na direção do canto nominal),
## de modo que a calçada fica arredondada e a pista ganha o recorte da curva.
static func corner_return(sx: float, sz: float) -> Dictionary:
	var r := CORNER_RADIUS
	var center := Vector2(
		sx * (STREET_ASPHALT_HALF + r), sz * (AVE_CARRIAGE_OUTER + r))
	var a := Vector2(sx * STREET_ASPHALT_HALF, sz * (AVE_CARRIAGE_OUTER + r))
	var b := Vector2(sx * (STREET_ASPHALT_HALF + r), sz * AVE_CARRIAGE_OUTER)
	# Varredura do arco: gira o raio inicial u=(-sx,0) até v=(0,-sz). O sentido
	# (sinal do ângulo) é dado por sx*sz, garantindo o arco CURTO de 90°.
	var sweep := (PI * 0.5) * sx * sz
	var n := CORNER_SEGMENTS
	var points := arc_points(center, r, _corner_start_angle(sx), sweep, n)
	# Fixa as pontas exatas (evita erro de ponto flutuante nos extremos).
	points[0] = a
	points[n] = b
	return {"center": center, "a": a, "b": b, "points": points}


## Arco de concordância GENÉRICO: `n + 1` pontos `center + r·(cos α, sin α)`,
## com α indo de `start_angle` a `start_angle + sweep` (radianos, no plano XZ:
## x = cos, z = sin).
##
## FONTE ÚNICA dos arcos do cenário: esquinas da rua (`corner_return`, laje e
## recorte de asfalto) e cantos da ponta do canteiro saem daqui, para que todo
## canto arredondado tenha o mesmo raio, a mesma resolução e a mesma forma.
static func arc_points(center: Vector2, r: float, start_angle: float,
		sweep: float, n: int = CORNER_SEGMENTS) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a := start_angle + sweep * float(i) / float(n)
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


## Ângulo inicial do arco de esquina: o raio inicial é (-sx, 0), apontando do
## centro para a guia da RUA.
static func _corner_start_angle(sx: float) -> float:
	return PI if sx > 0.0 else 0.0


## Normal (no plano XZ) apontando do ARCO para dentro da CALÇADA num ponto.
##
## É o "outward" usado pelo perfil do meio-fio: o centro do arco fica do lado
## da calçada, então `center - p` aponta da pista para a calçada.
static func corner_outward(center: Vector2, p: Vector2) -> Vector2:
	var d := center - p
	if d.length_squared() < 1e-12:
		return Vector2.ZERO
	return d.normalized()


## Polígono da LAJE DE CALÇADA numa esquina, já com o canto arredondado.
##
## É o retângulo [walk_inner, STREET_HALF] × [avenue_walk_inner, AVE_HALF] com
## o canto interno (o mais próximo do cruzamento) recortado por um arco de raio
## `CORNER_RADIUS - CURB_W` (a largura do topo do meio-fio é descontada). O
## polígono é CONVEXO e vem em ordem de contorno, pronto para triangulação em
## leque.
static func corner_slab_polygon(sx: float, sz: float) -> PackedVector2Array:
	var r := CORNER_RADIUS - CURB_W
	var c := corner_return(sx, sz)
	var center: Vector2 = c["center"]
	var wi := street_walk_inner()
	var awi := avenue_walk_inner()
	# Pontos de tangência do arco da LAJE (offset `CURB_W` para dentro do bloco).
	var t1 := Vector2(sx * wi, sz * (AVE_CARRIAGE_OUTER + CORNER_RADIUS))
	var t2 := Vector2(sx * (STREET_ASPHALT_HALF + CORNER_RADIUS), sz * awi)
	var sweep := (PI * 0.5) * sx * sz
	var n := CORNER_SEGMENTS
	var poly := arc_points(center, r, _corner_start_angle(sx), sweep, n)
	poly[0] = t1
	poly[n] = t2
	# Cantos externos do retângulo da esquina (sentido de contorno coerente).
	poly.append(Vector2(sx * STREET_HALF, sz * awi))
	poly.append(Vector2(sx * STREET_HALF, sz * AVE_HALF))
	poly.append(Vector2(sx * wi, sz * AVE_HALF))
	return poly


## Polígono de ASFALTO que preenche o recorte (fillet) criado pela concordância.
##
## Ao arredondar a esquina, o canto vivo entre a borda do asfalto da rua
## (|x| = street_asphalt_edge) e a da avenida (|z| = avenue_asphalt_edge) deixa
## de ser pavimentado pela guia/calçada: sobra um triângulo de PISTA entre as
## duas bordas retas e o arco externo do pano de sarjeta (raio
## `CORNER_RADIUS + GUTTER_W`). Este polígono é exatamente essa área, para que
## nenhum ponto do canto exponha o gramado.
static func corner_asphalt_polygon(sx: float, sz: float) -> PackedVector2Array:
	var rg := CORNER_RADIUS + GUTTER_W
	var c := corner_return(sx, sz)
	var center: Vector2 = c["center"]
	var se_x := street_asphalt_edge()
	var ae_z := avenue_asphalt_edge()
	# Pontas do arco externo do pano de sarjeta (raio R + GUTTER_W).
	var e1 := Vector2(sx * se_x, sz * (AVE_CARRIAGE_OUTER + CORNER_RADIUS))
	var e2 := Vector2(sx * (STREET_ASPHALT_HALF + CORNER_RADIUS), sz * ae_z)
	var sweep := (PI * 0.5) * sx * sz
	var n := CORNER_SEGMENTS
	# 1) arco externo e1 → e2 (pano de sarjeta), no sentido do contorno.
	var poly := arc_points(center, rg, _corner_start_angle(sx), sweep, n)
	poly[0] = e1
	poly[n] = e2
	# 2) canto do asfalto (interseção das duas bordas retas) e volta.
	poly.append(Vector2(sx * se_x, sz * ae_z))
	return poly


# ------------------------------------------------ Ponta do canteiro -------

## Linha da guia na PONTA do canteiro (|x|): a MESMA linha da guia da rua.
##
## Antes o canteiro, o nariz e as ciclovias começavam em `STREET_HALF` (8,0),
## 2 m atrás da guia da rua; a faixa entre as duas ficava sem pavimento e a
## ponta não se alinhava com as calçadas da avenida.
static func median_end_x() -> float:
	return STREET_ASPHALT_HALF


## Centro do arco do canto da ponta do canteiro, no lado `sx` (leste/oeste) e
## na borda `sz` (norte/sul). Raio `CORNER_RADIUS`, igual às esquinas da rua.
static func median_corner_center(sx: float, sz: float) -> Vector2:
	return Vector2(sx * (median_end_x() + CORNER_RADIUS),
		sz * (AVE_MEDIAN_HALF - CORNER_RADIUS))


## Varredura (rad) do canto `sz` do canteiro, do raio na direção (0, sz)
## (lateral) para o raio na direção (-sx, 0) (ponta).
static func _median_corner_sweep(sx: float, sz: float) -> float:
	return (PI * 0.5) * sx * sz


## Caminho da GUIA do canteiro no lado `sx`, como uma sequência ÚNICA de
## estações na borda nominal (s = 0 do perfil): lateral sul → canto → ponta
## reta → canto → lateral norte. `outward` aponta para DENTRO do canteiro (para
## onde vai o topo da guia).
##
## As laterais são subdivididas a cada <= `max_step` m (mesmo passo dos trechos
## retos de `_curb_run`). Estações repetidas nas emendas não são duplicadas.
static func median_curb_path(sx: float, max_step: float = 1.5) -> Dictionary:
	var pts := PackedVector2Array()
	var outs := PackedVector2Array()
	var mh := AVE_MEDIAN_HALF
	var ex := median_end_x()
	var cx := ex + CORNER_RADIUS
	# Lateral sul (z = -mh): do fim da avenida até a tangente do canto.
	_append_line(pts, outs, Vector2(sx * HALF, -mh), Vector2(sx * cx, -mh),
		Vector2(0.0, 1.0), max_step)
	# Canto sul: de (0,-1) para (-sx,0) em torno do centro.
	var c_s := median_corner_center(sx, -1.0)
	var arc_s := arc_points(c_s, CORNER_RADIUS, -PI * 0.5,
		_median_corner_sweep(sx, -1.0))
	_append_arc(pts, outs, arc_s, c_s)
	# Ponta reta (x = sx*ex), de z = -(mh - R) a +(mh - R).
	_append_line(pts, outs, Vector2(sx * ex, -(mh - CORNER_RADIUS)),
		Vector2(sx * ex, mh - CORNER_RADIUS), Vector2(sx, 0.0), max_step)
	# Canto norte: de (-sx,0) para (0,+1).
	var c_n := median_corner_center(sx, 1.0)
	var arc_n := arc_points(c_n, CORNER_RADIUS, _corner_start_angle(sx),
		-_median_corner_sweep(sx, 1.0))
	_append_arc(pts, outs, arc_n, c_n)
	# Lateral norte (z = +mh): da tangente do canto até o fim da avenida.
	_append_line(pts, outs, Vector2(sx * cx, mh), Vector2(sx * HALF, mh),
		Vector2(0.0, -1.0), max_step)
	return {"points": pts, "outward": outs}


static func _append_line(pts: PackedVector2Array, outs: PackedVector2Array,
		a: Vector2, b: Vector2, outward: Vector2, max_step: float) -> void:
	var steps := maxi(1, int(ceil(a.distance_to(b) / max_step)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		if not pts.is_empty() and pts[pts.size() - 1].distance_to(p) < 1e-5:
			continue
		pts.append(p)
		outs.append(outward)


static func _append_arc(pts: PackedVector2Array, outs: PackedVector2Array,
		arc: PackedVector2Array, center: Vector2) -> void:
	for p in arc:
		if not pts.is_empty() and pts[pts.size() - 1].distance_to(p) < 1e-5:
			continue
		pts.append(p)
		outs.append(corner_outward(center, p))


## Polígono de GRAMA do canteiro no lado `sx`, borda `sz`: faixa entre a
## passarela (|z| = AVE_WALK_W/2) e a borda interna do topo da guia
## (|z| = mh - CURB_W), da ponta (x = ex + CURB_W) ao fim da avenida, com o
## canto da ponta arredondado pelo arco INTERNO do topo da guia (raio
## R - CURB_W, mesmo centro do canto).
static func median_grass_polygon(sx: float, sz: float) -> PackedVector2Array:
	var c := median_corner_center(sx, sz)
	var ri := CORNER_RADIUS - CURB_W
	var inner_x := median_end_x() + CURB_W
	var wz := AVE_WALK_W * 0.5
	var gz := AVE_MEDIAN_HALF - CURB_W
	# Arco de (0, sz) para (-sx, 0): do topo lateral para o topo da ponta.
	var poly := arc_points(c, ri, sz * PI * 0.5, _median_corner_sweep(sx, sz))
	poly.append(Vector2(sx * inner_x, sz * wz))
	poly.append(Vector2(sx * HALF, sz * wz))
	poly.append(Vector2(sx * HALF, sz * gz))
	return poly


## Polígono de ASFALTO que preenche o recorte do canto da ponta do canteiro:
## o quadrado [ex-GW, ex+R] × [mh-R, mh+GW] menos o quarto de disco de raio
## R+GW (aresta externa do PANO DE SARJETA da guia). Sem ele os cantos
## arredondados abririam dois triângulos de chão exposto.
##
## O arco usa o mesmo centro, ângulo inicial e varredura das estações da guia
## (`median_curb_path`), e cada ponto externo do pano é `estação - radial*GW`:
## as cordas do polígono coincidem com a aresta do pano, e os dois só se tocam
## pela aresta (sem sobreposição coplanar em ROAD_Y).
static func median_corner_asphalt_polygon(sx: float, sz: float) -> PackedVector2Array:
	var c := median_corner_center(sx, sz)
	var poly := PackedVector2Array()
	poly.append(Vector2(sx * (median_end_x() - GUTTER_W),
		sz * (AVE_MEDIAN_HALF + GUTTER_W)))
	poly.append_array(arc_points(c, CORNER_RADIUS + GUTTER_W, sz * PI * 0.5,
		_median_corner_sweep(sx, sz)))
	return poly


## Área (absoluta) de um polígono simples em XZ (fórmula do laço/shoelace).
static func polygon_area(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 3:
		return 0.0
	var a := 0.0
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


## Posições das BOCAS DE LOBO, seguindo a lógica de escoamento.
##
## Critérios aplicados (documentados no relatório):
##  • sempre no PONTO BAIXO da sarjeta, isto é, junto ao pé do meio-fio;
##  • concentradas a MONTANTE das esquinas, onde o escoamento de dois trechos
##    converge (as vias são planas, então o "ponto baixo" é a própria esquina);
##  • repetidas ao longo de trechos extensos, para não deixar mais de
##    `DRAIN_SPACING` metros sem captação;
##  • afastadas de faixas de pedestres e rampas de acessibilidade.
##
## Devolve `{pos: Vector2, axis: String, side: float, dir: Vector2}` onde
## `axis` é "z" (guia ao longo de Z, rua residencial) ou "x" (guia ao longo de
## X, avenida) e `dir` aponta da guia para DENTRO da pista.
static func drain_specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sh := STREET_HALF
	var se := STREET_ASPHALT_END
	var ave_out := AVE_CARRIAGE_OUTER

	# --- Rua residencial: guias em x = ±6, ao longo de Z ---
	for sxv in [1.0, -1.0]:
		var sx := float(sxv)
		for szv in [1.0, -1.0]:
			var sz := float(szv)
			var z_lo := AVE_HALF + DRAIN_EDGE_CLEAR
			var z_hi := se - DRAIN_EDGE_CLEAR
			# Distribui de forma regular, sempre incluindo as duas pontas
			# (junto ao cruzamento e junto à praça), onde a água chega.
			var span := z_hi - z_lo
			var n := maxi(int(ceil(span / DRAIN_SPACING)), 1)
			for i in range(n + 1):
				var z := z_lo + span * (float(i) / float(n))
				out.append({
					"pos": Vector2(sx * (STREET_ASPHALT_HALF - 0.02), sz * z),
					"axis": "z", "side": sx, "dir": Vector2(-sx, 0.0),
				})

	# --- Avenida: guias externas em z = ±13.6, ao longo de X ---
	for szv in [1.0, -1.0]:
		var sz := float(szv)
		for sxv in [1.0, -1.0]:
			var sx := float(sxv)
			var x_lo := sh + DRAIN_EDGE_CLEAR
			var x_hi := HALF - DRAIN_EDGE_CLEAR
			var span := x_hi - x_lo
			var n := maxi(int(ceil(span / DRAIN_SPACING)), 1)
			for i in range(n + 1):
				var x := x_lo + span * (float(i) / float(n))
				out.append({
					"pos": Vector2(sx * x, sz * (ave_out - 0.02)),
					"axis": "x", "side": sz, "dir": Vector2(0.0, -sz),
				})
	return out