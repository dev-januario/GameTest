# Tasks

## 1. Capturas "antes"

- [x] 1.1 Criar `tools/capture_wet_edges.gd`, com as vistas de chuva no canto da praça (perto e de topo), de noite chuvosa numa esquina da rua e num canto do canteiro, e da borda externa da ciclovia com câmera a 0,3, 1,0 e 1,42 m. Gerar `--tag=antes` em `docs/capturas/acabamento/` e verificar que aparecem a linha verde da borda externa, a película passando da meia-esquadria e o retângulo de brilho nos arcos.

## 2. Checagens novas (primeiro falhando)

- [x] 2.1 Em `tools/validate_scenario.gd`, adicionar `44cq` (as duas bordas da ciclovia fechadas), `44cr` (película dentro da meia-esquadria), `44cs` (no máximo 2 normais por ponto do perfil nas estações dos arcos) e `44ct` (arestas do perfil vivas), conforme D4. Verificar que `44cq`, `44cr` e `44cs` falham no código atual e que `44ct` passa.

## 3. Saia externa e película (D1, D2)

- [x] 3.1 Emitir a saia da borda externa em `_build_bike_lanes()`. Verificar que `44cq`, `19`, `19b`, `44ck`, `44ca` e `44ba` passam.
- [x] 3.2 Guardar `miter_a` e `miter_b` em `_gutter_runs` e fazer `build_gutter_flow()` terminar a película na diagonal. Verificar que `44cr` e `44aa`–`44ae` passam.

## 4. Normais por faixa no meio-fio (D3)

- [x] 4.1 Adicionar a `ScenarioMesh` o buffer `_nrm` com sentinela zero, `quad_smooth()` e o uso em `commit()`. Verificar com `measure_scenario_cost.gd` que draws e triângulos não mudam (antes da saia), e que a suíte de cenário continua passando.
- [x] 4.2 Fazer `_curb_section()` devolver `band_normals` (com `normal_outward` para a meia-esquadria) e `swept_sections()` emitir `quad_smooth` com elas. Verificar que `44cs` e `44ct` passam e que `44ax`, `44ce` e `44cn` e a checagem de vértices de `swept_sections` continuam passando.

## 5. Integração

- [x] 5.1 Rodar `./run_tests.sh` completo (em segundo plano) e verificar que todas as suítes passam. Verificar com `measure_scenario_cost.gd` que os draws não mudaram e que os triângulos subiram só os 4 da saia externa.
- [x] 5.2 Gerar `--tag=depois` com `tools/capture_wet_edges.gd` e verificar visualmente: nenhuma linha verde na borda externa da ciclovia nas três alturas, película terminando na diagonal e brilho contínuo nos arcos molhados. Registrar os pares em `docs/RELATORIO-acabamento-chuva-e-ciclovia.md` (novo).
- [x] 5.3 Rodar `openspec validate fix-bike-lane-edge-and-wet-curb-details --strict` e verificar que passa.

## Workflow follow-up

- Arquivar antes `add-gutter-to-median-and-plaza-edges`, porque esta change depende da meia-esquadria e da saia interna dela.
- Depois da revisão, arquivar esta change.
