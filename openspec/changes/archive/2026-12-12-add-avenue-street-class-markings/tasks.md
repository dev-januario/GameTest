# Tasks

## 1. Capturas "antes"

- [x] 1.1 Criar `tools/capture_street_markings.gd` com as vistas: na altura do jogador no spawn, olhando o braço `z > 0` em direção à avenida (como a foto de referência); de topo num braço inteiro, do cruzamento à praça (como o desenho); de topo no braço `z < 0`; rasante sobre a retenção; de dia na chuva; e à noite na chuva. Gerar `--tag=antes` em `docs/capturas/rua/` e verificar que os arquivos existem e mostram a rua só com a faixa de pedestre.

## 2. Checagens novas (primeiro falhando)

- [x] 2.1 Em `tools/validate_scenario.gd`, adicionar `_test_street_class_markings()` com as checagens `46a`–`46i` de D6, com o lado da aproximação calculado pela própria conta do teste, e estender `_paint_allowed_at` (checagem `17`) com as áreas da tabela D4 escritas no teste. Verificar que as checagens que dependem da classe e da tinta nova falham no código atual e que `17` e as demais continuam passando.

## 3. Classe de rua e braços (D1–D3)

- [x] 3.1 Criar `scripts/scenario/street_class.gd` (`class_name StreetClass`) com o id `AVENUE_CONNECTED`, as constantes de D4, a regra de mão de direção de D3 (`lado = (dir.y, −dir.x)`) e `markings(arm)`, que devolve as peças em polígonos no mundo. Verificar, com uma chamada de teste, que o braço `z > 0` devolve a retenção em `0,05 ≤ x ≤ 5,45`, `20,6 ≤ z ≤ 21,0`.
- [x] 3.2 Adicionar `ScenarioPlan.street_arms()` com os dois braços atuais (classe `AVENUE_CONNECTED`, `dir` `(0, ±1)` e as distâncias de D2), sem mudar nenhuma medida existente. Verificar que `46a` e `46b` passam.

## 4. Pintura (D4–D5)

- [x] 4.1 Implementar `_build_street_class_paint()` em `ScenarioBuilder`, chamado depois de `_build_intersection_paint()`, emitindo as peças da classe com `polygon_up` em `M_paint_white` e `M_paint_yellow` a `ROAD_Y + 0,006`. Verificar que todas as checagens de `validate_scenario.gd` passam. Revisar caso a caso qualquer checagem antiga que esperava asfalto num ponto que agora é tinta, sem afrouxar a regra geral.
- [x] 4.2 Rodar `measure_scenario_cost.gd` e verificar que as malhas continuam em 188 e que os triângulos ficam dentro do teto (cerca de +52). Se passar do teto, parar e perguntar antes de mexer no gate.

## 5. Verificação final

- [x] 5.1 Rodar `./run_tests.sh` completo (em segundo plano) e verificar que as 7 suítes passam, inclusive a caminhada de `validate_scenario_runtime`.
- [x] 5.2 Gerar `--tag=depois` com `tools/capture_street_markings.gd` e verificar visualmente, contra a foto e o desenho: linha amarela contínua perto da avenida e tracejada depois; retenção só na faixa da direita de quem vai para a avenida, nos dois braços; vagas contornadas dos dois lados; tinta sem cintilar na vista rasante e molhada na chuva. Registrar os pares em `docs/RELATORIO-sinalizacao-rua.md` (novo), com a tabela de medidas e a regra de mão de direção.
- [x] 5.3 Rodar `openspec validate add-avenue-street-class-markings --strict` e verificar que passa.

## Workflow follow-up

- No arquivamento, atualizar à mão o `## Purpose` de `openspec/specs/street-markings/spec.md` para incluir a sinalização das classes de rua.
- A classe "rua ligada a outra rua" fica para uma change futura, que deve reaproveitar `StreetClass` e `ScenarioPlan.street_arms()`.
