# Design

## Context

- Os modelos, o controlador e a vitrine vêm de `add-traffic-signal-models`:
  `TrafficSignalPlan` (já aceita N grupos, um estágio por grupo, com verde por
  grupo), `TrafficSignalController` (um relógio por cruzamento, um material de
  temporizador por grupo), `TrafficSignalHead` (cabeça montada como nós separados:
  `Housing`, `Timer`, `Bracket`, `ArmStub`, `LensN`, `TimerDisplay`) e
  `TrafficSignalKit` (materiais compartilhados). Aquela change precisa ser
  **arquivada antes** desta: a spec principal `traffic-signals` só passa a existir
  no arquivamento.
- Geometria do cruzamento (`ScenarioPlan`, eixo da avenida = X, rua = Z):
  - avenida: canteiro `|z| ≤ 3,0`; ciclovia `3,0–4,6`; **pista de 3 faixas
    `4,6–13,6`** (centro em `|z| = 9,1`); guia `13,6–13,8`; calçada até `16,1`;
  - rua: asfalto `|x| ≤ 6,0` em 4 faixas de 3 m (estacionamento, circulação,
    circulação, estacionamento); **faixa de circulação rumo à avenida com centro
    em `|x| = 1,5`**, do lado direito de quem chega;
  - canteiro termina em `|x| = 6,0` (ponta com cantos de raio 1,2 m e trecho reto
    em `|z| ≤ 1,8`), guia de 0,20 m;
  - faixas de pedestre na avenida em `7,4 ≤ |x| ≤ 11,4`; na rua em
    `15,0 ≤ |z| ≤ 19,0`;
  - postes de luz das esquinas em `(±8,4; ±15,6)`; postes da calçada da avenida em
    `|x| ∈ {17, 31, 45}`, `|z| = 14,85`; árvores do canteiro a partir de `|x| = 12`
    (em `|z| = 2,1`); bocas de lobo da avenida em `|x| ≈ 10,2`, na guia.
- Mão direita: quem anda em `+X` usa a pista `z > 0`; quem anda em `−Z` (rua sul,
  rumo à avenida) usa `x > 0`. No desenho do usuário, para cima = `−Z` e para a
  direita = `+X`.
- Orçamento (`tools/measure_scenario_cost.gd`): hoje **188 malhas** (teto 188) e
  **37 517 triângulos** (teto 37 568, ou +10% sobre 34 153). Qualquer semáforo
  passa dos dois tetos.

## Goals / Non-Goals

**Goals:**

- Uma única fonte de geometria da cabeça: a vitrine e o cenário desenham
  exatamente o mesmo modelo.
- Custo baixo e previsível no cenário: número fixo de malhas por cruzamento,
  independente do número de cabeças.
- Posições derivadas das constantes de `ScenarioPlan` (nada de número mágico solto),
  checadas por testes.

**Non-Goals:**

- Repetidor no próprio poste (segunda cabeça baixa da foto de referência).
- Semáforo de pedestre, setas, placas, comportamento de veículos/NPCs.
- Outros cruzamentos (só existe um no cenário).

## Decisions

### D1. Posições (desenho do usuário)

Todas as cabeças ficam **depois** do cruzamento, de frente para quem chega, com o
poste à **direita** de quem chega (o braço sai para a esquerda dele, sobre a via).

| Semáforo | Modelo | Grupo | Centro da cabeça (x, z) | Olha para | Poste (x, z) | Braço |
|---|---|---|---|---|---|---|
| Avenida sentido oeste (pista `z < 0`) | AVENUE | A | (−12,0; −9,1) | +X | (−12,0; −14,4) | 5,3 m |
| Avenida sentido leste (pista `z > 0`) | AVENUE | A | (+12,0; +9,1) | −X | (+12,0; +14,4) | 5,3 m |
| Rua norte (vem em +Z) | STREET | B | (−1,5; 0,0) | −Z | (−6,7; 0,0) | 5,2 m |
| Rua sul (vem em −Z) | STREET | C | (+1,5; 0,0) | +Z | (+6,7; 0,0) | 5,2 m |

- **Avenida**: centro da pista de 3 faixas, `(4,6 + 13,6) / 2 = 9,1` (a ciclovia não
  conta: no desenho do usuário a cabeça fica sobre a área de conflito, que exclui
  a ciclovia). Ao longo da avenida, `|x| = 11,4 + 0,6 = 12,0`: logo depois da faixa
  de pedestre. Antes dela, em `|x| ≈ 7`, o poste cairia no arco da esquina e na
  rampa. O poste fica na calçada, a `0,8 m` da face da guia (`|z| = 14,4`).
  Distâncias: 1,9 m da boca de lobo, 3,8 m do poste de luz da esquina, 5 m do poste
  de luz em `|x| = 17`.
- **Rua**: centro da faixa de circulação rumo à avenida (`|x| = 1,5`), "centralizado
  na faixa, não na rua", como no desenho. Fica sobre o eixo do canteiro (`z = 0`),
  como na segunda imagem. Poste na **ponta do canteiro**, em
  `|x| = 6,0 + 0,2 + 0,5 = 6,7`: fora do asfalto, a 0,5 m da guia e a 0,7 m da faixa
  de pedestre (`|x| ≥ 7,4`), longe da árvore do canteiro em `|x| = 12`.
- `ScenarioPlan.signal_specs()` devolve essas quatro entradas
  (`variant`, `group`, `head`, `facing`, `pole`), calculadas das constantes.

Alternativa considerada: poste da rua no canteiro depois da faixa de pedestre
(`|x| ≈ 12`). Rejeitada: o braço passaria de 10 m, e a ponta do canteiro é onde o
desenho põe o poste.

### D2. Altura de 5,50 m = vão livre sob a cabeça

A seta do usuário vai do asfalto até a **base** da cabeça, e 5,50 m é a altura livre
usual para semáforo projetado sobre a via. Então: ponto mais baixo da cabeça =
`ROAD_Y + 5,50 = 5,52`. A base da carcaça é a parte mais baixa nos dois modelos (o
temporizador fica mais alto), logo o centro da cabeça fica em
`5,52 + 0,45 = 5,97` e o braço em `5,97 + 0,30 = 6,27`.

### D3. Poste e braço (foto de referência)

- **Poste**: tubo galvanizado (material `metal` do kit), raio 0,10 m na base e
  0,085 m no topo, com placa de base de 0,40 × 0,40 × 0,02 m sobre o piso. Sobe até
  `6,27 − R`, em que `R = 0,45 m` é o raio do cotovelo.
- **Cotovelo**: tubo curvo de um quarto de volta, raio `R`, que sai do topo do poste
  e vira na horizontal na altura do braço, para o lado da cabeça (como na foto).
- **Braço**: tubo horizontal (raio 0,06 m) do fim do cotovelo até o lado direito
  do temporizador, entrando 1 cm nele. Comprimento =
  `distância cabeça–poste − R − (meia largura da carcaça + vão do suporte + largura do timer)`.
- Na cabeça, o `ArmStub` da rua deixa de existir: o braço do conjunto o substitui
  nos dois modelos.
- Colisão: só o poste (caixa de 0,30 × 0,30 m até o topo do poste), pelo mesmo
  `_add_collision_box` dos postes de luz. Braço e cabeça ficam fora do alcance.

### D4. Geometria única: `TrafficSignalGeometry`

Novo `scripts/traffic/traffic_signal_geometry.gd` (estático) com a geometria hoje
espalhada em `TrafficSignalHead`, escrevendo em acumuladores `ScenarioMesh`:

- `emit_head(variant, xform, sinks)` desenha carcaça + palas + caixa do timer em
  `sinks.dark`, suporte em `sinks.metal`, cada lente em `sinks.lens(aspect)` e a tela
  em `sinks.display`;
- `emit_mount(xform_head, pole_ground, sinks)` desenha braço, cotovelo, poste e placa
  em `sinks.metal`.

`TrafficSignalHead` (vitrine e testes) passa a usar essas funções, mantendo seus nós
com nomes iguais (os testes M continuam valendo). A tela do temporizador continua
sendo um quad com UV 0–1 (o shader precisa dele).

### D5. Cruzamento mesclado: `TrafficSignalJunction`

Novo `scripts/traffic/traffic_signal_junction.gd` (`Node3D`), construído a partir de
uma lista de placements + um `TrafficSignalController`. Ele junta **todas** as cabeças
do cruzamento em malhas por material e por grupo:

| Malha | Quantidade | Material |
|---|---|---|
| `SignalDark` | 1 | carcaça (kit) |
| `SignalMetal` | 1 | metal (kit) |
| `SignalLens_g<G>_<aspecto>` | 3 grupos × 3 aspectos = 9 | lente acesa/apagada, trocada pelo grupo |
| `SignalDisplay_g<G>` | 3 | material do temporizador do grupo |

Total: **14 malhas**, fixo para o cruzamento (com mais cabeças, só crescem os
triângulos). Para o controlador, cada grupo é um "proxy" com `apply_aspect()` (troca o
material das 3 malhas de lente do grupo) e `set_countdown_material()` (aplica-o na
malha de telas do grupo), a mesma interface da cabeça.

No cenário, as lentes emitem só o **disco frontal** (a lateral do cilindro fica
dentro da carcaça) com 16 segmentos, e as palas usam 8 segmentos. Estimativa:
cerca de **1 300 triângulos** para as 4 cabeças e os 4 postes.

Alternativa considerada: instanciar 4 `TrafficSignalHead` no cenário. Rejeitada:
cerca de 28 malhas, crescendo com cada cabeça nova da cidade.

### D6. Plano de três estágios

`TrafficSignalController` ganha `group_greens: PackedFloat64Array` (quando definido,
substitui `green_seconds × group_count`). O cruzamento do cenário usa
`[30, 20, 20]`, amarelo 5, vermelho geral 2:

| t (s) | A (avenida) | B (rua norte) | C (rua sul) |
|---|---|---|---|
| 0–30 | verde | vermelho | vermelho |
| 30–35 | amarelo | vermelho | vermelho |
| 35–37 | vermelho | vermelho | vermelho |
| 37–57 | vermelho | verde | vermelho |
| 57–62 | vermelho | amarelo | vermelho |
| 62–64 | vermelho | vermelho | vermelho |
| 64–84 | vermelho | vermelho | verde |
| 84–89 | vermelho | vermelho | amarelo |
| 89–91 | vermelho | vermelho | vermelho |

Vermelho: A = 91 − 35 = **56 s**; B = C = 91 − 25 = **66 s**. O temporizador de cada
grupo conta até o próximo verde dele (ex.: B mostra 37 em `t = 0`).

**Conversão à esquerda na avenida**: permissiva. Os dois sentidos da avenida
compartilham o grupo A, e quem vira à esquerda cede a vez ao fluxo oposto (CTB).
Escolha do usuário: o jogo terá momentos de trânsito bagunçado. Nada a implementar
além de manter A como um grupo só. Fica documentado para a futura IA de tráfego.

### D7. Integração no cenário

- `ScenarioBuilder._build_traffic_signals()`: cria um nó `TrafficSignals` com o
  `TrafficSignalController` (plano de D6) e o `TrafficSignalJunction`; adiciona a
  colisão dos 4 postes; `stats["signals"] = 4`; os nomes das malhas começam com
  `Signal`.
- `_near_urban_furniture()` passa a considerar os postes de semáforo (árvores
  respeitam `TREE_CLEARANCE_POST`).
- `ScenarioWorld.scenario_summary()` inclui `"%d semáforos"`.
- O controlador roda em tempo real e respeita a pausa da árvore (como na vitrine).
- Chuva/noite: lentes e temporizador são emissivos (não entram em
  `WET_SURFACES`). Carcaça e metal ficam como estão.

### D8. Vitrine

Os dois modelos passam a ficar no poste e braço reais, a 5,50 m (câmera "modelos"
recuada e mais baixa, olhando para cima). O cruzamento de teste replica o layout de
D1 com o mesmo `TrafficSignalJunction` e o plano de três estágios. A HUD mostra
A/B/C.

### D9. Testes

- `tools/validate_traffic_signals.gd`:
  - plano `[30, 20, 20]`: ciclo 91; vermelhos 56/66/66; ordem A → B → C; amostragem
    a cada 0,05 s por 5 ciclos sem dois grupos abertos; vermelho geral de 2 s nas
    três trocas;
  - conjunto montado: braço nivelado do timer ao cotovelo; cotovelo encontrando o
    poste; base do poste no piso; sem fresta (AABBs encostadas); base da cabeça a
    5,50 m;
  - junction: 14 malhas; proxies trocam só as lentes do grupo; telas com o
    material do grupo;
  - vitrine: três grupos sem conflito a 20×.
- `tools/validate_scenario.gd` (itens 20–21 viram estes, mais os novos 21a–21h):
  4 semáforos (2 AVENUE no grupo A, STREET em B e C); centro a ≤ 0,05 m do alvo
  (9,1 na avenida; 1,5 na rua); base a 5,50 ± 0,01 m; cada cabeça olha para quem
  chega (produto escalar com a direção do tráfego < −0,99); cada cabeça além da
  faixa de pedestre ou sobre o eixo do canteiro; poste em calçada/canteiro, a
  ≥ 0,3 m da guia, fora das faixas de pedestre e das bocas de lobo, a ≥ 1,5 m dos
  postes de luz, sem árvore a menos de `TREE_CLEARANCE_POST`; postes com colisão;
  resumo com "4 semáforos"; nenhuma placa.
- `tools/measure_scenario_cost.gd`: mede o delta (esperado +14 malhas e cerca de
  +1 300 triângulos).

### D10. Evidências

`tools/capture_traffic_signal_placement.gd` (precisa de display): motorista em cada
uma das 4 aproximações (altura 1,2 m, antes da linha de retenção), pedestre na
esquina, vista de cima do cruzamento, dia e noite, com o relógio fixo em A verde e
em B verde. Saída em `docs/capturas/semaforos_posicionados/`. Relatório em
`docs/RELATORIO-posicionamento-semaforos.md`.

### D11. Tamanho e leitura de longe (pedido do usuário após as capturas)

A 5,50 m de altura, o módulo de 200 mm ficava pequeno de longe, e o número do
temporizador sumia a mais de 10 m. Um primeiro aumento (cabeça 1,25×,
temporizador 1,75×) ainda ficou distante; o usuário escolheu 2× e 3,5×.

- `TrafficSignalGeometry.HEAD_SCALE = 2,0`: lentes de 400 mm. Todas as medidas da
  cabeça (carcaça, palas, suporte) escalam junto. É um exagero de jogo.
- `TIMER_TOTAL_SCALE = 3,5`: o temporizador tem 3,5× o tamanho original
  (`TIMER_SCALE = 3,5 / 2,0` sobre a escala da cabeça); tela de 0,38 × 0,30 m
  passa a 1,33 × 1,05 m. O topo continua alinhado ao topo da carcaça.
- Shader do temporizador: quando o ponto de LED fica com menos de ~2 px na tela
  (`fwidth`), os pontos se fundem num segmento cheio. Sem isso, o pixel caía no
  vão entre os pontos e o número sumia, mesmo com a tela maior.
- A base da cabeça continua a 5,50 m (o centro sobe para 6,42 m e o braço para
  7,02 m). Braços de 2,45 m (avenida) e 2,65 m (rua). Malhas e triângulos não
  mudam. Na vitrine, o poste dos modelos fica a 4 m da cabeça.

## Risks / Trade-offs

- [Teto de desempenho] → o teto de malhas sobe de 188 para 202 (as 14 do
  cruzamento). O de triângulos precisa de nova base, porque sobra só 51 hoje. A
  tarefa mede o delta real e **para e pergunta** antes de gravar a nova base se
  passar de +1 500 triângulos.
- [Cabeça a 5,50 m pequena de longe] → confirmado nas capturas; resolvido em D11
  com a escala da cabeça e do temporizador (duas constantes), sem mexer na altura.
- [Braço de 5 m sem sustentação extra] → visual da foto de referência. Sem física
  no braço.
- [Refatorar `TrafficSignalHead` pode quebrar os testes M] → a refatoração vem
  primeiro, com a suíte atual verde antes de qualquer posicionamento.
- [Conversão permissiva sem IA de tráfego] → sem efeito agora. Registrado para
  quando houver veículos.

## Migration Plan

1. Arquivar `add-traffic-signal-models` (cria a spec `traffic-signals`).
2. Implementar esta change. Para reverter: remover `_build_traffic_signals()` e
   `signal_specs()`, voltar os itens 20–21 e o teto de custo; os modelos e a
   vitrine continuam funcionando sozinhos.
