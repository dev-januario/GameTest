# Relatório — sinalização da ciclovia

Change OpenSpec: `add-bike-lane-markings` (2026-12-12).

## Objetivo

Dar à ciclovia da avenida a sinalização da foto de referência: linha branca
contínua junto a cada borda e linha amarela tracejada no centro, separando os dois
sentidos.

## O que mudou

Em cada uma das duas faixas (uma de cada lado do canteiro), em `|z|`:

| Elemento | `\|z\|` | Largura |
|---|---|---|
| Margem vermelha interna | 3,35 – 3,40 | 0,05 |
| Linha de bordo interna (branca, contínua) | 3,40 – 3,50 | 0,10 |
| Linha central (amarela, traço 1 m / espaço 1 m, traço centrado em `x = 0`) | 3,925 – 4,025 | 0,10 |
| Linha de bordo externa (branca, contínua) | 4,45 – 4,55 | 0,10 |
| Margem vermelha externa | 4,55 – 4,60 | 0,05 |

- As linhas ficam na mesma cota da tinta vermelha (`ROAD_Y + 0,006`). O vermelho é
  recortado onde elas passam, então cada ponto da faixa tem uma única superfície,
  sem par coplanar nem z-fighting.
- As saias de 6 mm continuam nas duas bordas da ciclovia, porque as margens são
  vermelhas.
- Duas malhas novas, uma por cor (`M_paint_white` e `M_paint_yellow`), com os
  materiais `road_paint_white` e `road_paint_yellow`, que também servem à pintura
  do cruzamento.
- Os dois materiais entram em `WET_SURFACES`: escurecem e brilham na chuva junto
  com a ciclovia.
- A largura, a altura e a colisão da ciclovia não mudaram.

## Validação

| | Antes | Depois |
|---|---|---|
| `tools/validate_scenario.gd` | 154 checagens (158 com as novas: 3 falhas) | 158 checagens, 0 falhas |
| Malhas (draw nodes) | 186 | 188 (teto do gate subiu para 188) |
| Triângulos | 36.499 | 36.923 (+424) |

Checagens novas ou alteradas em `tools/validate_scenario.gd`:

- `17`: continua sem marcações de pista; a tinta branca e amarela só pode estar
  nas áreas permitidas (aqui, a faixa da ciclovia).
- `44cu`: linhas de bordo brancas contínuas de ponta a ponta, com margem vermelha
  (1.600 amostras).
- `44cv`: tracejado amarelo 1 m / 1 m centrado em `x = 0` (1.998 amostras).
- `44cw`: sinalização nivelada com o vermelho, sem par coplanar e sem chão
  (5.402 amostras).
- `44cx`: tinta branca e amarela em `WET_SURFACES`.
- `44ck`: a continuidade da ciclovia aceita as chaves das linhas.
- As malhas de tinta entram nas listas de superfícies pavimentadas das checagens
  de chão exposto, face para cima e coplanaridade.

Antes da implementação `44cu`, `44cv` e `44cx` falhavam. `44cw` já passava e fica
como proteção.

Suíte completa (`./run_tests.sh`): as 7 suítes passaram, com 0 falhas
(`validate_scenario` com 158 checagens).

## Capturas

Geradas por `tools/capture_bike_markings.gd` (novo), em `docs/capturas/ciclovia/`,
com o sufixo `_antes` ou `_depois`:

| Vista | O que observar |
|---|---|
| `ao_longo`, `ao_longo_sul` | Ciclovia na altura do jogador, como a foto de referência |
| `rasante` | Câmera a 0,30 m: linhas nítidas, sem cintilação |
| `topo_cruzamento`, `topo_detalhe` | Sinalização atravessando o cruzamento; medidas das linhas |
| `chuva`, `noite_chuva` | Tinta molhada junto com o vermelho |

## Fora do escopo

- Pictograma de bicicleta, setas de sentido e sinalização de cruzamento
  rodocicloviário.
- Largura da ciclovia: com as três linhas, cada sentido fica com cerca de 0,43 m de
  vermelho livre.
