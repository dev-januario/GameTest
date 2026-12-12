# Design

## Context

A motivação está em `proposal.md`, na seção Why. Este é o estado atual que
define a solução:

- **Ciclovia.** `_build_bike_lanes()` desenha a tinta em
  `[bike_paint_inner() ; AVE_BIKE_OUTER]` (3,35 a 4,6), em `ROAD_Y + 0,006`, e
  uma saia vertical só na borda interna. O asfalto da avenida começa em
  `|z| = 4,6`, em `ROAD_Y`. Embaixo da tinta não há nada além do plano de grama
  em `y = −0,10`.
- **Película de água.** `build_gutter_flow()` desenha, para cada entrada de
  `_gutter_runs` (`a`, `b`, `outward`, `drains`), um quad retangular sobre o
  pano (`s ∈ [−GW + 0,04 ; −0,03]`, em `ROAD_Y + 0,004`), de `a` até `b`. A
  guia da rua que encontra a praça termina em meia-esquadria (`miter_a` ou
  `miter_b` em `_curb_run`), mas a entrada em `_gutter_runs` não guarda isso.
- **Normais.** `ScenarioMesh` guarda só posições e UV. `commit()` calcula a
  normal plana de cada triângulo (`(c − a) × (b − a)`). `swept_sections()`
  recebe normais por ponto da seção, mas só as usa para escolher a orientação do
  quad (`quad_facing`). O meio-fio (`M_curb`) é finalizado por `commit()`, sem
  tiles e sem setores, então nenhum recorte de triângulo entra no caminho.
- **Seção.** `_curb_section()` calcula para cada ponto do perfil a média das
  normais dos dois segmentos vizinhos do perfil. Isso serve para orientar o
  quad, mas como normal de sombreamento arredondaria as arestas do perfil.

## Goals / Non-Goals

**Goals:**

- Fechar a fresta da borda externa da ciclovia sem mudar cotas nem larguras.
- Fazer a película da rua terminar exatamente na meia-esquadria.
- Sombreamento contínuo ao longo das curvas, com arestas vivas entre as faixas do
  perfil, mudando só a malha do meio-fio.

**Non-Goals:**

- Não mudar materiais, especular, molhagem nem iluminação.
- Não suavizar outras malhas (calçada, asfalto, casas), que continuam com
  normais planas.
- Não adicionar película nem bocas de lobo nas sarjetas do canteiro e da praça
  (opcional, fica fora desta change).

## Decisions

### D1. Saia vertical na borda externa da ciclovia

**Decisão**: `_build_bike_lanes()` emite, em `|z| = AVE_BIKE_OUTER`, um quad
vertical de `ROAD_Y` a `ROAD_Y + 0,006`, de `x = −50` a `+50`, voltado para a
avenida (`+sz`). É o espelho da saia interna.

**Alternativa**: estender o asfalto da avenida para baixo da tinta. A fresta
continuaria lá, só que mostrando asfalto em vez de grama. Isso deixa uma
superfície escondida e empilhada sem necessidade e trata as duas bordas de forma
diferente.

### D2. A ponta da película segue a meia-esquadria da guia

**Decisão**: `_curb_run` passa a guardar `miter_a` e `miter_b` na entrada de
`_gutter_runs`. Em `build_gutter_flow()`, os cantos da ponta com meia-esquadria
passam a ser `estação + miter·s` (com `s = s_in` e `s = s_out`) em vez de
`estação + outward·s`. É o mesmo ponto da seção da guia, então a película termina
sobre a diagonal. O quad vira um trapézio, e as UVs continuam 0..1 nos quatro
cantos. O shader usa `world_pos` para o fluxo, então a deformação de UV numa
ponta de 0,3 m não aparece.

### D3. Normais por faixa, contínuas ao longo do caminho

**Decisão**:

- `ScenarioMesh` ganha um buffer `_nrm` paralelo a `_pos`. `tri()` grava
  `Vector3.ZERO` (sentinela de "normal plana"), e um novo
  `quad_smooth(a, b, c, d, na, nb, nc, nd, outward)` grava normais explícitas,
  com a mesma escolha de ordem de `quad_facing`. `commit()` usa a normal
  explícita quando ela não é zero e, caso contrário, a normal plana com a
  fórmula de hoje. Toda geometria que não passa por `quad_smooth` fica
  byte-idêntica.
- `_curb_section()` passa a devolver também `band_normals`: para cada faixa `k`
  do perfil, `outward_n · segn_k.x + UP · segn_k.y`, onde `segn_k` é a normal 2D
  do segmento `k` do perfil (`_profile_seg_normal`).
- `swept_sections()` usa `band_normals` quando presentes: no quad da faixa `k`
  entre as estações `i` e `i + 1`, os vértices de `i` recebem
  `band_normals_i[k]` e os de `i + 1` recebem `band_normals_{i+1}[k]`. Ao longo
  do caminho, a normal é a mesma nos dois segmentos que dividem a estação.
  Entre faixas, cada faixa tem a sua normal, e a aresta fica viva.
- **Meia-esquadria.** A seção diagonal de `_curb_run` usa o outward diagonal
  para as posições, mas `band_normals` com o outward do próprio trecho
  (parâmetro `normal_outward` de `_curb_section`). Assim o canto vivo da praça
  continua vivo e não é arredondado pela média das duas guias.

**Alternativas**:

- *`commit_smooth()` (solda por posição) no meio-fio.* Arredonda também as
  arestas do perfil, solda a junta de dilatação e as tampas, e muda a malha
  inteira.
- *Aumentar `CORNER_SEGMENTS`.* Diminui o retângulo de brilho, mas não o elimina,
  e multiplica os triângulos dos 8 arcos.

### D4. Validação

- **`44cq`, bordas da ciclovia fechadas.** Em `M_bike`, os triângulos verticais
  em `|z| = bike_paint_inner()` e em `|z| = AVE_BIKE_OUTER`, nos dois lados,
  cobrem `x ∈ [−50 ; 50]`, vão de `ROAD_Y` a `ROAD_Y + 0,006` e têm normal
  apontando para fora da tinta.
- **`44cr`, película dentro da meia-esquadria.** Depois de
  `build_gutter_flow()`, nas 4 películas que encontram a praça, todo vértice
  satisfaz `(46 − |z|) ≥ (6 − |x|) − ε`, e os dois vértices da ponta estão sobre
  a linha.
- **`44cs`, normais contínuas nos arcos.** Em cada estação interna dos arcos
  (esquinas da rua e cantos do canteiro), cada ponto do perfil tem no máximo 2
  normais distintas na malha (uma por faixa vizinha, com agrupamento de 1°). Hoje
  são até 4, duas faixas vezes dois segmentos planos.
- **`44ct`, arestas vivas.** Nos pontos internos do perfil (pé da face, topo da
  face, fim do chanfro), há pelo menos 2 normais distintas.
- **`tools/capture_wet_edges.gd`.** Gera as vistas de chuva no canto da praça,
  de noite chuvosa nas esquinas e no canteiro, e de borda externa da ciclovia a
  0,3, 1,0 e 1,42 m, com `--tag=antes` e `--tag=depois`.

## Risks / Trade-offs

- [`commit()` é usado por quase toda malha] → O sentinela zero garante a mesma
  fórmula e a mesma ordem para tudo que não usa `quad_smooth`. A suíte completa e
  a contagem de draws e triângulos de `measure_scenario_cost.gd` devem ficar
  iguais, exceto pelos 4 triângulos da saia externa (2 quads; a saia interna já existia).
- [Teste de vértices do `swept_sections`, que conta `verts.size()`] → O número de
  vértices não muda, só as normais.
- [Normais por vértice não sobrevivem a `commit_tiled`/`commit_in_rect`] → Esses
  caminhos continuam recalculando normais planas. Está documentado em
  `quad_smooth`, e o meio-fio não passa por eles.
- [A saia da borda externa sobe 6 mm acima da pista] → Ela fica no plano da
  borda da tinta, sem colisão. Não tem efeito no movimento.
