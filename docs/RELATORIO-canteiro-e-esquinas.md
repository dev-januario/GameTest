# Relatório — ponta do canteiro e esquinas do cruzamento

Mudança OpenSpec: `fix-avenue-median-and-corner-pavement`.

## Linha de base (antes)

`./run_tests.sh` no commit `42ed11a`, todas as suítes passando:

| Suíte | Checagens | Falhas |
|---|---|---|
| validate_project | — | 0 |
| validate_movement | 198 | 0 |
| validate_scenario | 133 | 0 |
| validate_scenario_runtime | 30 | 0 |
| validate_time | 22 | 0 |
| validate_atmosphere | 198 | 0 |
| validate_occlusion (framebuffer) | 3 | 0 |

Custo da cena (`tools/measure_scenario_cost.gd`): **186 malhas / 35 597
triângulos / 106 932 vértices**.

Capturas "antes" (`tools/capture_median_end.gd --tag=antes`) em
`docs/capturas/*_antes.png`:

- `ponta_leste_antes`, `ponta_oeste_antes`, `topo_ponta_*_antes` — grama na
  frente do canteiro (`6 < |x| < 8`), nariz em semicírculo de 3 m, passarela
  retangular saindo para fora da curva, ciclovia terminando em `|x| = 8`.
- `esquina_pn_antes`, `topo_esquina_pn_antes` — laje de esquina invisível
  (face virada para baixo), gramado aparecendo dentro da calçada.
- `esquina_np_antes` — idem no quadrante (−1,+1).
- `avenida_da_rua_antes` — ponta do canteiro 2 m atrás da linha da guia.

## Causas medidas

Ver `openspec/changes/fix-avenue-median-and-corner-pavement/design.md`
(Context): orientação de `polygon_up` em contornos horários, faixa sem
pavimento entre a guia da rua e o canteiro, e ponta do canteiro desalinhada.

## O que mudou

1. **Orientação das superfícies horizontais** — `ScenarioMesh._polygon_horizontal()`
   decide a ordem de cada triângulo pela normal real (convenção de `commit()`),
   não mais pela área do contorno. Só isso completou a laje e o recorte de
   asfalto das 4 esquinas (`topo_esquina_pn_antes` → `topo_esquina_pn_depois`).
2. **Ponta do canteiro** — começa em `|x| = STREET_ASPHALT_HALF` (6,0), na linha da
   guia da rua. O nariz em semicírculo de 3 m saiu; a ponta é reta com dois cantos
   de `CORNER_RADIUS` (1,2 m). A guia inteira (lateral → canto → ponta → canto →
   lateral) é uma sequência única de estações (`ScenarioPlan.median_curb_path`)
   extrudada por `ScenarioBuilder._curb_path`, a mesma rotina do arco das
   esquinas. Sem pano de sarjeta (decisão D4 do design).
3. **Grama e passarela** — passarela em `CURB_H` (antes +1 cm) de `6,2` até o fim;
   duas faixas de grama com o canto arredondado pelo arco interno do topo da guia.
   Sem sobreposição.
4. **Frente do canteiro** — tira de asfalto `5,65–6,0` mantida e dois recortes de
   asfalto por ponta, entre o arco e o quadrado do canto.
5. **Colisão** — caixa do corpo, caixa da faixa reta da ponta e caixas giradas
   por segmento nos cantos (sem parede invisível nos recortes).
6. **Ciclovia** — uma faixa contínua por lado, de `x = −50` a `x = +50`,
   atravessando o cruzamento.
7. **Arco genérico** — `ScenarioPlan.arc_points()` é a fonte única dos arcos
   (esquinas e cantos do canteiro).

## Novas checagens

- `validate_scenario`: `44ca` (faces horizontais para cima), `44cb` (recorte de
  pista das esquinas sem grama, só faces para cima), `44am` passou a ignorar faces
  viradas para baixo, `44cc`–`44ck` (ponta na guia, raio, continuidade da guia,
  grama/chão entre estações, contenção de grama/passarela, passarela rente,
  coplanares na ponta, frente pavimentada, ciclovia contínua).
- `validate_scenario_runtime`: `21c`/`21d` (raios físicos na ponta, nos cantos e
  na frente do canteiro).

## Capturas antes/depois

Geradas por `tools/capture_median_end.gd` (`--tag=antes` / `--tag=depois`) em
`docs/capturas/`:

| Imagem do usuário | Antes | Depois |
|---|---|---|
| 1/2 — ponta do canteiro | `ponta_leste_antes`, `ponta_oeste_antes`, `topo_ponta_*_antes` | `ponta_leste_depois`, `ponta_oeste_depois`, `topo_ponta_*_depois` |
| 3 — calçada incompleta | `esquina_pn_antes`, `topo_esquina_pn_antes` | `esquina_pn_depois`, `topo_esquina_pn_depois` |
| 4 — grama na pista | `esquina_np_antes`, `topo_esquina_pp_antes` | `esquina_np_depois`, `topo_esquina_pp_depois` |
| 5 — alinhamento e ciclovia | `avenida_da_rua_antes` | `avenida_da_rua_depois` |

Conferido visualmente: ponta alinhada à guia da rua, cantos iguais às esquinas,
sem grama na frente do canteiro nem na pista, passarela rente à guia e ciclovia
contínua pelo cruzamento.

## Resultado (depois)

`./run_tests.sh`: todas as suítes passaram — validate_movement 198,
validate_scenario **144** (eram 133; +11 checagens novas), validate_scenario_runtime
**32** (eram 30), validate_time 22, validate_atmosphere 198, validate_occlusion 3.

Custo da cena: **186 malhas** (igual) / **35 875 triângulos** (+278, +0,8% sobre
35 597) / 107 766 vértices. O acréscimo vem dos dois cantos arredondados por
ponta (cada um com a resolução das esquinas, `CORNER_SEGMENTS = 12`) e dos
recortes de asfalto, no lugar de um semicírculo. Dentro da tolerância de 10% do
`measure_scenario_cost.gd`. O critério original da tarefa 6.1 ("iguais ou
menores") foi ajustado com aceite do usuário: draws iguais e triângulos dentro
da tolerância de 10%, mantendo nos cantos do canteiro a mesma resolução das
esquinas da rua.
