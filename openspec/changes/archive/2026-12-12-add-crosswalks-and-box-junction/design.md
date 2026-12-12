## Context

O cruzamento fica no centro do cenário. A avenida corre em `x`, e a rua em `z`.

| Elemento | Onde |
|---|---|
| Asfalto da rua | `\|x\| < 6,00` (`STREET_ASPHALT_HALF`); sarjeta de `5,65` a `6,00` |
| Pistas da avenida | `4,60 < \|z\| < 13,60` (`AVE_CARRIAGE_OUTER`); sarjeta externa de `13,25` a `13,60` |
| Ciclovia (tinta vermelha) | `3,35 ≤ \|z\| ≤ 4,60`, a `ROAD_Y + 0,006`, contínua de `x = −50` a `+50` |
| Vão central do cruzamento | `\|z\| < 3,35`, asfalto. O canteiro termina em `\|x\| = 6,00`, com sarjeta de `5,65` a `6,00` na ponta |
| Esquinas | Arco de `R = 1,2` com centro em `(±7,2, ±14,8)`. O arco termina em `\|x\| = 7,2` (lado da avenida) e em `\|z\| = 14,8` (lado da rua) |
| Calçadas | Da rua em `6,0 < \|x\| < 8,0`; da avenida em `13,6 < \|z\| < 16,1` |
| Bocas de lobo junto ao cruzamento | Rua: a primeira em `\|z\| = 18,3` (de 17,9 a 18,7), na sarjeta. Avenida: a primeira em `\|x\| = 10,2` (de 9,8 a 10,6), na sarjeta |

Todo o asfalto do cruzamento está em `y = ROAD_Y` e é uma malha grande por material.

Esta change depende de `add-bike-lane-markings`. Usa as malhas `M_paint_white` e
`M_paint_yellow` e os materiais `road_paint_white` e `road_paint_yellow`, que já
estão em `WET_SURFACES`. A seção "Context" de lá descreve as restrições do projeto
(sem superfície coplanar, teto de draws, chuva por `WET_SURFACES`, UV triplanar de
mundo).

`_region_tris()` em `validate_scenario.gd` só considera uma lista fixa de chaves
(asfalto, calçada, guia, ciclovia, etc.). Malhas de tinta fora dessa lista ficam
invisíveis para as checagens antigas.

## Goals / Non-Goals

**Goals:**

- Faixas de pedestre zebradas nos quatro braços e área de conflito quadriculada no
  miolo, como na foto de referência.
- Pintura sem z-fighting, sem par coplanar, sem cobrir sarjeta, boca de lobo,
  ciclovia ou canteiro.
- Nenhuma malha nova e custo de triângulos dentro da tolerância atual.

**Non-Goals:**

- Travessia pavimentada no canteiro. A faixa da avenida chega à guia do canteiro,
  e o pedestre sobe no gramado até a passarela central, como hoje.
- Rebaixamento de guia ou piso tátil nas esquinas.
- Linhas de retenção, setas, pictogramas e semáforos.
- Mudar a posição das bocas de lobo.

## Decisions

### D1. Faixas de pedestre: posição e medidas

Listras brancas de **0,40 m** com espaços de **0,60 m** (período de 1,0 m) e
**4,0 m** de comprimento no sentido do tráfego, centradas no eixo da via que
atravessam. Cada faixa começa **0,2 m depois do fim do arco da esquina** e as
listras param **0,2 m antes** da borda da sarjeta ou da ciclovia.

| Faixa | Comprimento (sentido do tráfego) | Atravessa | Listras |
|---|---|---|---|
| Rua, braços norte e sul | `15,0 ≤ \|z\| ≤ 19,0` | `\|x\| ≤ 5,45` (10,9 m) | 11, uma centrada em `x = 0`, de −5,20 a +5,20 |
| Avenida, braços leste e oeste, cada pista | `7,4 ≤ \|x\| ≤ 11,4` | `4,80 ≤ \|z\| ≤ 13,05` (8,25 m) | 8, centradas em `\|z\| = 8,925`, de 5,225 a 12,625 |

Ao todo são 6 faixas e 54 listras. O número de listras é o máximo que cabe no vão
com o padrão centrado.

Por quê: 0,40/0,60 m e 4 m de faixa são as medidas usuais de faixa zebrada e
casam com a foto. Começar depois do arco mantém a faixa inteira em pista reta,
sem listra cortada pela curva da guia.

As bocas de lobo mais próximas (rua em `z` 17,9–18,7 e avenida em `x` 9,8–10,6)
ficam **ao lado** do pé da faixa, dentro da sarjeta. A tinta para 0,2 m antes da
sarjeta e não as toca. Ver Risks.

### D2. Área de conflito: três retângulos

A ciclovia atravessa o cruzamento por cima e precisa continuar inteira
("Bike lane is continuous through the intersection"). Por isso a área de conflito
são três retângulos, todos com `|x| ≤ 5,45` (0,2 m livres da sarjeta da ponta do
canteiro):

| Retângulo | `z` |
|---|---|
| Central | `\|z\| ≤ 3,15` (0,2 m antes da tinta da ciclovia) |
| Pista norte | `4,80 ≤ z ≤ 13,60` |
| Pista sul | `−13,60 ≤ z ≤ −4,80` |

As pistas terminam na linha da guia da avenida (`|z| = 13,6`), antes das faixas de
pedestre da rua (que começam em 15,0).

Desenho de cada retângulo:

- borda contínua de **0,20 m** por dentro do retângulo;
- diagonais a 45° nas duas direções, **0,15 m** de largura, espaçadas **1,5 m**
  (medido na perpendicular), com as famílias `x − z = k·1,5·√2` e
  `x + z = k·1,5·√2` passando pela origem. O desenho é simétrico em relação ao
  centro do cruzamento;
- as diagonais são recortadas pelo interior da borda.

Alternativa considerada: um retângulo só, de `|z| ≤ 13,6`, pintado por baixo da
ciclovia. Seria tinta amarela sob a ciclovia (escondida, mas aparecendo nas
bordas) ou cortaria a ciclovia, quebrando o requisito de continuidade.

### D3. Cruzamentos do quadriculado sem sobreposição

Uma família de diagonais (`x − z = c`) sai inteira, recortada só pelo interior da
borda. A outra (`x + z = c`) é recortada também pelas diagonais da primeira, e cada
linha vira trechos entre os cruzamentos. O recorte usa `Geometry2D`
(`intersect_polygons` com o interior da borda, `clip_polygons` com as faixas da
primeira família). Cada pedaço é convexo e é triangulado em leque. Assim nenhum
ponto tem duas peças de tinta.

Alternativa considerada: subir uma família 1 mm. É mais barato, mas cria
superfície empilhada, o que as regras do projeto e a checagem de coplanaridade
evitam.

### D4. Altura da tinta: camada sobre o asfalto, como a ciclovia

A tinta do cruzamento fica em **`ROAD_Y + 0,006`**, a mesma altura da ciclovia, como
quads de topo sobre o asfalto, sem recortar o asfalto. As peças nunca encostam na
ciclovia (margem de 0,2 m), então não existe par coplanar entre as duas. Debaixo
da tinta só há asfalto, então a fresta de 6 mm, vista de lado, mostra asfalto, e
não precisa de saia.

Alternativas:

- *Recortar o asfalto*: o asfalto é uma malha grande por material, e recortar o
  quadriculado diagonal nele multiplicaria os triângulos e mexeria na superfície
  que várias checagens medem.
- *4 mm em vez de 6 mm*: com a câmera do jogador (`near = 0,05`), a precisão de
  profundidade a 50 m fica em ~3 mm. Os 6 mm da ciclovia já se mostraram estáveis.

### D5. Malhas, materiais e custo

Branco vai para `M_paint_white` e amarelo para `M_paint_yellow`, criados na change
da ciclovia. O número de malhas continua em 188.

Triângulos estimados: faixas de pedestre 54 quads (108); área de conflito ~360
(37 + 54 + 54 pedaços de diagonal mais as bordas), somando **~470**. Depois da
change da ciclovia o cenário fica em ~36.919, então o total chega a ~37.390,
abaixo do teto de 37.568 (base 34.153 + 10%). Se a medição passar do teto, a
implementação para e pergunta antes de mexer no gate.

O código fica num passo novo `_build_intersection_paint()` em
`ScenarioBuilder`, chamado depois de `_build_bike_lanes()`. As medidas de D1 e D2
ficam em `ScenarioPlan`, como funções que devolvem os retângulos das faixas e da
área de conflito, usadas pelo builder e pelos testes.

### D6. Validação

Em `tools/validate_scenario.gd`:

- `_region_tris()` e `_surfaces_at()` já incluem `paint_white` e `paint_yellow`
  desde a change da ciclovia (sob a sinalização da ciclovia não há asfalto). As
  checagens novas usam esses mesmos índices; as antigas continuaram passando com a
  tinta do cruzamento, porque ela fica 6 mm acima do asfalto, não é coplanar e
  está fora das amostras que exigem uma chave de asfalto específica.
- `17`: todo vértice branco ou amarelo fica dentro da faixa da ciclovia, de uma
  faixa de pedestre ou de um retângulo da área de conflito.
- Novas checagens (`45a`…):
  - `45a`: os quatro braços têm faixa (rua: 2; avenida: 4), por amostras no eixo de
    cada faixa;
  - `45b`: o padrão das listras é 0,40/0,60 m (tolerância de 1 cm), paralelo ao
    tráfego e centrado;
  - `45c`: nenhum vértice de faixa de pedestre na sarjeta, na ciclovia, no canteiro
    ou no retângulo de uma boca de lobo;
  - `45d`: a borda de cada retângulo da área de conflito é amarela em todo o
    contorno;
  - `45e`: amostras ao longo de diagonais `x ± z = k·1,5·√2` são amarelas, e o
    centro de cada célula é asfalto;
  - `45f`: nenhum vértice amarelo do cruzamento entre `|z| = 3,15` e `4,80`, e
    `44ck` (ciclovia contínua) continua passando;
  - `45g`: nos cruzamentos do quadriculado e nas junções com a borda (amostradas
    2 cm para dentro, fora da aresta comum), uma única superfície de tinta por
    ponto;
  - `45h`: a tinta está em `ROAD_Y + 0,006` e a superfície logo abaixo é asfalto.
- Chuva: a checagem de materiais em `WET_SURFACES` da change da ciclovia já cobre
  os dois materiais.
- `validate_scenario_runtime.gd`, `10` (atravessa a avenida a pé): sem mudança,
  porque a colisão não muda. Deve continuar passando.

## Risks / Trade-offs

- [Bocas de lobo ao lado do pé das faixas] → A tinta para antes da sarjeta e não
  toca a boca. Em rua real é comum a boca ficar na esquina. Mover bocas mudaria o
  requisito "Drain spacing policy unchanged" e fica fora daqui.
- [O pedestre que atravessa a avenida pela faixa chega ao gramado do canteiro] →
  Fora do escopo (Non-Goals). Uma travessia pavimentada no canteiro pode ser uma
  change à parte.
- [Ordem com a change da ciclovia] → As duas mudam o mesmo requisito. O bloco
  MODIFIED desta change já traz o texto final (ciclovia + faixas + área de
  conflito), então ela precisa ser **arquivada depois** de
  `add-bike-lane-markings`. Ao contrário, o bloco da ciclovia sobrescreveria este.
- [Cintilação das diagonais finas ao longe] → Mesmo material com mipmap
  anisotrópico. Conferir na captura elevada; se cintilar, as diagonais podem ir
  para 0,20 m sem mudar a spec.
- [As marcações anteriores foram removidas por estarem "erradas"] → As capturas
  "depois" incluem uma vista elevada, como a foto de referência, para comparar
  antes de arquivar.
- [`Purpose` de `street-markings` desatualizado] → Já previsto no follow-up da
  change da ciclovia. Atualizar à mão no arquivamento desta, que é a última.

## Migration Plan

Implementar e arquivar depois de `add-bike-lane-markings`. Reverter é remover a
chamada de `_build_intersection_paint()`. A colisão e as outras malhas não mudam.
