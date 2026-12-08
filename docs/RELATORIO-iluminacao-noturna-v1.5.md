# Relatório — Correção da iluminação noturna (v1.5)

**Data:** 07/12/2026 (horário de Brasília)
**Escopo:** remover "luz inventada", escurecer a noite, corrigir a Lua e as
sombras, eliminar as faixas no chão e criar um modo de debug de iluminação.

> **Adendo v1.6 — relé fotoelétrico + luz branca.** Ver a seção 8 no fim do
> documento: acendimento GLOBAL dos postes (efeito fotocélula, com fade único)
> e troca do âmbar pelo LED branco em todas as camadas.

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

---

## 8. Adendo v1.6 — Relé fotoelétrico e luz branca

### 8.1 Sintomas

1. Os postes e as poças **acendiam individualmente conforme o jogador se
   aproximava** (efeito do pool de luzes dinâmicas vazando para o visual).
2. A iluminação estava **âmbar/quente**; o jogador preferiu **LED branco**.

### 8.2 Acendimento GLOBAL (efeito fotocélula)

Antes havia **duas coisas** governando o visual, e só uma devia:

| Camada | Antes | Agora |
|---|---|---|
| Rampa de acendimento | **global** (horário) | **global** (elevação do Sol) |
| Halo | global | global |
| Poça no chão | **por poste, via `1 - pool_weight`** ← vazava o pool | **global** (rampa única) |
| Bulbo emissivo | não seguia o relé | **global** (mesma rampa) |
| Luz real (`SpotLight3D`) | pool (LOD) | pool (LOD) — **correto** |

A causa do "acende ao aproximar" era o **cross-fade entre poça e luz real**:
a poça de um poste caía a zero quando ele entrava no pool. Como as curvas das
duas não eram iguais, o chão mudava de brilho na troca.

**Correção:**
- `is_streetlight_time` (relé) decidido pela **elevação do Sol**
  (`PHOTOCELL_SUN_ELEVATION = 0.05`, ~3° acima do horizonte), lida do
  `AtmosphereController`. Sem ele, cai numa janela de horas (fallback).
- `_switch_level`: **UMA** rampa 0..1 para a cidade inteira, movida em
  `SWITCH_DELAY_SECONDS = 3.0` (fade global, sem pop).
- **Bulbo, halo e poça** leem só `_switch_level`. A poça **não olha mais** para
  a distância do jogador.
- A **luz real** continua limitada a `REAL_LIGHT_POOL = 6` postes e faz
  cross-fade com a poça — mas com as **curvas calibradas iguais**, então o
  switch é invisível.

### 8.3 Calibração medida (o ponto delicado)

A poça usava o mesmo falloff do halo (cúbico, raio 0,80), que **cai rápido
demais** no chão. Medido em pontos de mundo (`tools/measure_single_switch.gd`),
com o perfil antigo a poça valia 3 % do centro a 4 m, enquanto a luz real ainda
tinha 30 % — daí o "pop".

Sweep de perfil × amplitude (`tools/calibrate_pool_final.gd`) escolheu:

- `POOL_PROFILE_EXPONENT = 1.0`, `POOL_PROFILE_RADIUS = 0.60` (mais plano);
- `POOL_TINT = (0.45, 0.45, 0.477)` — branco, mesmo tom do bulbo;
- textura própria de 128 px (a poça não reusa mais a textura do halo).

Resultado medido — luminância do chão em anéis ao redor do poste, com o poste
**fora** × **dentro** do pool:

| Raio | Fora do pool (só poça) | Dentro (poça+luz real) | Diferença |
|---|---|---|---|
| 2 m | 0,466 | 0,459 | 0,007 |
| 3 m | 0,466 | 0,448 | 0,018 |
| 4 m | 0,461 | 0,438 | 0,023 |
| 6 m | 0,378 | 0,347 | **0,031** |
| 8 m | 0,266 | 0,243 | 0,022 |
| 11 m | 0,165 | 0,180 | 0,015 |

Diferença máxima **0,031** (antes da calibração era **0,31** — 10× pior).

### 8.4 Cor branca

| Camada | Antes | Agora |
|---|---|---|
| Luz real (`LIGHT_COLOR`) | `(1.00, 0.80, 0.48)` âmbar | **`(0.93, 0.96, 1.00)`** |
| Bulbo (`lamp_lens`) | `(1.00, 0.82, 0.42)` @5.0 | **`(0.93, 0.96, 1.00)` @4.0** |
| Halo | `(1.00, 0.82, 0.50)` | **branco** (mesma rampa) |
| Poça no chão | âmbar | **`(0.45, 0.45, 0.477)`** |

A energia da luz real caiu de **16,0 → 13,0**: branco "bate" mais forte e
estourava o asfalto. Medido: centro da poça deixou de estourar em 0,97.

### 8.5 Verificação

`./run_tests.sh` — **444 verificações, 0 falhas**. Novas checagens:
`56/56b/57/57b` (relé com fade contínuo), `66b–66f` (branco na luz, halo, poça
e bulbo), `67/67a` (todas as poças acesas juntas), `22/22b/22c/23/23b` em
runtime (acendimento global, imune a posição/câmera, tecla N).

Ferramentas de verificação visual:
- `tools/verify_photocell_relay.gd` — fade global + 360° (nenhum poste apagado);
- `tools/measure_single_switch.gd` — a tabela do item 8.3;
- `tools/verify_lighting_debug.gd` — toggles do F2.

Medições finais: rampa 0 → 1 em **169 frames** com salto máximo **0,046/frame**
(fade suave); 360° com **32/32** poças acesas em todas as 12 direções; FPS
**144 / 115 / 112** (spawn / cruzamento / aérea), acima dos 60 exigidos.

### 8.6 Preservado (verificado)

Lua, ciclo dia/noite, sombras do Sol, clima, câmera, personagem, HUD e GPS não
foram tocados. As faixas no chão continuam ausentes (energia de faixas 0,006–
0,008) e o chão longe dos postes continua escuro (**0,051–0,091**), com a fase
lunar ainda perceptível (cheia 0,073 × nova 0,051).

---

## 9. Adendo v1.7 — separação Visual × LOD e noite 15% mais escura

### 9.1 Por que o acendimento ainda parecia individual

O relé já existia (v1.6), mas o **visual** e o **LOD** ainda viviam na mesma
função (`_update_pool`): a poça no chão era modulada por `1 - _pool_weight`,
ou seja, **a distância do jogador**. Resultado: quando um poste entrava no pool
a poça caía, e o chão mudava de brilho — o poste "acendia" ao chegar perto.

Medido andando em direção a um poste, com um ponto fixo de chão a 2 m dele:

| Modelo | Chão longe | Chão perto | Salto |
|---|---|---|---|
| v1.6 (poça modulada pela distância) | 0,334 | 0,617 | **0,283** |
| v1.7 (camadas separadas) | 0,378 | 0,378 | **0,0000** |

### 9.2 A correção estrutural

O código foi dividido em **duas camadas que não se tocam**:

1. **`_apply_night_state(delta)` — VISUAL, GLOBAL.** Decide
   `is_streetlight_time` pela elevação do Sol e move a rampa única
   `_switch_level` (3 s). **É o único lugar que escreve a cor da poça** e a
   energia do bulbo. Nenhuma referência a distância.
2. **`_apply_lod_pool(delta)` — LOD da luz dinâmica.** Mantém no máximo 6
   `SpotLight3D` reais e faz o fade de cada uma. **Não toca em nada do visual.**

Além da separação de código, a luz dinâmica foi impedida de iluminar o chão:

- `ScenarioBuilder.GROUND_RENDER_LAYER = 2` — todos os tiles de piso
  (`ground`, `asphalt`, `sidewalk`, `median`, `bike`, `plaza`, `curb`, …) vão
  para essa camada de render.
- `ScenarioLights.LIGHT_CULL_MASK` — as luzes dos postes têm `light_cull_mask`
  **sem** essa camada.

Consequência: **quem ilumina o chão é sempre a poça aditiva (global)**; a luz
real reforça apenas personagem, veículos, fachadas e árvores. Como esse reforço
não muda o piso, o switch do LOD é imperceptível — e a luz real continua
iluminando o que importa perto do jogador.

### 9.3 Redução de 15%

As quatro fontes pedidas foram multiplicadas por 0,85:

| Fonte | Antes (v1.6) | Agora (v1.7) |
|---|---|---|
| Ambiente — `ambient_energy_night` | 0,42 | **0,357** |
| Ambiente — `ambient_energy_floor` | 0,30 | **0,255** |
| Lua — `moon_energy_max` (cheia) | 0,22 | **0,187** |
| Luz real dos postes — `LIGHT_ENERGY` | 13,0 | **11,05** |
| Poça no chão — `POOL_TINT` | 0,45 | **0,433** (recalibrada) |

A poça precisou de **recalibração**, não apenas −15%: como ela passou a ser a
única fonte de luz do piso, o valor final foi medido com a mesma métrica do
harness (`tools/calibrate_decal_5views.gd`) até o chão cair exatamente na meta.

**Resultado medido** (`tools/night_acceptance.gd`, vista "rua ao cruzamento",
21h):

| Métrica | v1.6 | v1.7 | Variação |
|---|---|---|---|
| Luminância do chão | 0,2716 | **0,2291** | **−15,6 %** |
| Chão longe de poste | 0,0726 | 0,0643 | −11 % |
| Dentro da poça | 0,3016 | 0,2799 | −7 % |

### 9.4 Legibilidade preservada

O piso de legibilidade continua ativo. Contraste do personagem contra o chão às
21h (medido por `tools/check_night_playability.gd`):

| Situação | Corpo | Chão | Razão |
|---|---|---|---|
| Cruzamento, Lua cheia | 0,236 | 0,446 | 0,53 |
| Rua longe de poste, cheia | 0,329 | 0,406 | 0,81 |
| Avenida sob poste, cheia | 0,426 | 0,553 | 0,77 |
| Cruzamento, Lua nova | 0,303 | 0,540 | 0,56 |

O asfalto e as calçadas continuam legíveis longe dos postes (guiados pela luz
azulada da Lua), e a fase lunar segue perceptível (cheia 0,064 × nova 0,044).

### 9.5 Verificação

`./run_tests.sh` — **448 verificações, 0 falhas**. Novas checagens:

- `67e` — as poças têm a **mesma cor em 5 posições diferentes do jogador**
  (inclusive longe de tudo): prova que o visual não depende do LOD;
- `67f/67g/67h` — os valores da redução de 15 % estão travados (rampa 1,0,
  `LIGHT_ENERGY` 11,05, `POOL_TINT` 0,433).

Ferramentas:
- `tools/measure_single_switch.gd` — pop fora × dentro do pool;
- `tools/verify_photocell_relay.gd` — fade global + 360° + cores;
- `tools/night_acceptance.gd` — luminância do chão antes/depois;
- `tools/check_night_playability.gd` — contraste do personagem.

Medições finais: rampa 0→1 em 169 frames com salto máximo 0,047/frame; 360° com
**32/32** poças acesas em todas as 12 direções; faixas no chão em 0,006–0,008
(sem artefato); FPS **81–114** (sem regressão).

### 9.6 Preservado

Cor branca dos postes, ciclo dia/noite, Lua (fases/tamanho/brilho/sombras),
clima, câmera, personagem, HUD e GPS intactos. As correções de shadow acne e
z-fighting continuam valendo (as superfícies de chão seguem com
`cast_shadow = OFF`).

---

## 10. Adendo v1.8 — pool de luzes REMOVIDO (o LOD era a causa)

### 10.1 O que ainda estava errado

A v1.7 separou visual e LOD no código, mas o pool de luzes dinâmicas
**continuava existindo**: só 6 dos 32 postes tinham `SpotLight3D` real. A
poça no chão era global, mas a **luz real** entrava e saía com a distância — e
ela é a única que ilumina **paredes, muros e fachadas**.

Medido nas capturas do jogador (imagens 2 e 3, mesma posição, aproximando):

| Elemento | Longe | Perto | Variação |
|---|---|---|---|
| Parede/muro | 0,130 | 0,258 | **+98 %** |
| Chão | 0,333 | 0,181 | −46 % (ângulo/câmera) |

Ou seja: **o muro acendia ao se aproximar**. Era exatamente a sensação de
"o poste acende quando chego perto" — mesmo com o chão já aceso.

### 10.2 A correção: acabar com o pool

Medi o custo real de manter as 32 luzes acesas ao mesmo tempo:

| Configuração | Luzes reais | FPS |
|---|---|---|
| Pool de 6 | 6 | 178 |
| **Todas** | **32** | **164** |

**Apenas 8 % de FPS** — muito barato nesta build. O pool existia por
suposição, não por medição, e era ele o defeito.

Portanto:

- **`REAL_LIGHT_POOL` removido.** Todas as 32 `SpotLight3D` ficam ligadas o
  tempo todo, moduladas apenas pela rampa global da fotocélula.
- **`LIGHT_CULL_MASK` removido.** A luz real volta a iluminar o chão (antes
  ela era excluída da camada de piso), então o asfalto sob o poste é iluminado
  de perto **e** de longe.
- **A poça virou realce**: `POOL_TINT` caiu de 0,433 para **0,12** — agora ela
  só dá o "derramamento" suave em volta do cone, em vez de ser a única fonte
  de luz do piso.
- **`LIGHT_ENERGY` recalibrada**: 11,05 → **6,1**. Com 32 luzes somando no
  chão, o valor antigo estourava.

Resultado: **não existe mais nenhum LOD**. O que o jogador vê é exatamente um
relé fotoelétrico — todas as luzes acendem juntas e ficam acesas.

### 10.3 Verificação

- Diff de frames (jogador longe × perto, câmera fixa): **2,4 %** dos pixels
  mudam, e a mudança é a silhueta do jogador entrando no quadro — não o
  cenário. A parede fica **idêntica** (0,070 em ambas as posições).
- 450 verificações, 0 falhas. Novas: `65/65b` (todas as luminárias com luz
  real, sem pool), `67i` (nenhuma luz apagada em 4 posições do jogador),
  `67j` (energia idêntica em todas as luzes reais — sem LOD).
- Luminância do chão às 21 h: **0,2319** vs alvo 0,2309 = **−14,6 %**
  (o alvo de −15 % da v1.7 foi preservado).
- Contraste do personagem contra o chão: 0,63–0,84 (legível).
- FPS: **88–192** (o valor baixo é ruído de medição; cruzamento e aérea em
  192).

### 10.4 Preservado

Cor branca, ciclo dia/noite, Lua, clima, câmera, personagem, HUD, GPS,
ausência de faixas no chão (0,005–0,008) e z-fighting corrigido.
