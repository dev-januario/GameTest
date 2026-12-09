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

# ------------------------------------------------ Drenagem urbana ---------

## Boca de lobo: comprimento ao longo da guia (m).
const DRAIN_LEN := 0.80
## Boca de lobo: largura transversal (da face do meio-fio para dentro da
## sarjeta, m). Precisa caber DENTRO do pano de sarjeta (`GUTTER_W`), senão
## o bocal avança sobre o asfalto.
const DRAIN_SPAN := 0.30
## Profundidade visual da caixa (m). Precisa deixar o FUNDO da caixa ACIMA
## do plano visual do gramado (`GROUND_Y - 0.10`); se ficar abaixo, o gramado
## fica mais próximo da câmera e aparece dentro do bocal.
const DRAIN_DEPTH := 0.10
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

# ----------------------------------------------------- Cruzamento / faixas --

const CROSSWALK_STREET_Z := 15.0     # centro das faixas sobre a RUA (±z)
const CROSSWALK_AVE_X := 7.0         # centro das faixas sobre a AVENIDA (±x)
const CROSSWALK_DEPTH := 3.0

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
	# Canteiro central (|z| < 3) fora do cruzamento.
	if az <= AVE_MEDIAN_HALF and ax >= STREET_HALF:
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


## Semáforos: mastro na esquina (calçada da avenida), braço sobre a pista,
## lentes voltadas ao condutor. `face` é a direção para onde as lentes olham.
static func signal_specs() -> Array[Dictionary]:
	return [
		# Avenida sentido +X (leste), do oeste: mastro NE, braço sobre a pista sul.
		{"pos": Vector2(9.0, 15.0), "arm": Vector2(0.0, -1.0), "face": Vector2(-1.0, 0.0),
			"arm_len": 7.0},
		# Avenida sentido -X (oeste), do leste: mastro SW, braço sobre a pista norte.
		{"pos": Vector2(-9.0, -15.0), "arm": Vector2(0.0, 1.0), "face": Vector2(1.0, 0.0),
			"arm_len": 7.0},
		# Rua sentido +Z (norte), do sul: mastro NW, braço sobre a rua.
		{"pos": Vector2(-9.0, 15.0), "arm": Vector2(1.0, 0.0), "face": Vector2(0.0, -1.0),
			"arm_len": 6.0},
		# Rua sentido -Z (sul), do norte: mastro SE, braço sobre a rua.
		{"pos": Vector2(9.0, -15.0), "arm": Vector2(-1.0, 0.0), "face": Vector2(0.0, 1.0),
			"arm_len": 6.0},
	]


## Placas verticais (referência brasileira). `kind` escolhe a arte no construtor.
static func sign_specs() -> Array[Dictionary]:
	return [
		{"kind": "pare", "pos": Vector2(-7.3, 18.0), "face": Vector2(0.0, 1.0)},
		{"kind": "pare", "pos": Vector2(7.3, -18.0), "face": Vector2(0.0, -1.0)},
		{"kind": "orientation", "pos": Vector2(-18.0, 15.2), "face": Vector2(0.0, 1.0),
			"text": "AV. PRINCIPAL"},
		{"kind": "orientation", "pos": Vector2(18.0, -15.2), "face": Vector2(0.0, -1.0),
			"text": "AV. PRINCIPAL"},
		{"kind": "pedestrian", "pos": Vector2(-10.6, 14.9), "face": Vector2(0.0, 1.0)},
		{"kind": "pedestrian", "pos": Vector2(10.6, -14.9), "face": Vector2(0.0, -1.0)},
		{"kind": "speed30", "pos": Vector2(-7.3, 30.0), "face": Vector2(0.0, 1.0)},
		{"kind": "speed30", "pos": Vector2(7.3, -30.0), "face": Vector2(0.0, -1.0)},
	]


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


## Onde a CALÇADA começa (|x|), depois do topo do meio-fio. A laje da calçada
## é desenhada a partir daqui para não sobrepor o topo do meio-fio (os dois
## ficam na mesma cota CURB_H e se sobrepor geraria z-fighting).
static func street_walk_inner() -> float:
	return STREET_ASPHALT_HALF + CURB_W


## Idem para a calçada externa da avenida (|z|).
static func avenue_walk_inner() -> float:
	return AVE_CARRIAGE_OUTER + CURB_W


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