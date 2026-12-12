# Relatório — faixas de pedestre e área de conflito do cruzamento

Change OpenSpec: `add-crosswalks-and-box-junction` (2026-12-12). Depende de
`add-bike-lane-markings`, que criou a tinta branca e amarela.

## Objetivo

Sinalizar o cruzamento da rua com a avenida como na foto de referência: faixa de
pedestre zebrada branca em cada braço e área de conflito amarela quadriculada no
miolo.

## O que mudou

**Faixas de pedestre.** Listras brancas de 0,40 m com espaços de 0,60 m e 4,0 m de
comprimento no sentido do tráfego. Cada faixa começa 0,2 m depois do fim do arco
da esquina, e as listras param 0,2 m antes da sarjeta ou da ciclovia.

| Faixa | Posição | Listras |
|---|---|---|
| Rua, braços norte e sul | `15,0 ≤ \|z\| ≤ 19,0`, atravessando `\|x\| ≤ 5,45` | 11, uma centrada em `x = 0` |
| Avenida, braços leste e oeste, cada pista | `7,4 ≤ \|x\| ≤ 11,4`, atravessando `4,80 ≤ \|z\| ≤ 13,05` | 8, centradas no vão |

**Área de conflito.** Três retângulos, porque a ciclovia atravessa o cruzamento e
continua inteira:

| Retângulo | Posição |
|---|---|
| Central, entre as ciclovias | `\|x\| ≤ 5,45`, `\|z\| ≤ 3,15` |
| Pista norte | `\|x\| ≤ 5,45`, `4,80 ≤ z ≤ 13,60` |
| Pista sul | `\|x\| ≤ 5,45`, `−13,60 ≤ z ≤ −4,80` |

Cada um tem:

- borda contínua de 0,20 m;
- diagonais a 45° de 0,15 m, a cada 1,5 m, passando pela origem (desenho
  simétrico em relação ao centro do cruzamento).

Uma família de diagonais sai inteira. A outra é recortada nos cruzamentos
(`Geometry2D`), então cada ponto tem uma única peça de tinta.

**Tinta.** Fica em `ROAD_Y + 0,006`, a mesma cota da ciclovia, como camada sobre o
asfalto. Usa as malhas `M_paint_white` e `M_paint_yellow` e molha na chuva. Não
cobre sarjeta, boca de lobo, ciclovia nem canteiro.

Colisão, guias, bocas de lobo e número de malhas não mudaram.

## Validação

| | Antes | Depois |
|---|---|---|
| `tools/validate_scenario.gd` | 158 checagens (166 com as novas: 6 falhas) | 166 checagens, 0 falhas |
| Malhas (draw nodes) | 188 | 188 |
| Triângulos | 36.923 | 37.365 (+442; 9,4% sobre a base do gate, dentro dos 10%) |

Checagens novas ou alteradas em `tools/validate_scenario.gd`:

- `17`: a tinta branca e amarela pode estar na ciclovia, nas 6 faixas de pedestre e
  nos 3 retângulos da área de conflito (posições esperadas escritas no teste), e
  em nenhum outro lugar.
- `45a`: há faixa nos quatro braços (6 faixas).
- `45b`: listras de 0,40 m a cada 1,0 m, paralelas ao tráfego e centradas (7.884
  amostras).
- `45c`: nenhum vértice de tinta na sarjeta ou numa boca de lobo.
- `45d`: borda amarela contínua nos três retângulos (2.400 amostras).
- `45e`: diagonais a 45° a cada 1,5 m e centro das células em asfalto.
- `45f`: a área de conflito não invade a ciclovia.
- `45g`: cruzamentos do quadriculado e junções com a borda com uma única
  superfície de tinta (175 pontos).
- `45h`: tinta em `ROAD_Y + 0,006` com asfalto logo abaixo (7.660 amostras).

Antes da implementação, `45a`, `45b`, `45d`, `45e`, `45g` e `45h` falhavam. `45c` e
`45f` já passavam e ficam como proteção.

Suíte completa (`./run_tests.sh`): as 7 suítes passaram, com 0 falhas, inclusive a
travessia a pé da avenida em `validate_scenario_runtime`.

## Capturas

Geradas por `tools/capture_intersection_markings.gd` (novo), em
`docs/capturas/cruzamento/`, com o sufixo `_antes` ou `_depois`:

| Vista | O que observar |
|---|---|
| `elevada_noite`, `elevada_dia` | Visão de uma esquina, como a foto de referência: faixas nos quatro braços e quadriculado |
| `topo` | O cruzamento inteiro de cima: posições e simetria |
| `faixa_rua`, `faixa_avenida` | Faixas na altura do jogador |
| `chuva` | Tinta molhada junto com o asfalto |

## Fora do escopo

- Travessia pavimentada no canteiro: quem atravessa a avenida pela faixa chega à
  guia do canteiro e pisa no gramado até a passarela central.
- Bocas de lobo: as mais próximas ficam na sarjeta, ao lado do pé de algumas
  faixas. A tinta não as toca.
- Rebaixamento de guia, piso tátil, linhas de retenção e setas.
