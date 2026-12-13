# Relatório — Sinalização da avenida

Change: `add-avenue-lane-markings`.

## O que mudou

A avenida ganhou a sinalização padrão do desenho de referência:

- linha branca entre as duas faixas de circulação;
- linha de retenção e trecho contínuo na pista que chega ao cruzamento;
- linha já tracejada na pista que sai do cruzamento;
- vaga de estacionamento contornada junto à calçada, nas quatro pistas.

O padrão ficou guardado como a classe de via **`AVENUE`**, no mesmo
`scripts/scenario/street_class.gd` da rua. Cada lado do cruzamento ao longo da
avenida é um braço, declarado em `ScenarioPlan.avenue_arms()`. Uma avenida nova
recebe o mesmo padrão só por ser declarada com essa classe.

## Sentido de cada pista

A mão de direção é pela direita, com a mesma regra da rua: a pista que chega ao
cruzamento é a que fica à direita de quem anda em direção a ele.

| Braço | Pista que chega (retenção, linha contínua) | Pista que sai (já tracejada) |
|---|---|---|
| `x < 0` | `z > 0`, andando para `+x` | `z < 0` |
| `x > 0` | `z < 0`, andando para `−x` | `z > 0` |

Assim a pista `z > 0` anda inteira para `+x`, e a pista `z < 0` anda inteira para
`−x`. O desenho de referência é a pista `z > 0` vista do lado `x < 0`, e a
captura `topo_oeste` mostra exatamente esse trecho.

## Medidas

`s` é a distância ao centro ao longo da avenida, igual a `|x|`. `t` é o
deslocamento lateral, igual a `|z|`, positivo na pista que chega.

| Peça | Pista | `s` | `t` |
|---|---|---|---|
| Retenção (branca, 0,40 m) | chega | 13,0 → 13,4 (1,6 m depois da faixa de pedestre) | 4,8 → 13,05 |
| Linha entre faixas, contínua (branca, 0,10 m) | chega | 13,4 → 23,4 | 7,55 → 7,65 |
| Linha entre faixas, tracejada | chega | traços de 2 m e espaços de 2 m, 25,4 → 47,4 (6 traços) | 7,55 → 7,65 |
| Linha entre faixas, tracejada | sai | espaço de 2 m depois da faixa de pedestre e traços 13,4 → 47,4 (9 traços) | −7,65 → −7,55 |
| Vaga (contorno branco de 0,10 m) | chega | 13,5 → 49,0 | 10,6 → 13,05 |
| Vaga (contorno branco de 0,10 m) | sai | 13,0 → 49,0 | −13,05 → −10,6 |

Notas sobre as medidas:

- A linha entre faixas é **branca** porque separa faixas do mesmo sentido.
- A tinta fica a 0,2 m da ciclovia e da sarjeta.
- As vagas começam a 5 m do alinhamento dos lotes da rua (`8 + 5 = 13`). Na pista
  que chega, começam depois da retenção.
- Tudo termina 1 m antes do paredão.
- As medidas ficam nas constantes `LANE_SOLID_LEN`, `LANE_DASH` e `LANE_GAP` da
  classe e podem ser ajustadas.

## Testes

Checagens novas em `tools/validate_scenario.gd`, de `47a` a `47i`. As medidas
esperadas estão escritas no teste, e o lado da aproximação é calculado pelo
próprio teste.

| Checagem | O que confere |
|---|---|
| 47a | Dois braços de avenida, classe `avenue` |
| 47b | Retenção só na pista à direita de quem vai para o cruzamento |
| 47c | Linha entre faixas contínua de 13,4 a 23,4 |
| 47d | Tracejado 2/2: 6 traços na pista que chega e 9 na que sai, com asfalto entre a faixa de pedestre e o primeiro traço |
| 47e | Retenção de 0,40 m a 1,6 m da faixa, com folga da ciclovia e da sarjeta |
| 47f | Vagas nas duas pistas dos dois braços, com miolo e entorno em asfalto |
| 47g | Nenhuma tinta empilhada (grade densa fora da ciclovia, mais as junções) |
| 47h | Os dois braços iguais girando 180° pelo centro |
| 47i | Tinta em `ROAD_Y + 0,006` com asfalto embaixo |

A checagem `17` passou a aceitar a tinta nas pistas da avenida: `|x|` de 13 a 49
e `|z|` de 4,8 a 13,05.

- **Antes da implementação:** 8 falhas, todas novas. `47g` passava, porque não
  havia tinta.
- **Depois da implementação:** todas as checagens passam na primeira rodada.
  Nenhuma checagem antiga precisou de ajuste.

**Custo:** 188 malhas (sem mudança) e 37.517 triângulos (+100). Isso dá 9,8% acima
da base, para uma tolerância de 10%. **Sobram 51 triângulos.** Qualquer próxima
pintura precisa atualizar a base de `measure_scenario_cost` de propósito.

## Capturas

Em `docs/capturas/avenida/`, pares `_antes` / `_depois` gerados por
`tools/capture_avenue_markings.gd`:

| Vista | O que mostra |
|---|---|
| `topo_oeste` | Lado `x < 0`, como o desenho: tracejado, trecho contínuo, retenção, faixa de pedestre e área de conflito, com a vaga embaixo |
| `topo_leste` | Braço `x > 0` inteiro: em cima, a pista que chega (`z < 0`), com retenção e trecho contínuo; embaixo, a pista que sai (`z > 0`), já tracejada; vagas nas duas, terminando antes do paredão |
| `chegada` | Da calçada da avenida, olhando a retenção da pista que chega |
| `saida` | Depois do cruzamento: a pista que sai, já tracejada, com a vaga |
| `rasante` | Baixo, sobre a retenção: linhas nítidas, sem cintilar |
| `chuva` | Dia de chuva: a tinta escurece e brilha com o asfalto |
| `noite_chuva` | Noite de chuva, sob os postes |

## Diferenças do desenho que ficaram de fora

- **Ciclovia**: no desenho aparece com borda amarela e tracejado branco, o
  contrário do que existe hoje. A sinalização atual foi mantida.
- **Área de conflito**: no desenho é um X, e o quadriculado atual foi mantido.
