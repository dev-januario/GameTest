# Relatório — posicionamento dos semáforos

> Change `add-traffic-signal-placement`. Os modelos de `add-traffic-signal-models`
> ganham poste com braço, altura de 5,50 m e posição no cruzamento avenida × rua
> do cenário, com um plano de três estágios.

## Pedido

- Altura de **5,50 m**, com a cabeça presa por um **braço** (poste vertical,
  cotovelo curvo e braço horizontal, como na foto de referência).
- Posições conforme o desenho do usuário (vista de cima do cruzamento).
- Semáforo **sempre centrado**: na rua, sobre a **faixa** (não sobre a rua
  inteira); na avenida, exatamente no meio da pista.
- **Três tempos**: avenida, uma rua e a outra rua, para quem vira na avenida não
  cruzar com quem vem da rua oposta.
- Escolhas do usuário: conversão à esquerda **permissiva** na avenida (o jogo
  terá momentos de trânsito bagunçado) e **avenida 30 s, ruas 20 s**.

## Posições (D1)

Eixo da avenida = X, eixo da rua = Z, mão direita. Cada cabeça fica **depois**
do cruzamento, de frente para quem chega, com o poste à **direita** de quem
chega e o braço sobre a via. Os valores saem de `ScenarioPlan.signal_specs()`,
calculados das constantes do plano.

| Semáforo | Modelo | Grupo | Centro da cabeça (x, z) | Olha para | Poste (x, z) |
|---|---|---|---|---|---|
| Avenida sentido oeste (pista `z < 0`) | AVENUE | A | (−12,0; −9,1) | +X | (−12,0; −14,4) |
| Avenida sentido leste (pista `z > 0`) | AVENUE | A | (+12,0; +9,1) | −X | (+12,0; +14,4) |
| Rua norte (vem em +Z) | STREET | B | (−1,5; 0,0) | −Z | (−6,7; 0,0) |
| Rua sul (vem em −Z) | STREET | C | (+1,5; 0,0) | +Z | (+6,7; 0,0) |

- **Avenida**: `|z| = (4,6 + 13,6) / 2 = 9,1`, o meio da pista de 3 faixas (a
  ciclovia fica fora). `|x| = 12,0`: 0,6 m depois da faixa de pedestre do outro
  lado. Poste na calçada, 0,8 m além da face da guia.
- **Rua**: `|x| = 1,5`, o centro da faixa de circulação rumo à avenida, sobre o
  eixo do canteiro (`z = 0`). Poste na ponta do canteiro, 0,5 m além da guia.
- Folgas checadas por teste: postes fora das faixas de pedestre e das bocas de
  lobo, a ≥ 1,5 m dos postes de luz e sem árvore a menos de 1,6 m (as árvores
  agora também desviam dos postes de semáforo).

## Altura, poste e braço (D2, D3)

- **5,50 m** do asfalto até a **base** da cabeça (a parte mais baixa nos dois
  modelos). Centro da cabeça a 6,42 m, braço a 7,02 m (cabeça na escala de D11).
- **Poste** galvanizado afunilado (raio 0,10 → 0,085 m) com placa de base de
  0,40 × 0,40 m. **Cotovelo** de um quarto de volta com raio 0,45 m. **Braço**
  horizontal de raio 0,06 m, entrando 1 cm no temporizador. Braços: 2,45 m na
  avenida e 2,65 m na rua (distância cabeça–poste de 5,3 m e 5,2 m).
- O toco de braço da cabeça de rua saiu: o braço completo vem do conjunto.
- **Colisão** só no poste (caixa de 0,30 × 0,30 m até o topo). Braço e cabeça
  ficam fora do alcance do jogador.

## Tamanho e leitura de longe (D11)

Depois das primeiras capturas, o usuário achou o semáforo pequeno de longe e o
contador difícil de ler a mais de 10 m. Um primeiro aumento (1,25× e 1,75×)
ainda ficou distante; o tamanho final, escolhido pelo usuário, é:

- cabeça **2×** o modelo original (lentes de 400 mm; carcaça de rua
  0,60 × 1,80 m). É um exagero de jogo sobre o semáforo real, para leitura de
  longe;
- temporizador **3,5×** o original (caixa de 1,61 × 1,40 m, tela de
  1,33 × 1,05 m), com o topo alinhado ao da carcaça;
- no shader do temporizador, os pontos de LED se fundem num segmento cheio
  quando ficam com menos de ~2 px na tela. Antes, de longe, o pixel caía no vão
  entre os pontos e o número sumia. Agora a contagem se lê a 26 m (rua) e a
  38 m (avenida) nas capturas de motorista;
- base da cabeça continua a 5,50 m (centro a 6,42 m). Malhas e triângulos não
  mudaram.

## Plano de três estágios (D6)

Controlador com `group_greens = [30, 20, 20]`, amarelo 5 s, vermelho geral 2 s:

| t (s) | A (avenida) | B (rua norte) | C (rua sul) |
|---|---|---|---|
| 0–30 | verde | vermelho | vermelho |
| 30–35 | amarelo | vermelho | vermelho |
| 35–37 | vermelho geral | | |
| 37–57 | vermelho | verde | vermelho |
| 57–62 | vermelho | amarelo | vermelho |
| 62–64 | vermelho geral | | |
| 64–84 | vermelho | vermelho | verde |
| 84–89 | vermelho | vermelho | amarelo |
| 89–91 | vermelho geral | | |

Ciclo de **91 s**. Vermelho de **56 s** na avenida e **66 s** em cada rua. O
temporizador conta até o próximo verde do grupo (em `t = 0`: A 30, B 37, C 64).
Sem `group_greens`, o controlador continua no padrão de dois grupos (74 s).

**Conversão à esquerda na avenida**: permissiva. Os dois sentidos da avenida
compartilham o grupo A, e quem vira à esquerda cede a vez ao fluxo oposto. Não
há nada a implementar agora; fica registrado para a futura IA de tráfego.

## Implementação

| Arquivo | Papel |
|---|---|
| `scripts/traffic/traffic_signal_geometry.gd` | Fonte única da geometria: `emit_head()`, `emit_mount()`, `emit_lens_disc()`, `head_center_y()` |
| `scripts/traffic/traffic_signal_head.gd` | Cabeça avulsa (vitrine e testes), agora desenhada pela geometria única; sem toco de braço |
| `scripts/traffic/traffic_signal_junction.gd` | Cruzamento mesclado: todas as cabeças, braços e postes em **14 malhas fixas**; um proxy por grupo para o controlador |
| `scripts/traffic/traffic_signal_controller.gd` | `group_greens` (verde por grupo) |
| `scripts/scenario/scenario_plan.gd` | `signal_specs()` e constantes de recuo |
| `scripts/scenario/scenario_builder.gd` | `_build_traffic_signals()`: nó `TrafficSignals` (controlador + cruzamento), colisão dos postes, `stats["signals"]`; árvores desviam dos postes |
| `scripts/scenario/scenario_world.gd` | Resumo com "4 semáforos" |
| `scripts/testing/traffic_signal_showcase.gd` | Vitrine com poste real a 5,50 m e réplica do cruzamento com três grupos |
| `tools/capture_traffic_signal_placement.gd` | Capturas no cenário |

Malhas do cruzamento: `SignalDark` (carcaças, palas, temporizadores),
`SignalMetal` (suportes, braços, cotovelos, postes), 9 `SignalLens_g<G>_<aspecto>`
e 3 `SignalDisplay_g<G>`. Trocar o aspecto de um grupo troca só o material das 3
malhas de lente dele. No cenário, as lentes usam só o disco frontal (16
segmentos) e as palas 8 segmentos.

## Custo

`tools/measure_scenario_cost.gd`:

| | Antes | Depois | Delta |
|---|---|---|---|
| Malhas | 188 | 202 | **+14** |
| Triângulos | 37 517 | 38 857 | **+1 340** |

Dentro do limite combinado (+14 malhas, até +1 500 triângulos). O teto de malhas
subiu para 202 e a base de triângulos para 35 493 (+1 340, o custo exato dos
semáforos). A tolerância de 10% continua.

## Testes

- `tools/validate_traffic_signals.gd`: **127 checagens, 0 falhas** (M25 cobre o tamanho de D11). Inclui as
  novas K (poste, braço e altura nos dois modelos, com 3 m e 5,3 m entre cabeça e
  poste, e com a cabeça girada), T (plano de três estágios: ciclo 91, vermelhos
  56/66/66, ordem A → B → C, 5 ciclos sem dois grupos abertos, vermelho geral de
  2 s nas três trocas), J (cruzamento mesclado: 14 malhas, proxies, telas,
  lentes voltadas para quem chega) e V (vitrine com três grupos a 20× sem
  conflito).
- `tools/validate_scenario.gd`: **192 checagens, 0 falhas**. Os itens 20–21
  viraram 20, 21 e 21a–21h (modelos e grupos, centralização a ≤ 0,05 m, base a
  5,50 m, direção, posição além da faixa, folgas dos postes, colisão, resumo).
- `tools/validate_scenario_runtime.gd`: 32 checagens, 0 falhas.

## Capturas

Em `docs/capturas/semaforos_posicionados/` (gerar com
`godot --path . --script tools/capture_traffic_signal_placement.gd`):

| Arquivo | O que mostra |
|---|---|
| `motorista_avenida_oeste_A_verde.png` | Motorista na pista `z < 0`: cabeça no meio da pista, depois do cruzamento, verde |
| `motorista_avenida_leste_A_verde.png` | Motorista na pista `z > 0`, mesma leitura |
| `motorista_rua_norte_B_verde.png` | Rua norte: cabeça sobre a faixa do motorista, poste à direita na ponta do canteiro |
| `motorista_rua_norte_A_verde.png` | Rua norte com a avenida aberta: vermelho |
| `motorista_rua_sul_C_verde.png` | Rua sul no seu estágio |
| `pedestre_esquina_A_verde.png`, `pedestre_esquina_B_verde.png` | Esquina sudeste, na altura dos olhos |
| `elevada_A_verde.png` | Vista alta do cruzamento, os 4 postes |
| `close_avenida_oeste_A_verde.png` | Close da cabeça de avenida: verde e temporizador |
| `close_rua_sul_C_vermelho.png` | Close da cabeça de rua: vermelho e temporizador em 19 |
| `topo_A_verde.png`, `topo_B_verde.png` | Cruzamento de cima |
| `noite_motorista_avenida_oeste_A_verde.png`, `noite_motorista_rua_norte_B_verde.png`, `noite_motorista_rua_sul_C_verde.png`, `noite_pedestre_esquina_B_verde.png` | As mesmas leituras à noite |

![Motorista na avenida](capturas/semaforos_posicionados/motorista_avenida_oeste_A_verde.png)
![Motorista na rua norte](capturas/semaforos_posicionados/motorista_rua_norte_B_verde.png)
![Close da rua](capturas/semaforos_posicionados/close_rua_sul_C_vermelho.png)
![Vista elevada](capturas/semaforos_posicionados/elevada_A_verde.png)

## Pendências

- Aprovação visual do usuário (posição, altura, braço).
- Repetidor no próprio poste, semáforo de pedestre, placas.
- IA de tráfego (inclui a conversão permissiva na avenida).
