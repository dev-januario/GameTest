# Tasks

## 1. Capturas "antes"

- [x] 1.1 Criar `tools/capture_bike_markings.gd` com as vistas: ao longo da ciclovia na altura do jogador (1,42 m, como a foto de referência), de topo no cruzamento, rasante a 0,30 m, na chuva de dia e de noite chuvosa. Gerar `--tag=antes` em `docs/capturas/ciclovia/` e verificar que os arquivos existem e mostram a faixa vermelha lisa.

## 2. Checagens novas (primeiro falhando)

- [x] 2.1 Em `tools/validate_scenario.gd`, adicionar as checagens de D5: linhas brancas contínuas, tracejado amarelo (1,0/1,0 m, traço centrado em `x = 0`), banda nivelada sem par coplanar nem chão, e materiais de linha na chuva. Ajustar `17` (tinta branca/amarela só dentro da faixa da ciclovia) e `44ck` (aceita as chaves das linhas). Verificar que as checagens novas falham no código atual e que `17`, `44ck`, `19`, `19b` e `44cq` passam.

## 3. Materiais e geometria (D1–D4)

- [x] 3.1 Adicionar em `ScenarioPlan` as constantes das linhas (largura 0,10, margem 0,05, traço 1,0, espaço 1,0) e funções para as posições em `|z|` das três linhas. Verificar com a checagem de cenário que os valores batem com a tabela de D1.
- [x] 3.2 Adicionar `road_paint_white` e `road_paint_yellow` em `ScenarioKit` e incluí-los em `WET_SURFACES`. Verificar que `validate_atmosphere.gd` continua passando e que a checagem de chuva nova passa.
- [x] 3.3 Reescrever o topo da ciclovia em `_build_bike_lanes()`: bandas vermelhas recortadas em `M_bike`, linhas brancas em `M_paint_white` e traços amarelos em `M_paint_yellow`, mantendo as saias de 6 mm em `M_bike`. Verificar que todas as checagens de `validate_scenario.gd` passam.
- [x] 3.4 Subir `BASE_MESHES` de `measure_scenario_cost.gd` para 188, com o motivo no comentário. Verificar que o resultado é OK e que o aumento de triângulos fica perto de +420.

## 4. Verificação final

- [x] 4.1 Rodar `./run_tests.sh` completo (em segundo plano) e verificar que as 7 suítes passam.
- [x] 4.2 Gerar `--tag=depois` com `tools/capture_bike_markings.gd` e verificar visualmente: linhas brancas contínuas com margem vermelha, tracejado amarelo regular, sinalização atravessando o cruzamento, nenhuma cintilação forte na vista rasante e tinta molhada na chuva. Registrar os pares em `docs/RELATORIO-sinalizacao-ciclovia.md` (novo).
- [x] 4.3 Rodar `openspec validate add-bike-lane-markings --strict` e verificar que passa.

## Workflow follow-up

- No arquivamento, atualizar à mão o `## Purpose` de `openspec/specs/street-markings/spec.md`, que ainda diz que não há pintura branca nem amarela.
