# Tasks

## 1. Capturas "antes"

- [x] 1.1 Criar `tools/capture_avenue_markings.gd` (jogador escondido, como em `capture_street_markings.gd`) com estas vistas:
  - de topo no lado `x < 0` do cruzamento, pista `z > 0` (como o desenho);
  - de topo no braço `x > 0` inteiro;
  - na altura do jogador, na calçada da avenida, olhando a retenção da pista que chega;
  - na altura do jogador, olhando a pista que sai, depois do cruzamento;
  - rasante sobre a retenção;
  - de dia na chuva;
  - à noite na chuva.

  Gerar `--tag=antes` em `docs/capturas/avenida/` e verificar que os arquivos existem e mostram a avenida sem sinalização nas pistas.

## 2. Checagens novas (primeiro falhando)

- [x] 2.1 Em `tools/validate_scenario.gd`, estender `_paint_allowed_at` (checagem `17`) com as áreas de D6 e adicionar `_test_avenue_class_markings()` com as checagens `47a`–`47i`, com o lado da aproximação calculado pelo próprio teste. Verificar que as checagens que dependem da classe e da tinta nova falham no código atual e que `17`, `46a`–`46i` e as demais continuam passando.

## 3. Classe avenida e braços (D1, D2, D4)

- [x] 3.1 Em `scripts/scenario/street_class.gd`, adicionar o id `AVENUE`, as constantes `LANE_SOLID_LEN`, `LANE_DASH` e `LANE_GAP`, e `_avenue(arm)` com as peças de D3. Verificar com uma chamada de teste que o braço `x > 0` devolve a retenção em `13,0 ≤ x ≤ 13,4`, `−13,05 ≤ z ≤ −4,8` (pista `z < 0`).
- [x] 3.2 Adicionar `ScenarioPlan.avenue_arms()` com os dois braços e os campos de D4, sem mudar nenhuma medida existente. Verificar que `47a` passa.

## 4. Pintura (D5)

- [x] 4.1 Fazer `_build_street_class_paint()` percorrer também `ScenarioPlan.avenue_arms()`. Verificar que todas as checagens de `validate_scenario.gd` passam. Revisar caso a caso qualquer checagem antiga que esperava asfalto num ponto da avenida que agora é tinta.
- [x] 4.2 Rodar `measure_scenario_cost.gd` e verificar que as malhas continuam em 188 e que os triângulos ficam dentro do teto (cerca de +100). Se passar do teto, parar e perguntar antes de mexer no gate.

## 5. Verificação final

- [x] 5.1 Rodar `./run_tests.sh` completo (em segundo plano) e verificar que as 7 suítes passam.
- [x] 5.2 Gerar `--tag=depois` com `tools/capture_avenue_markings.gd` e verificar visualmente, contra o desenho:
  - retenção e linha contínua só na pista que chega, nos dois braços;
  - tracejado começando logo depois da faixa de pedestre na pista que sai;
  - vagas junto à calçada nas quatro pistas;
  - tinta sem cintilar na vista rasante e molhada na chuva.

  Registrar os pares em `docs/RELATORIO-sinalizacao-avenida.md` (novo), com a tabela de medidas, o sentido de cada pista e as diferenças do desenho que ficaram de fora (cores da ciclovia, X da área de conflito).
- [x] 5.3 Rodar `openspec validate add-avenue-lane-markings --strict` e verificar que passa.

## Workflow follow-up

- No arquivamento, atualizar à mão o `## Purpose` de `openspec/specs/street-markings/spec.md` (a avenida deixa de ser sem marcação) e o de `openspec/specs/street-classes/spec.md` (passa a incluir a classe avenida).
