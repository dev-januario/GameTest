# Relatório — Correção da iluminação noturna (v1.5)

**Data:** 07/12/2026 (horário de Brasília)
**Escopo:** remover "luz inventada", escurecer a noite, corrigir a Lua e as
sombras, eliminar as faixas no chão e criar um modo de debug de iluminação.

---

## 1. Sintomas relatados

1. O chão fica **claro demais** à noite, com tom "marrom/quente" no asfalto.
2. Faixas de pedestre **quase brancas** e brilhantes à noite.
3. **Listras/faixas no chão** que "partem do horizonte" e mudam de posição
   quando a câmera se move.
4. **Sombra sem fonte** aparente, como se algo invisível projetasse sombra.
5. **Lua nova** iluminando igual à cheia (ou mais claro ainda).

---

## 2. Método

Todo diagnóstico foi feito **por medição**, não por inspeção visual: para cada
hipótese foi escrito um script em `tools/` que altera **uma variável por vez** e
mede pixels (luminância média, energia de alta frequência, FFT, autocorrelação).
Armadilhas encontradas e contornadas:

- `AtmosphereController._process()` reescreve luzes/ambiente **a cada frame**.
  Qualquer A/B precisa de `set_process(false)` no controlador (e no color
  grade), senão a mudança é desfeita no frame seguinte.
- `ScenarioLights` redistribuía sombras no próprio `_process`; desligar
  `shadow_enabled` nas luzes não bastava — era preciso congelar o **nó**.
- **Desligar uma luz escurece a cena**, e cena escura tem métrica de "faixas"
  baixa por construção. Todas as comparações passaram a usar métrica
  **normalizada pela luminância média**.
- `Viewport.get_texture().get_image()` só é válido **após**
  `RenderingServer.frame_post_draw`; dentro de `_process` devolve imagem vazia.

---

## 3. Causas encontradas (com números)

### 3.1 "Luz inventada": sombra de SpotLight **acrescenta** luz

O achado mais importante. Nesta build (Godot 4.7.2, `gl_compatibility`, Iris Xe),
ligar `shadow_enabled` numa `SpotLight3D` **deixa o chão mais claro**:

| Configuração | Sombra OFF | Sombra ON | Razão |
| --- | --- | --- | --- |
| 4 luminárias (cena mínima) | 0,428 | 0,672 | **1,57×** |
| 4 luminárias (jogo) | 0,425 | 0,665 | **1,56×** |
| 1 luminária isolada | 0,044 | 0,044 | 1,00 |

Caracterização (todas medidas, nenhuma altera o efeito):

- independente do **tamanho do atlas** de sombras (256 … 8192 idênticos);
- independente de `shadow_bias`, `shadow_normal_bias`, `shadow_opacity`,
  `spot_attenuation`, `spot_angle`, `spot_range`;
- não aparece com 1 luz; aparece a partir de 2–4 luzes com sombra;
- também ocorre com `DirectionalLight3D` (0,334 → 0,342).

**Consequência:** as sombras dos postes eram, elas mesmas, a "luz inventada" e o
brilho extra nas poças. `IntersectionFill` (a luz de preenchimento em `(0,12,0)`,
energia 9, sem poste) também iluminava o cruzamento "do nada".

### 3.2 Noite clara demais

| Parâmetro | Antes | Agora |
| --- | --- | --- |
| `ambient_energy_night` | 0,70 | **0,42** |
| `ambient_energy_floor` | 0,55 | **0,30** |
| `ambient_night` (cor) | (0.34, 0.40, 0.54) | **(0.18, 0.22, 0.32)** |
| Color grade exposição à noite | até **1,24** | **1,00** |

Medido: luminância do chão caiu de **0,49–0,53** para **0,18–0,21**; o chão longe
de postes caiu de **0,15–0,19** para **0,05–0,07**; dentro das poças ficou em
**0,27** (≈ 4× o entorno).

### 3.3 Sol projetando sombra abaixo do horizonte

Medido às 21h: `sun_elevation = −0,68`, energia 0,06, mas `shadow_enabled = true`.
A sombra direcional com Sol rasante é justamente o cenário que espalha o shadow
map pelo chão. A energia era tão baixa que o A/B dava delta ≈ 0 — ou seja, a
sombra não contribuía com nada além de artefato.

### 3.4 Lua sem influência da fase

`moon_energy_max = 0,30`, mas o ambiente 0,70 mascarava a diferença: medido
0,153 (cheia) × 0,159 (nova) — praticamente igual. A luz da Lua **não** deve
depender do **tamanho** aparente do disco.

### 3.5 Faixas no chão

Todas as hipóteses abaixo foram **descartadas com medição** (métrica normalizada
idêntica, ou dentro do ruído):

| Hipótese | Teste | Resultado |
| --- | --- | --- |
| Textura / moiré | remover `albedo_texture` do chão | FFT igual |
| Z-fighting rua × avenida | levantar a laje 1 mm e 5 mm | `hf_rel` idêntico (0,0667) |
| Banding 8-bit | exposição 0,85 → 4,0 | mesmo nº de degraus |
| Glow / bloom | `glow_enabled = false` | idêntico (r₄ = 0,88) |
| Limite de 8 luzes/objeto | `max_lights_per_object` 8 → 32 | band 0,0235 → 0,0221 |
| Acne de sombra de poste | sombra ON/OFF | métrica não melhora |

Confirmado por outro lado: as faixas **desaparecem quando os postes desligam**,
ou seja, vêm das `SpotLight3D`. Como o efeito do item 3.1 é exatamente um ganho
de luz dependente de `shadow_enabled`, e o orçamento de sombras era
**reatribuído conforme o jogador anda** (mudando quais luzes ganham sombra), a
explicação coerente é: **degraus de iluminação entre luminárias** + shadow map
rasante. A correção adotada (sombras de poste desligadas + pool fixo) elimina a
fonte em vez de mascarar o sintoma.

### 3.6 Outras fontes sem poste / orçamento estourado

- `IntersectionFill`: luz sem poste (removida).
- 33 `SpotLight3D` simultâneas → **70 de 215 tiles** de chão excediam
  `max_lights_per_object = 8` (critério esfera-AABB do renderer), o que torna a
  iluminação **descontínua nas emendas dos tiles**.

---

## 4. Correções aplicadas

### 4.1 `scripts/scenario/scenario_lights.gd` (reescrito)

- **Pool de luzes reais**: só as **6 luminárias mais próximas** usam
  `SpotLight3D`; as demais usam uma **poça barata** (quad aditivo no chão, mesmo
  diâmetro do cone, com falloff radial no RGB). Fade cruzado de 0,35 s
  (`_pool_weight`): a luz real e a poça somem uma na outra, sem "pop".
- Cada poça tem **material próprio** (a cor é o peso do fade); antes todas
  compartilhavam um material e o fade não funcionava.
- **`LAMP_SHADOWS_ENABLED = false`**: sombras de poste desligadas por padrão
  (motivo medido no item 3.1). A API `set_shadow_budget()` foi mantida.
- **`IntersectionFill` removida** — nenhuma luz existe sem poste correspondente.
- Estado ligado/desligado continua **só pelo horário** (17h→19h acende,
  5h→7h apaga); o pool muda apenas **como** cada poste é representado.

### 4.2 `scripts/atmosphere/atmosphere_controller.gd`

- **Sombra do Sol condicionada**: `shadow_enabled` só com energia ≥ 0,08 **e**
  elevação ≥ 0,342 (~20°), com fade suave (`_sun_shadow_strength`). Distância
  das sombras: 60 m à noite, 220 m de dia.
- **Luz da Lua** proporcional à fração iluminada; direção da luz com elevação
  mínima de ~30° (`_moon_light_dir`), mantendo o azimute — evita sombra rasante
  sem mexer na posição visual do astro.
- **Sombras da Lua** desligadas por padrão (`moon_shadows_enabled = false`).

### 4.3 `scripts/atmosphere/atmosphere_config.gd`

Novos parâmetros (com defaults medidos):
`sun_shadow_min_energy`, `sun_shadow_min_elevation`,
`sun_shadow_distance_night/day`, `sun_shadow_fade_range`,
`moon_shadows_enabled`, `moon_min_elevation`; `moon_energy_max` 0,30 → 0,22;
`ambient_energy_night` 0,70 → 0,42; `ambient_energy_floor` 0,55 → 0,30;
`ambient_night` mais frio.

### 4.4 `scripts/atmosphere/color_grade.gd`

A noite **não** eleva mais a exposição (antes `lerp(1.28, 1.0, day/0.35)`).

### 4.5 `scripts/atmosphere/lighting_debug.gd` (novo) + HUD

Modo debug de iluminação na tecla **F2**: `1` Sol, `2` Lua, `3` ambiente,
`4` postes, `5` sombra do Sol, `6` sombra dos postes, `7` névoa, `8` grade,
`9` glow, `0` restaura. No painel F1 mostra elevação do Sol/Lua, energia de cada
luz, **quais luzes projetam sombra** e a **luminância do chão longe dos postes**
(quartil mais distante das luminárias, medido do frame real).

### 4.6 `scripts/core/graphics_settings.gd`

O preset não mexe mais no orçamento de sombras dos postes (fica 0).

---

## 5. Verificação

### 5.1 Testes automatizados

`./run_tests.sh` — **7 suítes, 436 verificações, 0 falhas**:

| Suíte | Verificações |
| --- | --- |
| `validate_project.gd` | (fundação) |
| `validate_movement.gd` | 198 |
| `validate_scenario.gd` | 60 |
| `validate_scenario_runtime.gd` | 30 |
| `validate_time.gd` | 22 |
| `validate_atmosphere.gd` | **126** |
| `validate_occlusion.gd` | pulado em headless |

Novas verificações em `validate_atmosphere.gd`:
`26b` luz da Lua decresce com a fase · `26c` Lua nova < 25 % da cheia ·
`26d` crescente ≈ minguante · `26e` tamanho não influencia a luz ·
`26f` sombras da Lua desligadas · `38b` ambiente noturno reduzido ·
`38c` ambiente frio/azulado · `38d` grade não superexpõe ·
`64/64b` sombras de poste desligadas · `65/65b` pool fixo em 6 ·
`67b` nenhuma luz sem poste · `67c` `IntersectionFill` removida ·
`67d` uma poça por luminária · `70` sombras desligadas em todos os presets.

### 5.2 Medição antes × depois (`tools/night_acceptance.gd`)

| Condição | Chão (antes) | Chão (agora) | Longe de poste (antes) | Longe (agora) | Na poça (agora) |
| --- | --- | --- | --- | --- | --- |
| Crepúsculo, cheia | 0,506 | **0,229** | 0,153 | **0,047** | 0,210 |
| 21h, cheia | 0,533 | **0,259** | 0,183 | **0,070** | 0,269 |
| 21h, nova | 0,514 | **0,234** | 0,159 | **0,049** | 0,215 |
| 00h, crescente | 0,520 | **0,241** | 0,158 | **0,048** | 0,229 |
| 05h, cheia | 0,533 | **0,262** | 0,188 | **0,073** | 0,273 |
| 21h, chuva | 0,489 | **0,234** | 0,255 | **0,090** | 0,282 |

A **fase lunar agora é visível**: 0,070 (cheia) × 0,049 (nova) no chão longe dos
postes. Antes era 0,183 × 0,159 (diferença de 13 %); agora é **43 %**.

### 5.3 Validação visual 360° (`tools/visual_night_sweep.gd`)

5 posições × 8 direções × 3 fases = **120 capturas**. Pior energia de faixas:
**0,0300** (limiar de ruído medido anteriormente: 0,76/3 em escala de pixel).
Chão longe 0,130 · na poça 0,361 (≈ 2,8× de contraste).

Rampa 16h→20h sem degrau: 0,252 → 0,169 → 0,176 → 0,267 → 0,338 → 0,365 → 0,373
→ 0,374. Caminhada de 24 passos: maior salto 0,111, e o teste fino (0,25 m)
mostra que os saltos estão no **conteúdo da cena** (faixa de pedestre em z ≈ 15),
não na troca de pool.

### 5.4 Desempenho (`tools/measure_performance.gd`)

| Cena | FPS | Draws | Prims |
| --- | --- | --- | --- |
| spawn | **140** | 381 | 111 958 |
| cruzamento | **107** | 358 | 111 132 |
| aérea | **114** | 432 | 85 401 |

Antes (mesma máquina): 120 FPS / ~570 draws / ~230 k prims. O pool de 6 luzes
reais reduziu draws e prims e subiu o FPS.

---

## 6. Arquivos

**Modificados**

- `scripts/scenario/scenario_lights.gd` (reescrito: pool + poças + sombras off)
- `scripts/atmosphere/atmosphere_controller.gd` (sombra do Sol condicionada, Lua)
- `scripts/atmosphere/atmosphere_config.gd` (novos parâmetros e defaults)
- `scripts/atmosphere/color_grade.gd` (sem superexposição noturna)
- `scripts/core/graphics_settings.gd` (orçamento de sombra = 0)
- `scripts/core/hud.gd` (F2 + linhas de iluminação no painel F1)
- `scripts/scenario/scenario_world.gd` (instancia o `LightingDebug`)
- `tools/validate_atmosphere.gd`, `tools/validate_scenario_runtime.gd` (testes)
- `README.md`

**Novos**

- `scripts/atmosphere/lighting_debug.gd` — modo debug de iluminação
- `tools/night_acceptance.gd` — medição antes/depois
- `tools/visual_night_sweep.gd` — validação visual 360°
- `tools/verify_lighting_debug.gd` — verificação do modo debug

---

## 7. Limitações conhecidas

1. **Sem sombra de poste**: a luz dos postes não é bloqueada por paredes. É uma
   escolha medida — a alternativa (sombra ligada) custa **+56 % de brilho** no
   chão e gera faixas. Se o renderer for atualizado, basta pôr
   `LAMP_SHADOWS_ENABLED = true`.
2. **Poça barata é aditiva**: não ilumina fachadas nem o personagem, só o chão.
   Quem está dentro do pool (6 mais próximos) recebe luz real e iluminação
   completa.
3. **Limite de 8 luzes por objeto**: com o pool de 6, nenhum tile deve exceder o
   limite na prática, mas o `ground` (tiles de 25 m) ainda pode receber várias.
   Não foi observado como defeito visual.
4. **Fase lunar e tamanho**: o tamanho aparente do disco é puramente visual; a
   luz depende só da fase. Isso é intencional (documentado em `26e`).
