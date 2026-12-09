# Relatório — Refinamento da infraestrutura viária (v1)

> Meio-fio de concreto, transição asfalto→sarjeta→calçada e sistema de drenagem.
> Godot 4.7.2 · GDScript · renderer **Forward+**

---

## 1. A causa raiz da "faixa esverdeada"

**Não era textura, material nem z-fighting.** Era **winding invertido das faces
verticais**, descartadas pelo backface culling — o que se via era o **gramado
(y = −0,10) que está atrás do meio-fio**.

### Prova numérica

`ScenarioMesh.commit()` calcula a normal como `(c-a).cross(b-a)` — o **negativo**
do produto vetorial padrão. Conferindo contra `box()` (que é correto):

| face | normal calculada | esperada | resultado |
|---|---|---|---|
| `_slab` +Z (z1) | −Z | +Z | **INVERTIDA** |
| `_slab` −Z (z0) | +Z | −Z | **INVERTIDA** |
| `_slab` −X (x0) | +X | −X | **INVERTIDA** |
| `_slab` +X (x1) | −X | +X | **INVERTIDA** |
| `_curb_face` LESTE x=+6 | +X | −X | **INVERTIDA** |
| `_curb_face` OESTE x=−6 | +X | +X | OK |
| `_curb_face_axis` NORTE z=+13,6 | −Z | −Z | OK |
| `_curb_face_axis` SUL z=−13,6 | −Z | +Z | **INVERTIDA** |

O defeito de código:

```gdscript
func _curb_face(m, a, b, side, top):
    var nx := side * 0.0        # <- `side` era IGNORADO (multiplicado por 0)
```

Como o winding era fixo, **metade das guias ficava sempre invertida** — por isso
o defeito aparecia "em determinados trechos".

### Prova por pixel (A/B)

Câmera rasante na calçada leste da rua:

| configuração | pixels verdes |
|---|---|
| baseline | 1650 |
| `cull_mode = CULL_DISABLED` em todos os materiais | **1275** (−375) |
| idem + gramado/relevo escondidos | 1271 |

Os 1275 restantes são gramado **legítimo** dos quintais. A queda de 375 px ao
desligar o culling prova que a faixa verde era geometria vista "por dentro".

---

## 2. Correção — geometria, não textura

### 2.1 Primitivo à prova de inversão

```gdscript
# scenario_mesh.gd
func quad_facing(a, b, c, d, outward: Vector3) -> void:
    var n := (c - a).cross(b - a)
    if n.dot(outward) < 0.0:
        quad(d, c, b, a)     # inverte a ordem em RUNTIME
    else:
        quad(a, b, c, d)
```

A ordem é escolhida em tempo de execução a partir da normal desejada, então a
face **não pode** sair invertida — qualquer que seja o percurso do perfil.
`wall()` é o caso vertical. `_slab`, `_curb_face`, `_curb_face_axis` e
`_median_nose` foram reescritos sobre eles.

### 2.2 Perfil do meio-fio (fonte única)

`ScenarioPlan.curb_profile()` — a geometria, a colisão e os testes leem **esta
tabela**:

```
 ASFALTO → SARJETA → MEIO-FIO → CALÇADA

 s=-0,35  y=0,020   asfalto, início do pano de sarjeta   (GUTTER_W)
 s=-0,12  y=0,002   fundo da calha                       (GUTTER_DIP = 18 mm)
 s=-0,02  y=0,002   pé do meio-fio
 s=+0,028 y=0,128   topo da face, recuado pelo talude    (CURB_BATTER)
 s=+0,050 y=0,150   fim do chanfro do canto              (CURB_CHAMFER)
 s=+0,200 y=0,150   borda interna do topo = calçada      (CURB_W)
```

`s` é a distância a partir da borda nominal da pista (`s<0` = pista,
`s>0` = calçada).

**A largura total NÃO mudou.** O asfalto cede `GUTTER_W` na borda
(`street_asphalt_edge()` = 5,65 m) e o topo do meio-fio começa em
`street_walk_inner()` = 6,20 m. Pista + calçada continuam exatamente iguais.

### 2.3 Normal do perfil sem classificar segmentos

```gdscript
var n2 := Vector2(-(y1 - y0), s1 - s0).normalized()   # (-dy, ds)
var nrm := (outward3 * n2.x + Vector3.UP * n2.y).normalized()
```

Uma única fórmula serve para o pano de sarjeta (quase horizontal), a face
vertical e o chanfro. A primeira versão classificava por `abs(y1-y0) < eps` e
tratava o pano de sarjeta como **parede** — ele era descartado visto de cima e
o gramado aparecia de novo na calha.

### 2.4 Detalhes de acabamento

- **Juntas de dilatação** a cada 1,8 m (rebaixo de 6 mm, 16 mm de largura).
- **Chanfro** de 22 mm no canto superior (mata a aresta "plástica").
- **Talude** de 28 mm na face (meio-fios reais não são verticais).
- **Variação de tonalidade** já existente no material `curb`
  (`TextureFactory.concrete()` + triplanar).
- **Continuidade nas esquinas**: os *pads* de esquina agora começam em
  `street_walk_inner()`/`avenue_walk_inner()`, encaixando no topo do meio-fio
  sem sobreposição.

### 2.5 Z-fighting terreno × calçada (defeito secundário, corrigido)

`ScenarioTerrain` encontrava a calçada em **exatamente** `CURB_H` — coplanar com
a laje de concreto (0,1500 vs 0,1500), gerando grama piscando na borda do
quarteirão. Novo `EDGE_SINK = 0,012` mantém o terreno 12 mm abaixo.

---

## 3. Bocas de lobo

### 3.1 Distribuição (lógica de escoamento)

`ScenarioPlan.drain_specs()` → **24 dispositivos**:

- **junto ao pé do meio-fio** (ponto baixo da sarjeta), nunca no meio da pista;
- **a montante das esquinas**, onde o escoamento de dois trechos converge
  (as vias são planas, então o "ponto baixo" é a própria esquina);
- **repetidos em trechos extensos**: maior vão = 18,8 m;
- **afastados** de faixas de pedestres, rampas e do cruzamento
  (`DRAIN_EDGE_CLEAR` = 2,2 m).

### 3.2 Geometria

`_build_drains()` monta, por dispositivo:

1. **caixa interna escura** (`drain_void`, albedo 0,085) — fundo + 4 paredes,
   dá a profundidade;
2. **moldura de concreto** como **anel plano** na cota da rua (não cobre o vão);
3. **grade metálica** (`metal_dark`) de 6 barras **abaixo** do nível da rua.

O pano de sarjeta é **recortado** onde há boca (`_skips_for()` →
`in_skip and s1 <= 0`): abre-se um vão real por onde a água entra. A face, o
chanfro e o topo do meio-fio **continuam contínuos** — a guia não é interrompida.

> **Armadilha encontrada:** `DRAIN_DEPTH` precisa manter o fundo da caixa
> **acima** de `GROUND_Y − 0,10`. Com 0,55 m o plano de gramado ficava mais
> próximo da câmera e aparecia *dentro* do bocal. Valor final: 0,10 m.

---

## 4. Integração com chuva e clima

Sem simulação hidráulica — apenas coerência visual:

- `WET_SURFACES` ganhou `"curb"`: o concreto da guia escurece e fica espelhado
  junto com o asfalto. `drain_void` ficou **fora** de propósito (o interior da
  caixa deve permanecer fosco).
- Novo sinal `AtmosphereController.wetness_changed(value)` com histerese de 2%
  (não reenvia uniform a cada frame em chuva estável).
- `shaders/gutter_flow.gdshader`: película fina sobre o pano de sarjeta, com
  estrias animadas que **convergem para a boca de lobo mais próxima**
  (`drain_pos`), acelerando perto da captação. `wetness <= 0` → `discard`.
- `ScenarioBuilder.build_gutter_flow()` / `update_gutter_flow(wet)`, acionados
  por `ScenarioWorld._on_wetness_changed`. **1 nó por trecho de guia (8)**.

**Medição isolada** (mesma câmera, mesma luz, só a película ligada/desligada):
**0,45%** dos pixels mudam — exclusivamente a faixa da sarjeta, delta máximo 190.

A água **não atravessa** o concreto: a película é recortada pela mesma máscara
do pano de sarjeta e não existe nas regiões elevadas (calçada, canteiro, praça).

---

## 5. Dois bugs meus, encontrados pelos testes

Os testes de runtime pegaram regressões reais que eu introduzi:

1. **A caixa de colisão incluía a sarjeta** → o jogador era barrado 35 cm antes
   da guia (`x=5,9`, não subia). Corrigido: a colisão começa no pé da guia
   (`s_in = −0,02`); a sarjeta é caminhável (calha de 18 mm).
2. **Eixos da caixa invertidos**: `Vector2(thick, len)` quando deveria ser
   `Vector2(len, thick)` — gerava uma laje comprida **atravessando a pista**.
   Regra correta: guia ao longo de Z → fina em X.

Ambos foram detectados por `validate_scenario_runtime.gd` itens 5/6, não por
inspeção visual.

---

## 6. Validação

### Testes de regressão novos — `validate_scenario.gd` 44a–44ae (22 itens)

| item | verifica |
|---|---|
| 44a–44f | perfil coerente, calha rebaixada, largura preservada |
| 44g–44j | volume 3D real: **3196 triângulos**, assenta no asfalto |
| **44k** | **0/288 pontos com grama entre asfalto e calçada** |
| **44l** | **138/138 pontos da faixa de transição são concreto** |
| 44m | nenhuma superfície coplanar na borda do asfalto |
| 44n–44r | 24 bocas, junto ao pé da guia, fora do cruzamento, vão ≤ 18,8 m |
| 44s–44u | grade metálica, caixa presente, sem acne de sombra |
| 44v–44ae | molhagem inclui `curb`/exclui `drain_void`; escoamento liga, desliga e converge para boca real (8/8) |

### Suítes

| suíte | verificações | falhas |
|---|---|---|
| fundação | — | 0 |
| movimentação | 198 | 0 |
| cenário | **102** | 0 |
| runtime do cenário | 30 | 0 |
| tempo / dia-noite | 22 | 0 |
| atmosfera | 197 | 0 |
| oclusão (framebuffer real) | 3 | 0 |

### Desempenho

| vista | FPS med. | draws | prims |
|---|---|---|---|
| spawn | 63 | 207 | 210 508 |
| cruzamento | 57 | 218 | 211 144 |
| aérea | 54 | 279 | 161 320 |

Baseline documentado: 240 draws / 213k prims. **Sem regressão** — o meio-fio
inteiro é uma única malha (`M_curb`, 1 draw call) e as bocas compartilham os
materiais `curb`/`metal_dark`/`drain_void`.

---

## 7. Arquivos modificados

| arquivo | mudança |
|---|---|
| `scripts/scenario/scenario_mesh.gd` | `quad_facing()` + `wall()` (primitivos à prova de inversão) |
| `scripts/scenario/scenario_plan.gd` | constantes de meio-fio/drenagem, `curb_profile()`, `drain_specs()`, bordas derivadas |
| `scripts/scenario/scenario_builder.gd` | `_curb_run()`, `_build_drains()`, `_slab`/`_curb_face` corrigidos, `build_gutter_flow()`/`update_gutter_flow()`, `_skips_for()` |
| `scripts/scenario/scenario_terrain.gd` | `EDGE_SINK` (z-fighting na borda do bloco) |
| `scripts/scenario/scenario_kit.gd` | material `drain_void` |
| `scripts/scenario/scenario_world.gd` | liga `wetness_changed` → escoamento |
| `scripts/atmosphere/atmosphere_controller.gd` | `curb` em `WET_SURFACES`, sinal `wetness_changed`, `wetness()` |
| `shaders/gutter_flow.gdshader` | **novo** — película de escoamento convergente |
| `tools/validate_scenario.gd` | itens 44a–44ae (22 verificações novas) |
| `tools/probe_curb.gd` | **novo** — close-ups rasantes de inspeção |
| `tools/probe_curb_stack.gd` | **novo** — pilha de superfícies por ponto XZ |

---

## 8. Critérios de aceitação

- [x] Não existe mais faixa de grama entre asfalto e calçada — **0/288 pontos**
- [x] O meio-fio tem geometria tridimensional convincente — 3196 triângulos,
      sarjeta + face inclinada + chanfro + topo + juntas
- [x] A separação entre os materiais está visualmente correta — **138/138**
      pontos da faixa são concreto
- [x] Não existem superfícies flutuantes nem interseções incorretas —
      nenhuma coplanaridade na borda; terreno 12 mm abaixo da calçada
- [x] Esquinas e cruzamentos com continuidade — pads encaixados no topo da guia
- [x] Bocas de lobo em posições coerentes — 24, junto ao pé da guia, a montante
      das esquinas, vão máx 18,8 m
- [x] Dispositivos integrados à geometria — vão real recortado na sarjeta, grade
      abaixo do nível da rua, moldura flush
- [x] Imagens de referência usadas como orientação (concreto + grade escura +
      moldura + profundidade)
- [x] Infraestrutura consistente em todo o cenário — as 4 guias + canteiro +
      praças + esquinas usam o MESMO `curb_profile()`
- [x] Desempenho e sistemas preservados — 207 draws vs 240 baseline; 0 falhas
      nas 7 suítes; movimentação/HUD/câmera/clima intactos

---

## 9. Escopo respeitado

Não foram tocados: carros, pedestres, personagens, HUD, câmera, minimapa, GPS,
ciclo dia/noite, iluminação dos postes, geração de casas/vegetação. Nenhuma
segunda infraestrutura paralela foi criada — a existente foi corrigida na
origem.
