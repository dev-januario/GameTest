## Context

A avenida corre em `x` e cruza a rua no centro. Cada lado do cruzamento ao longo
da avenida vira um **braço de avenida**, com as duas pistas (uma de cada lado do
canteiro). Medidas atuais, em `|z|` a partir do eixo da avenida:

| Faixa | `\|z\|` |
|---|---|
| Canteiro | 0 → 3,0 |
| Ciclovia (tinta vermelha e linhas) | 3,35 → 4,6 |
| Circulação 1 | 4,6 → 7,6 |
| Circulação 2 | 7,6 → 10,6 |
| Estacionamento | 10,6 → 13,6, com sarjeta de 13,25 a 13,6 |
| Calçada | 13,6 → 16,1 |

Ao longo da avenida, em `|x|`:

| Elemento | Onde |
|---|---|
| Área de conflito | `\|x\| ≤ 5,45` |
| Faixa de pedestre de cada pista | `\|x\|` de 7,4 a 11,4 |
| Alinhamento dos lotes da rua | `\|x\| = 8,0` (`STREET_HALF`) |
| Bocas de lobo da avenida | na sarjeta (`\|z\| ≥ 13,28`), em `\|x\|` = 10,2, 29,0 e 47,8 |
| Fim da avenida | o paredão, em `\|x\| = 50` |

A rua já tem a sua classe: `StreetClass.AVENUE_CONNECTED`, braços em
`ScenarioPlan.street_arms()` e pintura em `_build_street_class_paint()`. A tinta
usa as malhas `M_paint_white` e `M_paint_yellow`, a `ROAD_Y + 0,006`, e já molha
na chuva. A regra de mão de direção (`StreetClass.approach_side(dir)`) já existe e
vale para qualquer sentido.

## Goals / Non-Goals

**Goals:**

- Sinalização padrão de avenida, como no desenho:
  - linha branca entre as faixas de circulação;
  - retenção e linha contínua na pista que chega ao cruzamento;
  - linha tracejada desde a faixa de pedestre na pista que sai dele;
  - vagas contornadas junto à calçada.
- A classe "avenida" guardada na mesma `StreetClass`, com a mesma regra de mão de
  direção da rua.
- Nenhuma malha nova e triângulos dentro do teto atual.

**Non-Goals:**

- Mudar a ciclovia. No desenho ela aparece com borda amarela e tracejado branco,
  mas a sinalização atual (bordas brancas e tracejado amarelo) fica como está.
- Mudar a área de conflito. O desenho mostra um X, e o quadriculado atual fica.
- Setas, marcas de vaga individual, pintura de guia e placas.
- Veículos e tráfego.

## Decisions

### D1. A avenida é uma classe da mesma `StreetClass`

A `StreetClass` ganha o id `AVENUE` (`"avenue"`) e a função `_avenue(arm)`.
`markings(arm)` escolhe pela classe, como já faz. O `ScenarioPlan` ganha
`avenue_arms()`, com os dois braços (`dir = (±1, 0)`), e o construtor passa a
percorrer `street_arms() + avenue_arms()`.

*Alternativa:* um script separado `AvenueClass`. Foi rejeitada porque a regra de
mão de direção, as coordenadas do braço, as constantes de linha e a forma das
peças seriam duplicadas. Uma classe por tipo de via, num só lugar, é o que o
pedido anterior fixou.

### D2. Lado da aproximação pela mesma regra

`approach_side(dir) = (dir.y, −dir.x)`. Cada braço tem `t > 0` para a pista que
chega ao cruzamento:

| Braço | `dir` | Pista que chega (`t > 0`) | Sentido dela | Pista que sai (`t < 0`) |
|---|---|---|---|---|
| `x > 0` | `(+1, 0)` | `z < 0` | `−x` | `z > 0` |
| `x < 0` | `(−1, 0)` | `z > 0` | `+x` | `z < 0` |

O resultado é que a pista `z > 0` anda inteira para `+x` e a pista `z < 0` anda
inteira para `−x`, como um carro pela direita. No desenho, a seta para a direita
com a ciclovia em cima e o estacionamento embaixo é a pista `z > 0` vista do lado
`x < 0` do cruzamento: a retenção fica à esquerda do cruzamento, e à direita a
linha já começa tracejada.

### D3. Medidas (coordenadas do braço)

`s` é a distância ao centro ao longo do braço, igual a `|x|`. `t` é o deslocamento
lateral, igual a `|z|` com sinal (positivo na pista que chega).

| Peça | Pista | Cor | `s` | `t` |
|---|---|---|---|---|
| Linha de retenção | chega | branca, 0,40 m | 13,0 → 13,4 | 4,8 → 13,05 |
| Linha entre faixas, contínua | chega | branca, 0,10 m | 13,4 → 23,4 (10 m) | 7,55 → 7,65 |
| Linha entre faixas, tracejada | chega | branca, 0,10 m | traços de 2 m e espaços de 2 m a partir de 23,4: 25,4–27,4 … 45,4–47,4 (6 traços) | 7,55 → 7,65 |
| Vaga | chega | contorno branco de 0,10 m | 13,5 → 49,0 | 10,6 → 13,05 |
| Linha entre faixas, tracejada | sai | branca, 0,10 m | espaço de 2 m depois da faixa de pedestre e traços a partir de 13,4: 13,4–15,4 … 45,4–47,4 (9 traços) | −7,65 → −7,55 |
| Vaga | sai | contorno branco de 0,10 m | 13,0 → 49,0 | −13,05 → −10,6 |

De onde vêm os números:

- **Retenção a 1,6 m da faixa de pedestre** (`11,4 + 1,6 = 13,0`), como na rua. A
  linha entre faixas começa no mesmo `s` em que a retenção termina (`13,4`) e
  encosta nela, como no desenho.
- **Folga de 0,2 m** até a ciclovia (`4,6 + 0,2 = 4,8`) e até a sarjeta
  (`13,25 − 0,2 = 13,05`), a mesma `PAINT_CLEAR` das outras pinturas.
- **Vagas a 5 m do alinhamento da rua** (`8,0 + 5,0 = 13,0`). Na pista que chega,
  a vaga começa depois da retenção (`13,4 + 0,1 = 13,5`).
- **Fim 1 m antes do paredão** (`50 − 1 = 49`). O tracejado só coloca traços
  inteiros.
- **A pista que sai começa tracejada** com um espaço de 2 m depois da faixa de
  pedestre, e o primeiro traço fica em `13,4`. Assim a linha das duas pistas
  começa no mesmo `s`, e a diferença entre elas é só contínua contra tracejada.
- **Linha entre faixas centrada em `|z| = 7,6`**, a divisa entre as duas faixas de
  circulação.
- **Branca**, porque separa faixas do mesmo sentido. O amarelo fica para separar
  sentidos opostos, como na rua.

As constantes novas da classe são `LANE_SOLID_LEN`, `LANE_DASH` e `LANE_GAP`, com
10, 2 e 2 m. Ficam separadas das da linha central da rua para poderem ser
ajustadas sem mexer na rua. `LINE_W`, `STOP_W`, `STOP_OFFSET`, `PARKING_CLEAR`,
`END_CLEAR` e `EDGE_CLEAR` são reaproveitadas.

### D4. Braços da avenida no plano

`ScenarioPlan.avenue_arms()` devolve, para cada braço:

| Campo | Valor |
|---|---|
| `class` | `StreetClass.AVENUE` |
| `dir` | `(±1, 0)` |
| `bike_outer` | 4,6 |
| `lane_w` | 3,0 |
| `asphalt_edge` | 13,25 |
| `street_alignment` | 8,0 |
| `crosswalk_end` | 11,4 |
| `road_end` | 50,0 |

O `crosswalk_end` vem das mesmas constantes de `crosswalk_areas()`, e não de um
número solto.

### D5. Desenho e custo

`_build_street_class_paint()` passa a percorrer os braços da rua e da avenida.
Cada braço da avenida tem 25 peças (retenção, trecho contínuo, 15 traços e 8 peças
de contorno), o que dá cerca de **+100 triângulos** no total. O cenário vai a
cerca de 37.517 triângulos, para um teto de 37.568 (base 34.153 + 10%). Continua
em 188 malhas.

### D6. Testes

Em `tools/validate_scenario.gd`:

- **Checagem `17`**: `_paint_allowed_at` passa a aceitar as áreas da avenida:
  `|x|` de 13,0 a 49,0 e `|z|` de 4,8 a 13,05, nas quatro combinações de sinal.
  Os valores ficam escritos no teste.
- **`_test_avenue_class_markings()`**, com as checagens `47a`–`47i`. O lado da
  aproximação é calculado pelo próprio teste (direita de quem anda para o
  centro):

| Checagem | O que confere |
|---|---|
| 47a | Dois braços de avenida com a classe `avenue` |
| 47b | Retenção só na pista que chega, nos dois braços |
| 47c | Linha entre faixas contínua de 13,4 a 23,4 |
| 47d | Tracejado 2/2: 6 traços na pista que chega e 9 na que sai, com asfalto entre a faixa de pedestre e 13,4 na pista que sai |
| 47e | Retenção de 0,40 m a 1,6 m da faixa, com asfalto até a ciclovia e a sarjeta |
| 47f | Vagas nas duas pistas dos dois braços, com início ≥ 13,0, ≥ 13,5 na pista que chega, e borda ≤ 13,05 |
| 47g | Nenhuma tinta empilhada, numa grade que exclui a ciclovia |
| 47h | Os dois braços iguais girando 180° pelo centro |
| 47i | Tinta em `ROAD_Y + 0,006` com asfalto embaixo |

As amostras de junção ficam 1 cm para cada lado da aresta comum, como em `46g`.
As checagens são escritas e rodadas **antes** da implementação: as que dependem
da tinta nova devem falhar, e `17` e as demais devem passar.

## Risks / Trade-offs

- **Teto de triângulos quase cheio**: sobram cerca de 50 triângulos depois desta
  change. → Qualquer próxima pintura precisa atualizar a base de
  `measure_scenario_cost` de propósito, com justificativa e com o OK do usuário.
  Se a medição desta passar do teto, parar e perguntar antes de mexer no gate.
- **Checagens antigas que amostram o asfalto da avenida** podem passar a
  encontrar tinta (por exemplo, perto das bocas de lobo). → `PAINT_KEYS` já está
  nas listas de chaves. Cada checagem que esperava "asfalto" num ponto que agora é
  tinta é revisada caso a caso, sem afrouxar a regra geral.
- **Diferenças do desenho** na ciclovia (cores invertidas) e na área de conflito
  (X em vez de quadriculado). → Ficam como estão, e o relatório registra isso. Se
  o usuário quiser mudar, é outra change.
- **Medidas visuais** (trecho contínuo de 10 m, traço de 2 m) seguem o desenho e
  a rua, não uma norma. → Ficam em constantes e podem ser ajustadas depois das
  capturas.
