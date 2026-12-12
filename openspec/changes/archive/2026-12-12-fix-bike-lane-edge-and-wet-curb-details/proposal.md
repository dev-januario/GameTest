# Proposal

## Why

As vistas de chuva, noite e câmera rasante, que ficaram sem conferência depois de
`add-gutter-to-median-and-plaza-edges`, mostraram três defeitos visíveis durante
o jogo. As sondas de 2026-12-12 os mediram assim:

1. **Linha de grama na borda externa da ciclovia.** A tinta da ciclovia fica em
   `ROAD_Y + 0,006`, e o asfalto da avenida em `ROAD_Y`. Na borda `|z| = 4,6`
   sobra uma fresta vertical de 6 mm sem nada, e por ela se vê o plano de grama
   (`y = −0,10`) por baixo da tinta. Com a câmera do jogador a 1,0 m de altura,
   a linha verde já aparece com 2 a 3 px (RGB 59,83,65), e ela percorre os
   2 × 100 m da avenida. O defeito é anterior à última change: a borda interna
   ganhou uma saia nela, a externa não.
2. **A água da guia da rua invade o canto da praça.** A película de escoamento
   termina com corte reto em `|z| = 46`, mas a guia da rua termina agora em
   meia-esquadria. Cerca de 0,3 m de água caem sobre a metade do canto que
   pertence à praça, onde a sarjeta está seca. O degrau de brilho fica visível
   de perto na chuva.
3. **Brilho em blocos nas guias curvas quando molhadas.** `ScenarioMesh.commit()`
   usa normal plana por triângulo. Cada um dos 12 segmentos dos arcos (as 4
   esquinas da rua e os 4 cantos do canteiro) é um plano, e com o concreto
   molhado o reflexo de um poste acende um segmento inteiro como um retângulo
   claro, em vez de deslizar pela curva. Isso aparece de dia na chuva e,
   principalmente, à noite na chuva.

## What Changes

- **Saia na borda externa da ciclovia.** A borda `|z| = AVE_BIKE_OUTER` ganha o
  mesmo quad vertical da borda interna (de `ROAD_Y` até a tinta), voltado para a
  avenida. As duas bordas da tinta passam a ser fechadas.
- **Película de água recortada na meia-esquadria.** A ponta da película da guia
  da rua que encontra a praça passa a terminar na diagonal da meia-esquadria,
  sem passar para o lado da praça.
- **Sombreamento suave ao longo das guias curvas.** O meio-fio (retas, arcos das
  esquinas e guia do canteiro) passa a ter normais por vértice. Elas são
  contínuas ao longo do caminho, para que o arco não seja facetado, e continuam
  vivas entre as faixas do perfil, para que sarjeta, face, chanfro e topo
  mantenham as arestas. As retas não mudam visualmente.
- **Validação.** Novas checagens em `tools/validate_scenario.gd`: as duas bordas
  da ciclovia fechadas em todo o comprimento, a película sem passar da
  meia-esquadria e as normais contínuas entre segmentos vizinhos dos arcos. Uma
  ferramenta de captura com vistas de chuva, noite chuvosa e câmera rasante
  registra o antes e o depois.

## Capabilities

### New Capabilities

Nenhuma.

### Modified Capabilities

- `urban-surface-continuity`: novos requisitos para a fresta entre superfícies
  empilhadas da pista (tinta sobre asfalto) e para o sombreamento contínuo das
  guias curvas.
- `street-infrastructure`: novo requisito para a película de escoamento ficar
  dentro da própria sarjeta, inclusive no canto em meia-esquadria.

## Impact

**Código**

- `scripts/scenario/scenario_builder.gd`: `_build_bike_lanes()` (saia externa),
  `build_gutter_flow()` e o registro em `_gutter_runs` (ponta em
  meia-esquadria), e `_curb_section()` (normais por faixa).
- `scripts/scenario/scenario_mesh.gd`: buffer opcional de normais por vértice,
  usado por `commit()` quando presente, e `swept_sections()` passando as normais
  de cada faixa.

**Testes e ferramentas**

- `tools/validate_scenario.gd`: checagens novas das bordas da ciclovia, da
  película na meia-esquadria e da continuidade das normais.
- `tools/capture_wet_edges.gd` (novo): capturas de chuva, noite chuvosa e
  câmera rasante.

**Depende de**: `add-gutter-to-median-and-plaza-edges`, cuja meia-esquadria e
saia interna ainda não estão commitadas. Recomenda-se arquivá-la antes.

**Fora do escopo (opcional, pode entrar se o usuário quiser)**: película de água
e bocas de lobo nas sarjetas novas do canteiro e da praça. Na chuva elas ficam
molhadas (o concreto entra na molhagem), mas sem água correndo. Nenhum requisito
exige isso hoje, e o canteiro precisaria de recortes de boca de lobo no
`_curb_path`.

**Não muda**: geometria, cotas, larguras, colisão, materiais, iluminação,
número de draws.
