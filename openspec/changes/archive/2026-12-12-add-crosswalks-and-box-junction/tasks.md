# Tasks

Pré-requisito: `add-bike-lane-markings` implementada (malhas `M_paint_white` e
`M_paint_yellow`, materiais `road_paint_white` e `road_paint_yellow`).

## 1. Capturas "antes"

- [x] 1.1 Criar `tools/capture_intersection_markings.gd` com as vistas: elevada à noite, olhando o cruzamento de uma esquina (como a foto de referência); de topo no cruzamento inteiro; na altura do jogador sobre uma faixa da rua e sobre uma faixa da avenida; e de dia na chuva. Gerar `--tag=antes` em `docs/capturas/cruzamento/` e verificar que os arquivos existem e mostram o cruzamento sem pintura.

## 2. Checagens novas (primeiro falhando)

- [x] 2.1 Em `tools/validate_scenario.gd`, adicionar as checagens `45a`–`45h` de D6 (sobre `_region_tris`, que já inclui a tinta), e estender `17` para aceitar tinta nas faixas de pedestre e na área de conflito. Verificar que `45a`, `45b`, `45d`, `45e`, `45g` e `45h` falham no código atual, e que `17`, `44ck` e as demais passam.

## 3. Geometria (D1–D5)

- [x] 3.1 Adicionar em `ScenarioPlan` as constantes e as funções que devolvem os retângulos das 6 faixas de pedestre e dos 3 retângulos da área de conflito, com as medidas de D1 e D2. Verificar com a checagem de cenário que os retângulos batem com as tabelas do design.
- [x] 3.2 Implementar `_build_intersection_paint()` em `ScenarioBuilder`, chamado depois de `_build_bike_lanes()`: listras em `M_paint_white`, e borda mais quadriculado recortado (D3) em `M_paint_yellow`, tudo em `ROAD_Y + 0,006`. Verificar que todas as checagens de `validate_scenario.gd` passam.
- [x] 3.3 Rodar `measure_scenario_cost.gd` e verificar que as malhas continuam em 188 e que os triângulos ficam dentro do teto (~+470). Se passar do teto, parar e perguntar antes de mexer no gate.

## 4. Verificação final

- [x] 4.1 Rodar `./run_tests.sh` completo (em segundo plano) e verificar que as 7 suítes passam, inclusive a travessia a pé de `validate_scenario_runtime` (`10`).
- [x] 4.2 Gerar `--tag=depois` com `tools/capture_intersection_markings.gd` e verificar visualmente, contra a foto de referência: listras regulares nos quatro braços, quadriculado amarelo com borda, ciclovia atravessando inteira, tinta sem cintilar na vista elevada e molhada na chuva. Registrar os pares em `docs/RELATORIO-faixas-e-area-de-conflito.md` (novo).
- [x] 4.3 Rodar `openspec validate add-crosswalks-and-box-junction --strict` e verificar que passa.

## Workflow follow-up

- Arquivar `add-bike-lane-markings` antes desta change.
- No arquivamento desta, atualizar à mão o `## Purpose` de `openspec/specs/street-markings/spec.md` para descrever a pintura permitida (ciclovia, faixas de pedestre e área de conflito).
