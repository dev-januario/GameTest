# Design

## Context

A motivação está em `proposal.md`, na seção Why. Este é o estado atual que
define a solução. Todas as cotas vêm de `ScenarioPlan`; `GW = GUTTER_W = 0,35`,
`R = CORNER_RADIUS = 1,2`, `mh = AVE_MEDIAN_HALF = 3,0`,
`ex = median_end_x() = 6,0` e `cx = ex + R = 7,2`.

- **Perfil.** `curb_profile()` vai de `s = −GW` (borda da pista, `ROAD_Y`) até
  `s = CURB_W` (borda interna do topo). As faixas com `s ≤ 0` são o pano de
  sarjeta, que desce até `ROAD_Y − GUTTER_DIP` (0,002). A borda externa do pano
  fica exatamente em `ROAD_Y`. Por isso qualquer superfície de pista que
  sobreponha o pano fica coplanar com ele nessa borda, ou o esconde.
- **Convenção da rua.** O asfalto cede `GW` metros na borda
  (`street_asphalt_edge() = 5,65`, `avenue_asphalt_edge() = 13,25`), e o pano de
  sarjeta ocupa esse espaço. As larguras nominais não mudam.
- **Canteiro.** A guia é uma sequência única de estações (`median_curb_path`)
  extrudada por `_curb_path`, que hoje recebe `with_gutter = false`. O que fica
  entre a rua e o canteiro está em `_build_asphalt`: a tira de asfalto
  `5,65 < |x| ≤ 6,0`, `|z| ≤ 4,6`, e os recortes dos cantos
  (`median_corner_asphalt_polygon`, o quadrado `[ex, cx] × [mh − R, mh]` menos o
  quarto de disco de raio R), ambos em `ROAD_Y`. A ciclovia é uma faixa única
  `x ∈ [−50, 50]`, `|z| ∈ [3,0 ; 4,6]`, em `ROAD_Y + 0,006`.
- **Praça.** A laje da praça vai de `|z| = 46,2` a 50, com `|x| ≤ 8`. A guia da
  praça é um `_curb_run` de `x = −8` a `+8` em `|z| = 46`, sem sarjeta, sem
  escoamento e sem colisão. O asfalto da rua vai até `|z| = 46`. As guias da rua
  (`|x| = 6`, com sarjeta, bocas de lobo e escoamento) terminam em `|z| = 46` com
  tampa perpendicular. A calçada da rua (`6,2 ≤ |x| ≤ 8`) termina em 46.
- **Validação.** `44ba` e `44ba2` contam pares coplanares em todas as camadas.
  `44ci` e `44cj` amostram a região da ponta do canteiro. `44bc`–`44bg` procuram
  a assinatura do perfil, mas com `exige_sarjeta = false` para canteiro e praça.
  `44cc` exige asfalto em `|x| = ex − 0,10`, que passa a ser sarjeta.
- **Colisão.** O chão tem uma caixa de colisão em `y = 0` que cobre o cenário
  inteiro. A colisão da guia começa no pé da face (`s = −0,02`). O pano de
  sarjeta já é caminhável no nível da pista em toda a rua.

## Goals / Non-Goals

**Goals:**

- Sarjeta visível de cima em todo o contorno do canteiro e em toda a borda da
  praça voltada para a rua, com o perfil e as seções das guias da rua.
- Nenhuma superfície coplanar nova, nenhum chão ou grama exposto e nenhuma
  superfície horizontal virada para baixo (`44ca`).
- Reaproveitar as primitivas atuais (`_curb_section`, `swept_sections`,
  `arc_points`) em vez de criar geometria própria para essas bordas.

**Non-Goals:**

- Não adicionar bocas de lobo nem película de escoamento da chuva nas sarjetas
  novas.
- Não arredondar os cantos internos entre a praça e a rua (continuam vivos, em
  90°).
- Não mudar a largura do canteiro, a cota e o limite externo da ciclovia, a
  colisão nem o grafo de vias (GPS e minimapa).

## Decisions

### D1. A ciclovia cede `GW` à sarjeta do canteiro

**Decisão**: a pintura da ciclovia passa a começar em
`|z| = AVE_BIKE_INNER + GUTTER_W = 3,35`, por um helper novo
(`ScenarioPlan.bike_paint_inner()`). `AVE_BIKE_INNER` continua 3,0 e passa a
ser lido como "linha da guia do canteiro"; `AVE_BIKE_W` continua 1,6 e inclui
o pano. A faixa é uniforme de `x = −50` a `+50`. No cruzamento, a faixa
`3,0–3,35` fica sobre o asfalto da rua.

**Alternativas**:

- *Manter a ciclovia em 3,0.* A ciclovia fica 6 mm acima do pano e esconde a
  sarjeta inteira. O requisito não seria cumprido.
- *Recuar a guia do canteiro para `|z| = 2,65`.* Viola "Median keeps its nominal
  width" e mexe na grama, na passarela, nas árvores e nos postes do canteiro.
- *Estreitar só ao longo do canteiro e manter 1,6 m no cruzamento.* Cria um
  degrau na pintura em `|x| ≈ 6–7,2` sem ganho funcional.

### D2. Saia vertical na borda interna da ciclovia

**Decisão**: a borda interna da pintura ganha um quad vertical, voltado para o
canteiro, de `ROAD_Y` a `ROAD_Y + 0,006`, no material da ciclovia.
**Motivo**: a borda externa do pano está em `ROAD_Y` e a pintura começa 6 mm
acima. Sem a saia, de um ângulo rasante, a fresta deixa ver o plano de grama em
`y = −0,10` por baixo da pintura. Um quad vertical não entra nas sondas de
superfície horizontal nem nas de coplanaridade.

### D3. Pavimento da ponta do canteiro em volta da sarjeta

**Decisão**:

- Remover a tira `5,65 < |x| ≤ 6,0` de `_build_asphalt`. Em `|z| ≤ mh − R`, a
  sarjeta da ponta (`s ∈ [−GW ; 0]` com outward `(sx, 0)`) ocupa exatamente
  `5,65 ≤ |x| ≤ 6,0`. Em `|z| ≥ 3,35`, a ciclovia cobre.
- `median_corner_asphalt_polygon(sx, sz)` passa a ser o quadrado
  `[ex − GW ; cx] × [mh − R ; mh + GW]` menos o quarto de disco de raio
  `R + GW`, com o mesmo centro e a mesma varredura de `arc_points` usados pela
  guia. Como cada ponto externo do pano é `estação − radial·GW`, sobre o mesmo
  ângulo, as cordas do polígono coincidem com a aresta externa do pano. Os dois
  só se tocam pela aresta.

Cobertura resultante em `5,65 ≤ |x| ≤ 7,2`, `|z| ≤ 4,6`:

| Região | Dono |
|---|---|
| `\|z\| ≤ 1,8` (ponta reta) | pano da ponta (`5,65–6,0`) e guia |
| `1,8 ≤ \|z\| ≤ 3,35` | recorte de asfalto, anel do pano (raio 1,2 a 1,55) e guia |
| `3,35 ≤ \|z\| ≤ 4,6` | ciclovia |
| `\|x\| < 5,65` | asfalto da rua (sem mudança) |

**Alternativa**: manter a tira e recortá-la em volta do pano. É mais polígono
para o mesmo resultado, e a tira só existia para tapar o vão que agora é do pano.

### D4. Praça: guia de `−6` a `+6`, asfalto até 45,65

**Decisão**: a guia da praça passa a ir de `x = −STREET_ASPHALT_HALF` a
`+STREET_ASPHALT_HALF`, com sarjeta (`with_gutter = true`), ainda sem escoamento
e sem colisão própria (a caixa da praça e o chão cobrem). O asfalto da rua
termina em `STREET_ASPHALT_END − GW` (helper
`ScenarioPlan.street_asphalt_end_edge()`). A calçada da rua (`6,2 ≤ |x| ≤ 8`)
passa a ir até `STREET_ASPHALT_END + CURB_W = 46,2` e encosta pela aresta na
laje da praça, que já começa em 46,2. Assim ela assume a faixa de 0,20 m que a
guia antiga da praça cobria entre `|x| = 6,2` e `8`.

**Alternativa**: manter a guia de `−8` a `+8` e ligar a sarjeta só em
`|x| ≤ 6`. O pedaço de `6` a `8` continuaria sendo uma guia enterrada sob o fim
da calçada, e o cruzamento com a sarjeta da rua continuaria sem solução.

### D5. Canto em meia-esquadria entre a guia da rua e a da praça

**Decisão**: `_curb_run` ganha dois parâmetros opcionais, `miter_a` e `miter_b`.
Cada um é o outward da seção da ponta correspondente, e quando é diferente de
zero a seção daquela ponta é calculada com ele em vez do outward do trecho, e a
tampa daquela ponta é omitida. No canto `(sx, sz)`, as duas guias usam na
estação comum `(sx·6, sz·46)` o outward **não normalizado** `(sx, sz)`, que é a
soma dos dois outwards. O ponto `estação + (sx, sz)·s` é exatamente a interseção
das duas retas deslocadas de `s`, então a seção é a meia-esquadria correta para
todo ponto do perfil: o pano vai até `(5,65 ; 45,65)` e o topo até
`(6,2 ; 46,2)`. As duas guias geram a mesma seção, e o vão é zero por
construção.

`_curb_section` passa a usar `outward.normalized()` para as normais. Para todos
os chamadores atuais isso não muda nada, porque já passam outward unitário.

**Alternativas**:

- *Um único `_curb_path` contornando rua → praça → rua.* Perde os recortes das
  bocas de lobo e o registro do escoamento das guias da rua, que só existem em
  `_curb_run`.
- *Arredondar o canto com `R`.* Muda o desenho da calçada e da praça, que está
  fora do escopo.
- *Parar as duas sarjetas antes do canto.* Abre um quadrado de chão exposto ou
  exige uma peça de remendo coplanar.

### D6. Sem película de água nem boca de lobo nas sarjetas novas

**Decisão**: o canteiro e a praça continuam fora de `_gutter_runs`. A película
da guia da rua continua terminando perpendicular em `|z| = 46`. Ela passa uns
centímetros sobre a metade da meia-esquadria que é da praça, em
`ROAD_Y + 0,004`, acima do pano e sem coplanaridade. Esse resíduo visual é
aceitável e só aparece na chuva.

### D7. Validação

- `44bc`–`44bg`: canteiro e praça passam a ter `exige_sarjeta = true`.
- `44cc`: o ponto "antes da ponta" passa para `ex − GW − 0,10` (asfalto), e
  entra um ponto em `ex − 0,10` que deve ser `curb` abaixo de `ROAD_Y`.
- `44ce`: os offsets passam a incluir os pontos do pano (`s = −GW` e `−0,12`).
- **Nova `44cl`**, sarjeta do canteiro visível: em cada segmento de
  `median_curb_path` com `|x| ≤ 12`, mais amostras espaçadas nas laterais até o
  fim da avenida, a superfície de topo voltada para cima em `s = −0,07` e
  `s = −0,25` deve ser `curb` com `y < ROAD_Y`.
- **Nova `44cm`**, sarjeta da praça visível: o mesmo teste ao longo de
  `|x| ≤ 5,6` em `|z| = 46`, nas duas praças.
- **Nova `44cn`**, meia-esquadria: nos 4 cantos, os pontos do perfil
  `estação + (sx, sz)·s` existem como vértices de `M_curb` (tolerância de
  0,5 mm), e uma grade densa em `[4,5 ; 8] × [45,3 ; 46,6]` (offsets
  irracionais) não tem par coplanar e, olhando só as faces voltadas para cima,
  não mostra chão.
- `44ci` e `44cj` continuam valendo com a geometria nova. Elas cobrem
  coplanaridade e chão exposto na ponta do canteiro.

## Risks / Trade-offs

- [A pintura da ciclovia fica com 1,25 m] → A largura nominal continua 1,6 m
  (`14.` não muda), e o pano de concreto é parte da faixa ciclável, como numa
  ciclovia junto à guia de verdade. O efeito visual aparece nas capturas.
- [Normal da seção em meia-esquadria] → Com o outward normalizado para a
  normal, o sombreamento da face no canto é a média das duas guias. Pode
  aparecer um leve vinco de luz na diagonal, o que é esperado num canto vivo.
- [Mais triângulos] → Cerca de 800 triângulos a mais (pano do canteiro nos dois
  lados e pano da praça). O número de draws não muda, porque o material é o
  mesmo `M_curb`. `measure_scenario_cost.gd` mede isso.
- [Checagens antigas que assumiam asfalto em `|x| = 5,9`] → Ajustadas em D7. A
  sonda de colisão `21d` (runtime) em `ex − 0,15` continua batendo no chão
  (`y = 0`) e passa sem mudança.

## Migration Plan

Não há dados nem estado persistido: o cenário é gerado a cada execução. Para
reverter, basta reverter o commit.
