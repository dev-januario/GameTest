# Proposal

## Why

A spec `urban-surface-continuity` exige, no requisito "Uniform curb profile on
every raised edge", que a borda do canteiro central e a borda da praça voltada
para a rua tenham pano de sarjeta do lado da pista. O código não cumpre: a guia
do canteiro (`ScenarioBuilder._build_median` → `_curb_path(..., false)`) e a
borda da praça (`_build_plazas` → `_curb_run(..., with_gutter=false, ...)`)
omitem as faixas de sarjeta. Na hora do sync (2026-12-12) a spec foi mantida como
escrita, e adicionar a sarjeta ficou como trabalho futuro. Esta change faz esse
trabalho.

Não basta trocar o `false` por `true`, porque a sarjeta cairia em lugares que
hoje já têm dono:

- **Canteiro, laterais e cantos.** A sarjeta ocupa `3,00 ≤ |z| ≤ 3,35`, embaixo
  da ciclovia (`AVE_BIKE_INNER = 3,0` a `AVE_BIKE_OUTER = 4,6`, em
  `ROAD_Y + 0,006`). A ciclovia fica 6 mm acima e esconderia a sarjeta inteira.
- **Canteiro, ponta.** A sarjeta ocupa `5,65 ≤ |x| ≤ 6,00`, exatamente a tira de
  asfalto do cruzamento desenhada em `_build_asphalt`. Nos cantos, o anel de
  sarjeta (raio 1,20 a 1,55) cai sobre os recortes de
  `median_corner_asphalt_polygon`, que estão em `ROAD_Y`, a mesma cota da borda
  externa da sarjeta.
- **Praça.** A sarjeta ocupa `45,65 ≤ |z| ≤ 46,00`, embaixo do fim do asfalto da
  rua (`STREET_ASPHALT_END = 46`). Nos dois cantos onde a praça encontra a guia
  da rua (`|x| = 6`), as duas sarjetas se cruzariam no quadrado
  `[5,65 ; 6,00] × [45,65 ; 46,00]`.

## What Changes

- **Sarjeta na guia do canteiro.** A guia do canteiro passa a ser extrudada com o
  perfil completo (sarjeta, face, chanfro e topo) ao longo de todo o caminho
  `median_curb_path`: laterais, cantos arredondados e ponta reta.
- **Ciclovia cede a largura da sarjeta.** A pintura vermelha passa a começar na
  borda externa da sarjeta do canteiro (`|z| = AVE_BIKE_INNER + GUTTER_W = 3,35`).
  A borda externa (4,6) e a cota não mudam. É a mesma convenção da rua e da
  avenida: a sarjeta ocupa parte da faixa vizinha, e a largura nominal de 1,6 m
  passa a incluir o pano de sarjeta. **BREAKING** para o requisito "Preserved
  surfaces" de `street-markings`, que hoje congela os limites laterais da
  ciclovia.
- **Pavimento da ponta do canteiro refeito em volta da sarjeta.** A tira de
  asfalto `5,65–6,00` sai, e a sarjeta da ponta assume esse espaço. Os recortes
  de asfalto dos cantos passam a ser o quadrado
  `[5,65 ; 7,20] × [1,80 ; 3,35]` menos o quarto de disco de raio
  `CORNER_RADIUS + GUTTER_W`, com o mesmo arco e a mesma resolução da sarjeta. A
  pista toca a sarjeta só pela aresta, sem sobreposição.
- **Sarjeta na borda da praça.** A guia da praça passa a ter o perfil completo
  entre as duas guias da rua (`|x| ≤ 6`). O asfalto da rua passa a terminar em
  `STREET_ASPHALT_END − GUTTER_W = 45,65`.
- **Canto em meia-esquadria entre praça e rua.** Nos quatro cantos internos onde
  a guia da rua encontra a guia da praça, as duas guias terminam numa seção
  diagonal compartilhada. A sarjeta, a face, o chanfro e o topo se encontram sem
  vão e sem sobreposição. A faixa de 0,20 m que a guia da praça cobria sobre o
  fim da calçada da rua (`6,2 ≤ |x| ≤ 8`) passa a ser laje de calçada.
- **Validação.** `tools/validate_scenario.gd` passa a exigir sarjeta no canteiro
  e na praça (`44bg`) e ganha uma checagem de sarjeta visível de cima nessas
  bordas, uma checagem da meia-esquadria e uma de superfície coplanar e chão
  exposto na borda da praça. As checagens que assumiam asfalto logo antes da
  ponta do canteiro são ajustadas.
- **Capturas.** `tools/capture_median_end.gd` ganha vistas da praça. As capturas
  antes/depois ficam em `docs/capturas/`.

## Capabilities

### New Capabilities

Nenhuma.

### Modified Capabilities

- `urban-surface-continuity`: o requisito "Uniform curb profile on every raised
  edge" ganha cenários que exigem sarjeta visível de cima no canteiro e na praça
  e um canto contínuo entre a sarjeta da praça e a da rua.
- `street-markings`: o requisito "Preserved surfaces" deixa de congelar o limite
  interno da ciclovia. A pintura começa na borda externa da sarjeta do canteiro,
  e o limite externo e a cota continuam iguais.

## Impact

**Código**

- `scripts/scenario/scenario_plan.gd`: helper da borda interna da pintura da
  ciclovia, helper do fim do asfalto da rua e `median_corner_asphalt_polygon()`
  recalculado para o raio externo da sarjeta.
- `scripts/scenario/scenario_builder.gd`: `_build_median()` (sarjeta ligada),
  `_build_bike_lanes()`, `_build_asphalt()` (sem a tira do cruzamento, rua até
  45,65), `_build_plazas()` (guia de `−6` a `+6` com sarjeta), `_build_sidewalks()`
  (calçada da rua até `46,2` e guia da rua em meia-esquadria na praça),
  `_curb_run()` (seções de ponta em meia-esquadria opcionais) e
  `_curb_section()` (normal com o outward normalizado).

**Testes e ferramentas**

- `tools/validate_scenario.gd`: `44bc`–`44bg`, `44cc`, `44ce` e novas checagens
  de sarjeta do canteiro e da praça.
- `tools/capture_median_end.gd`: vistas da praça.

**Não muda**: largura e altura do canteiro, limite externo e cota da ciclovia,
larguras de pista e calçada, raio das esquinas, perfil do meio-fio, bocas de
lobo, escoamento da chuva (as sarjetas novas não recebem película de água),
colisão (a sarjeta é caminhável no nível da pista), postes, árvores, jogador,
câmera, HUD, GPS e minimapa.
