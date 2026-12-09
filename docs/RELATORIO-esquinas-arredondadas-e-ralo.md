# Relatório — esquinas arredondadas e ralo integrado à sarjeta

> Correção de dois defeitos visuais da infraestrutura viária do cenário
> experimental (100 × 100 m). Todos os números abaixo foram medidos com sondas
> read-only sobre a cena em execução (pilha de superfícies por ponto XZ).

## Sintomas relatados

1. **Ralo "desintegrado" da calçada.** Ao mover a câmera, o ralo mostrava uma
   borda de concreto mais larga que a da calçada, como uma chapa pousada sobre
   o asfalto.
2. **Esquinas sem calçada e quadradas.** Em todas as quatro esquinas do
   cruzamento, sobrava um "L" de grama exposta e o canto era um ângulo vivo de
   90°.

## Causa raiz (medida)

### Ralo

`_build_drains()` desenhava a moldura como quatro quads PLANOS na cota da rua
(`ROAD_Y = 0.020`), material `curb`, avançando `DRAIN_FRAME = 0.10 m` para além
da abertura. Consequências, comprovadas por sonda:

| medição | antes |
| --- | --- |
| superfícies em `(5.63, 18.30)` | `asphalt`, `curb`, `curb` — todas em `y=+0.0200` → **z-fighting** |
| borda da moldura no lado da pista | chega a `x=5.58` (borda do asfalto é `5.65`) → **7 cm sobre a pista** |
| borda da moldura no lado da calçada | chega a `x=6.38` → **38 cm além da guia** (`CURB_W = 0.20`) |
| altura da moldura vs. topo da guia | `0.020` vs `CURB_H = 0.150` → lê como chapa, não rebaixo |

### Esquinas

As guias retas paravam no canto vivo (`z = ±AVE_HALF`, `x = ±STREET_HALF`) e a
laje de esquina era um retângulo `[6.2, 8.0] × [13.8, 16.1]`. Faltavam as duas
faixas de topo de guia que viram a esquina, então o plano de gramado
(`y = -0.10`) aparecia. Sondas em `(6.10,14.50)`, `(7.00,13.70)`, `(7.50,13.70)`
e os três espelhamentos retornavam todos `ground` — vão simétrico nas 4
esquinas.

## Correção

### 1) Concordância (curb return) arredondada

Fonte única em `ScenarioPlan`:

- `CORNER_RADIUS = 1.2 m`, `CORNER_SEGMENTS = 12`.
- `corner_return(sx, sz)` — arco tangente às duas guias (rua e avenida),
  varrendo 90°, com os pontos de tangência exatos.
- `corner_slab_polygon(sx, sz)` — laje de calçada com o canto interno recortado
  pelo arco (raio `CORNER_RADIUS − CURB_W`), polígono convexo.
- `corner_asphalt_polygon(sx, sz)` — o "fillet" de asfalto que preenche o
  triângulo de pista criado ao arredondar (raio externo `CORNER_RADIUS +
  GUTTER_W`), para que nenhum ponto do canto exponha grama.

No construtor:

- `ScenarioMesh.polygon_up/down` triangulam o polígono em leque com orientação
  escolhida em runtime (nunca invertida).
- `_curb_arc()` extruza o perfil `curb_profile()` de forma CONTÍNUA ao longo do
  arco, sem tampas internas — o meio-fio fecha com as guias retas sem emenda.
  As guias retas passaram a terminar na tangente do arco
  (`AVE_CARRIAGE_OUTER + R` e `STREET_ASPHALT_HALF + R`).
- A colisão do arco usa caixas finas por segmento, cobrindo o arco e a laje.

Verificação numérica do arco (4 cantos): desvio de raio `1e-6 m`, varredura
`1.5708 rad`, área da laje = retângulo − recorte (erro `0.002 m²`).

### 2) Ralo integrado à sarjeta

A moldura deixou de ser um anel plano na pista. Agora:

- Fica **dentro da faixa da sarjeta** (`v ∈ [0, GUTTER_W − 0.02]`), terminando
  exatamente na borda do asfalto — nada de chapa sobre a pista.
- Segue o **perfil rebaixado** da sarjeta (`_gutter_y()` interpola
  `curb_profile()`), então não há superfície coplanar com o asfalto.
- A caixa e a grade foram rebaixadas para o nível do pano de sarjeta; a grade
  fica logo abaixo, sem sobressair.
- `DRAIN_DEPTH` ajustado de `0.10` → `0.09` para o fundo da caixa ficar ACIMA
  do plano de gramado (`−0.088 > −0.10`), sem gramado aparecendo no bocal.

## Medições após a correção

- **Grama exposta nas 4 esquinas:** `0 / 3100` amostras (antes: vão em L em
  todas).
- **Colisão do arco:** `0 / 52` furos; 116 raios de teste, `0` buracos.
- **Moldura do ralo na pista:** `0 / 24` invadem; `24 / 24` bocas com a borda
  do asfalto coberta por sarjeta/moldura.
- **Fundo da boca:** `y = −0.088` (acima de `−0.100`), com profundidade real
  (abaixo da sarjeta em `0.002`).
- **Abertura da boca:** mostra a caixa (`drain_void`) em `24 / 24`.

## Desempenho

Medido em worktree limpo (HEAD) vs. após a mudança, vista de spawn:

| | draws | prims |
| --- | --- | --- |
| HEAD | 248 | 214 468 |
| após | 248 | 215 204 |

Mesmas draw calls; +736 primitivas (+0,34 %) — sem regressão.

## Testes

`./run_tests.sh`: **7/7 suítes passaram**, zero `[FAIL]`. Itens novos em
`tools/validate_scenario.gd`:

- `44am` — nenhuma grama exposta nas 4 esquinas.
- `44an` — esquinas arredondadas (arco `r = 1.2 m`, 4 cantos).
- `44ao` — colisão do arco caminhável, sem buraco.
- `44ap` — moldura da boca não invade a pista.
- `44aq` — borda do asfalto coberta pela sarjeta/moldura.
- `44ar` — fundo da boca acima do gramado.
- `44as` — boca tem profundidade real.
- `44at` — abertura da boca mostra a caixa.

Itens 44a–44al (perfil, larguras, colisão, sarjeta, escoamento) continuam
verdes: a largura da calçada (guia + laje = 2,0 m) e a política de espaçamento
das bocas foram preservadas.

## Constantes finais

- `ScenarioPlan.CORNER_RADIUS = 1.2` m · `CORNER_SEGMENTS = 12`.
- Margem da moldura na sarjeta: `0.02` m (borda do asfalto).
- `ScenarioPlan.DRAIN_DEPTH = 0.09` m (fundo em `−0.088`).

## Evidências visuais

Em `docs/capturas/infra_*.png`:

- `infra_corner_{ne,nw,sw,se}_persp.png` — vista rasante de cada esquina.
- `infra_corner_{ne,nw,sw,se}_top.png` — vista de cima de cada esquina.
- `infra_drain_persp.png` / `infra_drain_player.png` — boca de lobo.

Ferramenta: `tools/capture_corners_drain.gd`.
