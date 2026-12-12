# Tasks

## 1. Linha de base e capturas "antes"

- [x] 1.1 Estender `tools/capture_median_end.gd` com vistas da praça: uma perspectiva da pista da rua olhando a borda da praça e o canto `(+6 ; +46)`, e vistas de topo de um canto praça × rua e da praça inteira. Verificar que o script roda e grava os PNGs novos.
- [x] 1.2 Gerar as capturas "antes" (`--out=docs/capturas/ --tag=antes`) e verificar que a guia do canteiro e a borda da praça aparecem sem pano de sarjeta.
- [x] 1.3 Rodar `tools/validate_scenario.gd` e anotar o total de checagens e os números de `measure_scenario_cost.gd` (draws e triângulos) em `docs/RELATORIO-sarjeta-canteiro-e-praca.md` (novo). Verificar que o relatório existe com esses números.

## 2. Checagens novas (primeiro falhando)

- [x] 2.1 Em `tools/validate_scenario.gd`, ligar `exige_sarjeta` do canteiro e da praça em `44bc`–`44bg`, incluir os pontos do pano em `44ce` e adicionar `44cl` (sarjeta do canteiro visível de cima) e `44cm` (sarjeta da praça visível de cima), conforme D7. Verificar que as quatro falham no código atual.
- [x] 2.2 Adicionar `44cn` (meia-esquadria praça × rua: seção compartilhada nos 4 cantos e grade densa sem coplanar nem chão) e ajustar `44cc` para o asfalto em `ex − GW − 0,10` e a sarjeta em `ex − 0,10`. Verificar que `44cn` e o novo `44cc` falham no código atual.

## 3. Sarjeta do canteiro (D1, D2, D3)

- [x] 3.1 Em `ScenarioPlan`, adicionar `bike_paint_inner()` e recalcular `median_corner_asphalt_polygon()` como o quadrado `[ex − GW ; cx] × [mh − R ; mh + GW]` menos o quarto de disco de raio `R + GW`. Verificar com uma checagem em `validate_scenario.gd` que a área do polígono é igual a `(R + GW)² − π(R + GW)²/4`, dentro da tolerância da poligonal.
- [x] 3.2 Em `ScenarioBuilder`, ligar a sarjeta em `_build_median()`, fazer a ciclovia começar em `bike_paint_inner()` com a saia vertical da borda interna e remover a tira `5,65–6,0` de `_build_asphalt()`. Verificar que `44cl`, `44ce` e `44cc` passam e que `19`, `44ci`, `44cj`, `44ck` e `44ca` continuam passando.

## 4. Sarjeta da praça e meia-esquadria (D4, D5)

- [x] 4.1 Em `_curb_run`, adicionar `miter_a`/`miter_b` (seção da ponta com o outward dado, sem tampa) e fazer `_curb_section` usar o outward normalizado nas normais. Verificar que `44ax`, `44ce`, as checagens das esquinas e as das bocas de lobo continuam passando sem mudança de resultado.
- [x] 4.2 Adicionar `ScenarioPlan.street_asphalt_end_edge()`, terminar o asfalto da rua nele, estender a calçada da rua até `STREET_ASPHALT_END + CURB_W`, trocar a guia da praça para `|x| ≤ STREET_ASPHALT_HALF` com sarjeta e meia-esquadria nas duas pontas, e passar a meia-esquadria na ponta da praça das guias da rua. Verificar que `44cm`, `44cn` e `44bg` passam e que `44ba`, `44ba2`, `44bb`, `44k`, `44l` e `44p` continuam passando.

## 5. Integração

- [x] 5.1 Rodar `./run_tests.sh` completo (cerca de 12 min, em segundo plano) e verificar que todas as suítes passam, inclusive `validate_scenario_runtime.gd` (`21c`/`21d`). Registrar no relatório os draws (iguais aos de 1.3) e os triângulos (aumento de até cerca de 1 mil) medidos por `measure_scenario_cost.gd`.
- [x] 5.2 Gerar as capturas "depois" (`--tag=depois`) nos mesmos pontos de 1.1/1.2 e anexar ao relatório os pares antes/depois. Verificar visualmente: sarjeta contínua em volta do canteiro e ao longo da praça, ciclovia encostada na sarjeta, canto da praça sem vão, sem grama nem chão exposto.
- [x] 5.3 Rodar `openspec validate add-gutter-to-median-and-plaza-edges --strict` e verificar que passa.

## Workflow follow-up

- Arquivar a change depois da revisão do usuário (`/openspec-archive-change`), fazendo o sync dos deltas de `urban-surface-continuity` e `street-markings`.
