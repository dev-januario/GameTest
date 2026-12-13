## Context

A rua residencial corre em `z` e cruza a avenida (eixo `x`) no centro. Cada
lado do cruzamento é um **braço** da rua.

| Elemento | Onde (em cada braço, `\|z\|` cresce para longe da avenida) |
|---|---|
| Asfalto da rua | `\|x\| < 6,00`; sarjeta de `5,65` a `6,00` |
| Faixas (já em `ScenarioPlan`) | estacionamento `3 ≤ \|x\| ≤ 6`, circulação `0 ≤ \|x\| ≤ 3` de cada lado (`STREET_PARKING_W`, `STREET_CIRC_W`) |
| Alinhamento dos lotes da avenida | `\|z\| = 16,1` (`AVE_HALF`) |
| Faixa de pedestre da rua | `15,0 ≤ \|z\| ≤ 19,0`, `\|x\| ≤ 5,45` |
| Fim do asfalto (praça) | `\|z\| = 45,65` (`street_asphalt_end_edge()`), guia da praça em `46,0` |
| Bocas de lobo da rua | na sarjeta, `\|x\|` de `5,68` a `6,00`, em `\|z\|` = 18,3, 31,05 e 43,8 |
| Jogador | nasce em `(7; 26)`, na calçada leste do braço `z > 0`, olhando para a avenida |

A tinta branca e amarela já existe: malhas `M_paint_white` e `M_paint_yellow`,
materiais `road_paint_white` e `road_paint_yellow` (em `WET_SURFACES`), a
`ROAD_Y + 0,006`. As restrições do projeto estão descritas nas changes
arquivadas `add-bike-lane-markings` e `add-crosswalks-and-box-junction`: nenhuma
superfície coplanar, teto de draws e UV triplanar de mundo.

O cenário não tem veículos. A regra de mão de direção hoje só decide de que lado
vai a linha de retenção, mas fica registrada para o tráfego e o estacionamento que
vierem depois.

## Goals / Non-Goals

**Goals:**

- Guardar o padrão "rua ligada à avenida" como uma classe reutilizável. Um braço
  novo da mesma classe recebe a mesma sinalização só por ser declarado.
- Sinalização igual ao desenho: linha central amarela contínua perto da avenida e
  tracejada depois, retenção só na faixa de aproximação, e vagas contornadas dos
  dois lados.
- Mão de direção pela direita, calculada a partir do sentido do braço, sem lado
  fixo no código de desenho.
- Nenhuma malha nova e custo dentro do teto atual.

**Non-Goals:**

- A classe "rua ligada a outra rua". Fica para uma change futura.
- Sinalização da avenida (eixo, divisórias, estacionamento).
- Vagas individuais (marcas de cada vaga), setas, pintura de guia amarela e placas.
- Veículos e tráfego.

## Decisions

### D1. A classe fica num script próprio, `StreetClass`

Novo `scripts/scenario/street_class.gd` (`class_name StreetClass`, só funções
estáticas, como o `ScenarioPlan`). O script tem:

- o id da classe `AVENUE_CONNECTED`;
- as medidas das faixas e das marcações da classe;
- a regra de mão de direção;
- `markings(arm)`, que devolve a lista de peças de tinta de um braço
  (`{poly: PackedVector2Array, color: "white"|"yellow", kind}`).

O `ScenarioPlan` só declara os braços, e o construtor só desenha o que a classe
devolve.

*Alternativas:* (a) constantes soltas no `ScenarioPlan`, como as da faixa de
pedestre. Foi rejeitada porque o padrão ficaria preso a esta rua, e o pedido é
guardar a classe para reusar. (b) Um `Resource` `.tres` editável no editor. Foi
rejeitada por ser cedo: não há ainda uma segunda classe nem edição no editor que
justifiquem.

### D2. Braço descrito por origem e sentido; marcações em coordenadas do braço

`ScenarioPlan.street_arms()` devolve um dicionário por braço:
`{class, dir, ...}`. `dir` é o vetor unitário que aponta para longe da avenida
(`(0, +1)` e `(0, −1)` hoje). Também vêm as distâncias que a classe precisa:
fim da faixa de pedestre (`19,0`), alinhamento da avenida (`16,1`), fim do asfalto
(`45,65`) e borda do asfalto (`5,65`).

A classe calcula tudo em coordenadas do braço:

- `s`: distância ao centro do cruzamento, ao longo de `dir`;
- `t`: deslocamento lateral, positivo para o lado da faixa de aproximação.

Depois converte para o mundo com `p = s·dir + t·lado`. As peças saem como
polígonos de 4 pontos, então um braço futuro em outra direção funciona sem mudar a
classe.

*Alternativa:* `Rect2` direto no mundo, como as faixas de pedestre. Foi rejeitada
porque só funciona para braços alinhados aos eixos e porque obrigaria a escrever o
lado de cada braço à mão.

### D3. Mão de direção pela direita

Quem vai para a avenida anda no sentido `−dir`. A direita de um sentido `v` no
plano XZ do Godot (y para cima) é `(−v.y, v.x)`. Então
`lado = (dir.y, −dir.x)`:

| Braço | `dir` | Lado da aproximação | Faixa de aproximação |
|---|---|---|---|
| `z > 0` | `(0, +1)` | `(+1, 0)` | `0 ≤ x ≤ 3` (lado do jogador no spawn) |
| `z < 0` | `(0, −1)` | `(−1, 0)` | `−3 ≤ x ≤ 0` |

Os dois braços ficam simétricos pelo centro (giro de 180°), como na regra do spec.
A mesma fórmula já é usada em `scripts/city/traffic_system.gd`
(`right = Vector2(-nf.y, nf.x)`), então o tráfego futuro concorda com ela.

### D4. Medidas da classe (coordenadas do braço)

| Peça | Cor | `s` (ao longo) | `t` (lateral) |
|---|---|---|---|
| Linha central contínua | amarela | `20,6 → 30,6` (10 m) | `−0,05 → +0,05` |
| Linha central tracejada | amarela | traços de **2 m**, espaços de **2 m**, a partir de `30,6`: `32,6–34,6`, `36,6–38,6`, `40,6–42,6` | `−0,05 → +0,05` |
| Linha de retenção | branca | `20,6 → 21,0` (0,40 m) | `+0,05 → +5,45` |
| Vaga, lado da aproximação | branca, contorno de 0,10 m | `21,1 → 44,65` | `+3,00 → +5,45` |
| Vaga, outro lado | branca, contorno de 0,10 m | `21,1 → 44,65` | `−5,45 → −3,00` |

De onde vêm os números:

- **Retenção a 1,6 m da faixa de pedestre** (`19,0 + 1,6 = 20,6`), com 0,40 m de
  largura. A linha central contínua começa no mesmo `s` que a retenção, e as duas
  se encontram borda com borda em `t = 0,05`, como no desenho.
- **Vagas começam a 5 m do alinhamento da avenida** (`16,1 + 5,0 = 21,1`), a
  distância mínima do CTB para estacionar perto de uma via transversal. Começam
  também depois da retenção (`21,0`), deixando 0,1 m de asfalto entre elas.
- **Fim a 1 m antes do fim do asfalto** (`45,65 − 1,0 = 44,65`), para a linha
  central e para as vagas. O tracejado só coloca traços inteiros: `44,6–46,6` não
  cabe, então são 3 traços, como no desenho.
- **Folga de 0,2 m até a sarjeta** (`5,65 − 0,2 = 5,45`), a mesma `PAINT_CLEAR`
  das faixas de pedestre. As bocas de lobo ficam na sarjeta (`|x| ≥ 5,68`), longe
  da tinta.
- **Borda interna da vaga** na divisa entre estacionamento e circulação: a linha
  ocupa `3,00–3,10`, dentro da faixa de estacionamento.
- O contorno da vaga é feito de 4 peças sem sobreposição: os dois lados longos
  inteiros e os dois lados curtos entre eles, como a borda da área de conflito.

As medidas ficam em constantes da classe (`CENTER_SOLID_LEN`, `CENTER_DASH`,
`CENTER_GAP`, `STOP_OFFSET`, `STOP_W`, `PARKING_CLEAR`, `END_CLEAR`, `LINE_W`)
para poderem ser ajustadas depois de ver as capturas.

### D5. Desenho nas malhas de tinta existentes

O novo passo `_build_street_class_paint()` vem logo depois de
`_build_intersection_paint()`. Ele percorre `ScenarioPlan.street_arms()`, pede as
peças a `StreetClass.markings(arm)` e emite cada uma com `polygon_up` em
`M_paint_white` ou `M_paint_yellow`, a `ROAD_Y + 0,006`. Nenhuma malha nova (o
total continua em 188). São 13 peças por braço, 26 quads, cerca de **+52
triângulos**.

### D6. Testes

Em `tools/validate_scenario.gd`:

- `_paint_allowed_at` passa a aceitar as áreas da tabela D4, escritas no teste de
  propósito (como em D1/D2 das faixas de pedestre). Assim um erro na classe não se
  valida sozinho.
- `_test_street_class_markings()` com as checagens `46a`–`46i`. O teste calcula o
  lado da aproximação pela sua própria conta da direita, sem usar a classe. As
  checagens:
  - `46a`: braços e classe;
  - `46b`: aproximação à direita nos dois braços;
  - `46c`: linha central contínua;
  - `46d`: tracejado regular e 3 traços;
  - `46e`: retenção só do lado da aproximação, a 1,6 m da faixa nos dois braços;
  - `46f`: vagas dos dois lados, do mesmo trecho, com início ≥ 21,1 e borda
    ≤ 5,45;
  - `46g`: nenhuma tinta empilhada nas junções retenção/linha central e
    retenção/vaga;
  - `46h`: simetria pelo centro;
  - `46i`: tinta em `ROAD_Y + 0,006` com asfalto embaixo.

  As amostras das junções ficam 1 cm para cada lado da aresta comum: um ponto
  exatamente sobre a aresta toca as duas peças sem haver área sobreposta.
- As checagens são escritas e rodadas **antes** da implementação. As que
  dependem da tinta nova devem falhar, e a simetria e a regra de classe também.

## Risks / Trade-offs

- **Pouca folga no teto de triângulos**: o total vai a cerca de 37.417, para um
  limite de 37.568 (base 34.153 + 10%). Sobram cerca de 150 triângulos para a
  próxima pintura → a próxima change de sinalização deve atualizar a base do
  `measure_scenario_cost` de propósito, com justificativa.
- **Checagens antigas que amostram o asfalto da rua** podem passar a encontrar
  tinta (por exemplo, perto das bocas de lobo ou na faixa de pedestre) → as listas
  de chaves já incluem `paint_*`. Qualquer checagem que esperava "asfalto" num
  ponto que agora é tinta é revisada caso a caso, sem afrouxar a regra geral.
- **A ponta da rua é uma praça, não outra via**: o padrão termina 1 m antes dela.
  Quando houver ruas ligadas a outras ruas, a ponta distante de um braço pode
  precisar de marcação própria → fica para a change da segunda classe.
- **O tracejado não é simétrico pelo cruzamento** (começa no fim do trecho
  contínuo). Isso é intencional: cada braço é medido a partir da sua própria
  retenção, e a simetria pelo centro continua valendo entre os dois braços.
- **Medidas visuais** (traço de 2 m, trecho contínuo de 10 m) foram escolhidas
  pelo desenho, não por norma → ficam em constantes e podem ser ajustadas depois
  das capturas sem mudar o spec.
