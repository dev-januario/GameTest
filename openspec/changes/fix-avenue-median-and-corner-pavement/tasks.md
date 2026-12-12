# Tasks

## 1. Linha de base e captura do defeito

- [x] 1.1 Rodar `./run_tests.sh` e registrar o total de checagens que passam e o orçamento de draws/prims atuais em `docs/RELATORIO-canteiro-e-esquinas.md` (novo); verificar que o relatório existe com os números.
- [x] 1.2 Estender `tools/capture_median_plaza.gd` (ou criar `tools/capture_median_end.gd`) com câmeras nos pontos das 5 imagens do usuário: ponta leste e oeste do canteiro, esquina (+1,−1)/(−1,+1) com laje faltando, esquina com triângulo de grama na pista e a vista da avenida a partir da rua; salvar as capturas "antes" em `docs/capturas/` e verificar que os defeitos aparecem nelas.

## 2. Orientação das superfícies horizontais (D1, D9)

- [x] 2.1 Em `tools/validate_scenario.gd`, adicionar a checagem "nenhum triângulo quase horizontal de topo virado para baixo" para as malhas `asphalt*`, `sidewalk`, `curb`, `median*`, `bike`, `plaza`; verificar que ela FALHA no código atual (laje de esquina e recorte de asfalto).
- [x] 2.2 Adicionar a `_surfaces_at`/`_top_surface_at` um modo que ignora triângulos virados para baixo e fazer `44am` e a amostragem da pista ao redor do arco (fora da guia) usarem esse modo; verificar que falham no código atual nos quadrantes (+1,−1) e (−1,+1).
- [x] 2.3 Corrigir `ScenarioMesh._polygon_horizontal()` para decidir a ordem de cada triângulo pela normal real (mesma convenção de `commit()`/`quad_facing`), sem usar a área do contorno; verificar com `./run_tests.sh` que 2.1 e 2.2 passam nos 4 quadrantes e que `44ba` (coplanares) continua passando.
- [x] 2.4 Capturar as esquinas das imagens 3 e 4 depois da correção; verificar visualmente que a laje está completa e que não há triângulo de grama na pista.

## 3. Geometria da ponta do canteiro (D2, D3, D5)

- [x] 3.1 Em `ScenarioPlan`, extrair um helper de arco de concordância (centro, raio, ângulo inicial, varredura, `CORNER_SEGMENTS`) e fazer `corner_return()` usá-lo; verificar que `_test_corner_returns` e `_test_corner_arc_continuity` passam sem mudança de resultado.
- [x] 3.2 Adicionar a `ScenarioPlan` o contorno da guia do canteiro por lado (`median_curb_path(sx)`: reta da ponta em `|x| = STREET_ASPHALT_HALF`, dois arcos de `CORNER_RADIUS` com centros em `(sx·7,2 ; ±1,8)`, laterais até o fim da avenida) e os polígonos de grama com canto arredondado (raio interno `CORNER_RADIUS − CURB_W`); adicionar checagem em `validate_scenario.gd` de que a ponta está em `|x| = 6,0` e o raio é `CORNER_RADIUS`, e verificar que passa.
- [x] 3.3 Reescrever `_build_median()` para extrudar a guia por esse caminho com `_curb_section` + `swept_sections` em uma única sequência de estações (laterais, arcos e ponta), sem as faixas de sarjeta, e remover `_median_nose()`; verificar com uma sonda de continuidade (estilo `_test_corner_arc_continuity`) que o vão entre seções vizinhas é zero em toda a guia do canteiro.
- [x] 3.4 Emitir a passarela em `CURB_H` de `6,2` até o fim (`|z| ≤ 1,2`) e as duas faixas de grama (`1,2 ≤ |z| ≤ 2,8`) com o canto arredondado; verificar com a sonda de coplanares (`44ba`) que não há sobreposição entre passarela, grama e topo da guia, e por amostragem que nenhuma grama está fora do contorno da guia.
- [x] 3.5 Atualizar `ScenarioPlan.ground_y()` e `ScenarioBuilder._is_paved()` para o canteiro começar na guia da rua (passarela a partir de `6,2`); verificar que as checagens de vegetação e de postes do canteiro (`40c`) continuam passando.

## 4. Pavimento e colisão na frente do canteiro (D6, D8)

- [x] 4.1 Adicionar os dois recortes de asfalto por ponta (entre o arco da guia e o quadrado do canto, `6,0 ≤ |x| ≤ 7,2`, `1,8 ≤ |z| ≤ 3,0`), mantendo a tira `5,65–6,0`; adicionar em `validate_scenario.gd` a amostragem densa (com o modo "só faces para cima") de `5,6 ≤ |x| ≤ 8,0`, `|z| ≤ 4,6` nos dois lados, e verificar zero amostras de grama/chão.
- [x] 4.2 Trocar a caixa de colisão do canteiro por caixa sem os quadrados dos cantos + caixas finas por segmento de arco (mesma rotina das esquinas); verificar em `tools/validate_scenario_runtime.gd` com raios para baixo que a ponta, os cantos e a passarela retornam `CURB_H` e que os recortes de asfalto retornam nível de pista.

## 5. Ciclovia contínua (D7)

- [x] 5.1 Emitir cada ciclovia como faixa única `x ∈ [−HALF ; HALF]` na cota atual; adicionar em `validate_scenario.gd` amostragem da ciclovia em `|x| ≤ 6,0` (sobre o cruzamento) resolvendo para `bike`, e verificar que passa junto com `18`/`19` e `44ba`.

## 6. Integração

- [x] 6.1 Rodar `./run_tests.sh` completo e verificar que todas as suítes passam, que draws ficaram iguais ou menores que a linha de base de 1.1 e que prims ficaram dentro da tolerância de 10% de `tools/measure_scenario_cost.gd` (registrar no relatório). Critério de prims ajustado com aceite do usuário: +278 triângulos (+0,8%) pelos cantos arredondados do canteiro.
- [x] 6.2 Gerar as capturas "depois" nos mesmos pontos de 1.2 e anexar ao relatório o par antes/depois de cada uma das 5 imagens; verificar visualmente: ponta alinhada à guia da rua, cantos iguais às esquinas, sem grama na frente nem na pista, passarela rente, ciclovia contínua.
- [x] 6.3 Rodar `openspec validate fix-avenue-median-and-corner-pavement --strict` e verificar que passa.

## Workflow follow-up

- Antes de aplicar, arquivar `refine-urban-geometry-and-materials` e decidir o
  conflito do cenário "Median edge uses the full curb profile" (sarjeta na borda
  do canteiro) registrado em `design.md` — D4.
- Depois de implementado e validado, arquivar esta mudança.
