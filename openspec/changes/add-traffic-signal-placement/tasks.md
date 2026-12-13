# Tasks

## 1. Pré-requisito

- [x] 1.1 Arquivar `add-traffic-signal-models` (cria `openspec/specs/traffic-signals/spec.md`). Verificar com `openspec validate add-traffic-signal-placement --strict` que o aviso "target spec does not exist" sumiu.

## 2. Geometria única (D4)

- [x] 2.1 Criar `scripts/traffic/traffic_signal_geometry.gd` com `emit_head()` (carcaça, palas, caixa do timer, suporte, lentes, tela) e mover para lá a geometria de `TrafficSignalHead`, que passa a chamá-la mantendo os mesmos nós. Verificar que `tools/validate_traffic_signals.gd` continua 100% verde sem mudar nenhuma checagem M.

## 3. Poste, braço e altura (D2, D3)

- [x] 3.1 Adicionar à suíte as checagens do conjunto montado: braço nivelado do lado direito do timer até o cotovelo, cotovelo descendo até o topo do poste, base do poste no piso, sem fresta entre timer, braço, cotovelo e poste, e base da cabeça a 5,50 ± 0,01 m, nos dois modelos e com distâncias cabeça–poste de 3 m e 5,3 m. Verificar que falham.
- [x] 3.2 Implementar `emit_mount()` (poste afunilado com placa de base, cotovelo de raio 0,45 m, braço de raio 0,06 m) e remover o `ArmStub` da cabeça; atualizar a checagem M16/M17 para "nenhuma cabeça tem toco; o braço vem do conjunto". Verificar que as checagens de 3.1 passam.

## 4. Plano de três estágios (D6)

- [x] 4.1 Adicionar à suíte as checagens do plano `[30, 20, 20]` com amarelo 5 e vermelho geral 2: ciclo 91; vermelhos 56/66/66; ordem A → B → C; 5 ciclos a cada 0,05 s sem dois grupos abertos; vermelho geral de 2 s nas três trocas; B mostra 37 em `t = 0`. Verificar que falham.
- [x] 4.2 Adicionar `group_greens` ao `TrafficSignalController` (substitui `green_seconds × group_count` quando definido). Verificar que as checagens de 4.1 passam e que o padrão de dois grupos (74 s) continua igual.

## 5. Cruzamento mesclado (D5)

- [x] 5.1 Adicionar à suíte as checagens do `TrafficSignalJunction` montado com os 4 placements de D1: exatamente 14 malhas (`SignalDark`, `SignalMetal`, 9 de lente, 3 de tela); o proxy de cada grupo troca só as lentes do grupo; telas com o material do grupo; lentes do grupo A acesas juntas nas duas cabeças de avenida. Verificar que falham.
- [x] 5.2 Criar `scripts/traffic/traffic_signal_junction.gd` (lentes só com o disco frontal de 16 segmentos e palas de 8 segmentos no modo mesclado) e os proxies de grupo. Verificar que as checagens de 5.1 passam.

## 6. Posições no cenário (D1, D7)

- [x] 6.1 Em `tools/validate_scenario.gd`, trocar os itens 20–21 e adicionar 21a–21h (D9): 4 semáforos nos modelos e grupos certos; centro a ≤ 0,05 m de 9,1 (avenida) e 1,5 (rua); base a 5,50 m; voltado para quem chega; além da faixa de pedestre ou sobre o eixo do canteiro; poste em calçada/canteiro, a ≥ 0,3 m da guia, fora das faixas de pedestre e das bocas de lobo, a ≥ 1,5 m dos postes de luz, sem árvore perto; colisão nos postes; resumo com "4 semáforos"; nenhuma placa. Verificar que as novas checagens falham e que as demais continuam passando.
- [x] 6.2 Criar `ScenarioPlan.signal_specs()` com os valores de D1 calculados das constantes. Verificar com uma chamada de teste que as 4 entradas batem com a tabela de D1.
- [x] 6.3 Implementar `ScenarioBuilder._build_traffic_signals()` (nó `TrafficSignals` com controlador `[30, 20, 20]` e junction, colisão dos postes, `stats["signals"]`), incluir os postes em `_near_urban_furniture()` e o total em `scenario_summary()`. Verificar que todo o `validate_scenario.gd` e o `validate_scenario_runtime.gd` passam.
- [x] 6.4 Rodar `tools/measure_scenario_cost.gd`. Se o delta for de até +14 malhas e até +1 500 triângulos, subir `BASE_MESHES` para 202 e gravar a nova base de triângulos com um comentário da change. Se passar disso, parar e perguntar antes de mexer no teto. Verificar que a medição fica OK.

## 7. Vitrine (D8)

- [x] 7.1 Atualizar `traffic_signal_showcase.gd`: modelos no poste e braço reais a 5,50 m (câmera recuada), cruzamento de teste com o layout de D1 via `TrafficSignalJunction` e três grupos, HUD com A/B/C. Ajustar a checagem V da suíte para três grupos. Verificar que `./run_signals.sh` abre a vitrine e que a suíte passa.

## 8. Capturas e relatório (D10)

- [x] 8.1 Criar `tools/capture_traffic_signal_placement.gd` (motorista nas 4 aproximações, pedestre na esquina, vista de cima, dia e noite, com A verde e B verde) e gerar em `docs/capturas/semaforos_posicionados/`. Verificar que os arquivos existem e que cada vista mostra o semáforo centrado na faixa/pista certa, voltado para a câmera do motorista.
- [x] 8.2 Escrever `docs/RELATORIO-posicionamento-semaforos.md` (posições de D1, altura, poste e braço, plano de três estágios, conversão permissiva, custo, testes, capturas). Verificar que todas as imagens citadas existem.

## 9. Verificação final

- [ ] 9.1 Rodar `./run_tests.sh` e verificar que as 8 suítes estão verdes.
- [x] 9.2 Rodar `openspec validate add-traffic-signal-placement --strict` e verificar que passa sem avisos.

## Workflow follow-up

- Mostrar as capturas ao usuário para aprovar posição, altura e braço.
- Arquivar a change depois da aprovação.
- Pendências futuras: repetidor no poste, semáforo de pedestre, placas e a IA de tráfego (conversão permissiva na avenida).
