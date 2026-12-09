# RELATÓRIO — Evolução Gráfica v2 (Forward+ · Preset ULTRA)

Data: 09/12/2026 · Godot 4.7.2 · **Forward+ (Vulkan)** · GPU de teste: Intel Iris Xe
Projeto: **MyGameMyLife** — bairro experimental de 100 × 100 m (GTA San Andreas evoluído)

---

## 1. Auditoria inicial (o que foi identificado)

| Área | Estado ANTES |
| --- | --- |
| Renderer | `gl_compatibility` (OpenGL). Sem SSR, SDFGI/VoxelGI, volumetric fog, decals, TAA. SSAO disponível mas **desligado**. |
| Terreno | **100 % plano** (`d.terrain = null`, `ground_y` só 0/0,15 m). |
| Fachadas | **Quads planos**; janelas/portas **pintadas por shader**. Sem relevo geométrico (só porta, garagem, 1 sacada, dossel). |
| PBR | Só **albedo triplanar + roughness/metallic escalares**. **Zero normal/roughness/AO maps**. |
| Reflexos | **Nenhum** (sem SSR, ReflectionProbe ou cubemap). Molhagem só escurecia (−28 %) + roughness×0.45; **não refletia**. |
| Otimização | Sem LOD/MultiMesh/occlusion. Chão dividido em ~200 tiles **só** para driblar o limite de 8 luzes/objeto do Compatibility (252 nós de desenho). |
| Qualidade | Menu de qualidade com 3 presets (G/`graphics_cycle`), estado persistido. |

Bugs/latências encontrados na auditoria (aproveitados nesta versão):

- `_commit_vegetation()` recriava o nó `Vegetation` sem remover o antigo do mesmo frame → o nó virava `Vegetation2` e quebrava o caminho `Scenario/Vegetation` (mascarado antes porque o detalhe inicial era 0).
- Textura de asfalto com manchas de amplitude 0.42 em freq. 6 liam como "remendos".

---

## 2. O que foi efetivamente alterado

### Fase 1 — Fundação: Forward+ e preset ULTRA travado

- `project.godot`: `rendering_method = forward_plus` (fallback mobile continua `gl_compatibility`).
- `graphics_settings.gd`: novo `Preset.ULTRA`; o jogo **sempre** roda em ULTRA (`_load()` força ULTRA e regrava; `cycle_preset()` virou no-op). Presets inferiores ficam só para ferramentas/testes.
- Removida a ação `graphics_cycle` (tecla **G**) e o handler no HUD: **não há mais troca de qualidade**.
- `_initial_tree_detail()` sempre 1 (vegetação refinada).

### Fase 2 — PBR (materiais)

- `texture_factory.gd`: **normal maps procedurais** derivadas da própria altura (Sobel com pré-suavização 3×3, leitura em bytes crus — rápido). Suavização do asfalto (amplitude 0.42→0.16, freq. 6→11) elimina os "remendos".
- `scenario_kit.gd`: `_tex()` aceita `normal_key`; asfalto, calçada, concreto, meio-fio, muro, telha, madeira, metal, poste, tronco e grama recebem **normal map real**.
- `facade.gdshader`: micro-relevo por ruído (estuco/concreto) + relevo nas juntas/peitoril; normal perturbada por pixel.

### Fase 3 — Iluminação e reflexos

- `graphics_settings.gd::apply()` agora liga **SSAO**, **SSR** e **volumetric fog** a partir do preset (ULTRA liga os três).
- `atmosphere_controller.gd::_apply_wetness`: molhagem agora baixa mais a rugosidade (×0.32) e sobe o metal (0.30) — com SSR, o asfalto **reflete os postes e o céu** na chuva.

### Fase 4 — Relevo REAL com colisão

- Novo `scripts/scenario/scenario_terrain.gd` (`class_name ScenarioTerrain`): campo de altura com colinas suaves (**≤ 2,8 m**) nas 4 praças verdes. Núcleo urbano permanece **plano** (ruas/casas/spawn inalterados).
- `scenario_builder.gd`: `_build_terrain()` gera malha de grama + **colisão trimesh** (`ConcavePolygonShape3D`) por praça; árvores de praça assentam na altura do relevo.
- **Bug corrigido:** winding do trimesh invertido fazia o jogador **afundar** (1,18 m em vez de 1,61 m). Corrigido + `backface_collision` + teste de regressão.

### Fase 5 + 8 — Geometria agressiva de fachadas (todos os 20 lotes)

- `_build_house`: soco/rodapé saliente, **cornija** em todo o perímetro, **faixas de pavimento** (2 andares), **pilastras de canto**, batente/moldura de porta e de garagem, **calha vertical**, **sacada com guarda-corpo de metal** (travessas + 9 montantes + laterais).
- `_build_small_building`: cornija, faixas entre os 3 pavimentos, pilastras, dossel com **montantes de metal**, vitrine emoldurada.
- Janelas continuam no shader (grade world-space contínua); a profundidade vem de elementos estruturais para **não desalinhar** a grade.

### Fase 7 — Otimização

- `MERGE_GROUND_TILES = true`: como o Forward+ é **clustered** (sem limite de 8 luzes/objeto), os ~200 tiles de chão foram fundidos. **Nós de desenho: 252 → 51. Draw calls: ~380 → ~240.**

---

## 3. Sistemas preservados

Movimentação, corrida/caminhada, animações, câmera 3ª pessoa, escadas/step-up (testado em encostas: máx 21,5° < 46°), HUD, mapa, GPS, ciclo dia/noite, clima, fases da Lua, céu/Sol/nuvens (shader do céu **não** foi tocado), iluminação noturna (32 luzes reais + poças) e a lógica de fotocélula. Núcleo urbano plano ⇒ spawn, colisões de rua/casa e GPS inalterados.

---

## 4. Desempenho (Iris Xe, vsync OFF)

| Cenário | ANTES (Compatibility, Balanced) | DEPOIS (Forward+ Ultra) |
| --- | --- | --- |
| spawn | 138,5 FPS · 392 draws · 113k prims | **96,7 FPS** · 240 draws · 213k prims |
| cruzamento | 166,9 FPS · 371 draws · 112k prims | **96,0 FPS** · 235 draws · 213k prims |
| aérea | 153,0 FPS · 432 draws · 85k prims | **85,2 FPS** · 242 draws · 158k prims |

- **Forward+ Ultra inicial (sem fusão de tiles):** 88–96 FPS; aérea caía a ~68 FPS.
- **Após fusão de tiles:** aérea subiu para **85 FPS** (draw calls −37 %).
- Custo isolado dos efeitos (mesma cena, on×off): **mean 4,26 / p99 32 / 15,6 % dos pixels** — muito acima do piso de ruído (mean 0,76 / p99 3). SSAO/SSR/volumetric são reais e perceptíveis.
- Céu (ms/frame): Econ 4,06 · Bal 5,39 · Alto 6,70.

---

## 5. Validação

- **7 suítes, 547 verificações, 0 falhas** (`docs/baseline/godot-tests-baseline.txt`).
- Novos testes: 56–66 (relevo: vias planas, colinas nos blocos, encostas < 46°, malhas, colisão trimesh, plataformas das casas, occlusion culling, oclusores, setores, LOD por distância).
- A/B visual: `tools/diff_captures.py` (novo). Capturas em `docs/capturas/v2-ultra/` (23 cenas).

---

## 5b. Correção: grama aparecendo sob o cimento da calçada (v2.2)

**Sintoma (reportado com imagem):** uma faixa verde de grama aparecia "embaixo" do
concreto da calçada, na junta entre a calçada e o quintal.

**Causa:** o relevo dos blocos descia para `y = 0` na borda do bloco (com uma
"saia" de −0,08 m) e o chão de grama global fica em −0,10 m, enquanto o topo da
calçada está em `CURB_H = 0,15 m`. Resultado: um degrau de 15 cm com o gramado
15 cm **abaixo** do cimento — lido como grama "sob" a calçada.

**Correção (`scenario_terrain.gd`):** a borda do bloco agora encontra a calçada
na **mesma cota do topo dela** (`CURB_H`), e sobe suavemente para dentro
(`_block_height = CURB_H + _hill()·edge`). O gramado do quintal fica **flush**
com o cimento; o vão vertical é fechado pela face lateral da própria laje
(`_slab`), não por um buraco no terreno. A amplitude das colinas passou a ser
`MAX_HEIGHT − CURB_H`.

**Verificação:** raycast transversal mostra `x=6..8 → 0,15` (calçada) e
`x=8 → 0,15` (borda do bloco) subindo para `0,20 → 0,47` adiante; o mesmo na
avenida. Captura em 3ª pessoa confirma a ausência da faixa verde. 7 suítes verdes.

---

## 6. Pendências resolvidas (v2.1)

As três pendências da v2.0 foram **implementadas e validadas**:

### 6.1 Occlusion culling (agora ATIVO)

- `project.godot`: `rendering/occlusion_culling/use_occlusion_culling = true`.
- Cada casa/edifício gera um `OccluderInstance3D` com `BoxOccluder3D` do tamanho
  do corpo do prédio (20 oclusores), sem depender de *bake* no editor.
- Testes 63/64. Medição interleaved (mesma cena, liga/desliga): o culling é
  **neutro-a-positivo** em rua e aérea; o custo de testar oclusão é baixo para
  20 caixas.

### 6.2 LOD por distância (agora ATIVO)

- `visibility_range_end = 150 m` (com fade) nos objetos pequenos (placas,
  marcações) — margem de segurança para a expansão da cidade. Teste 66.
- **Setores**: as malhas pesadas (fachadas, telhados, molduras) são divididas
  nos **4 quadrantes** (`Scenario/Sectors/Q0..Q3`), dando frustum + occlusion
  culling por setor e a "organização em setores" pedida. Teste 65.

### 6.3 Relevo em ruas/casas (agora com relevo real no mapa todo)

- `ScenarioTerrain` reescrito como **"graded terrain"**: as vias/calçadas/
  canteiro/praças são o piso graduado (planas em y=0), os **quadrantes recebem
  colinas suaves** (≤ 1,8 m, encostas ≤ ~32°, caminháveis) e **cada casa assenta
  numa plataforma plana (pad)** na altura local, com fundação que desce até y=0.
  As rampas de garagem acompanham o declive. Testes 56–62.
- Movimentação validada subindo de uma rua para o bloco (y 0,32 → 0,91 m);
  spawn e colisões de rua/casa inalterados. Nada flutua (testes 48–51).

### Ajustes de desempenho desta rodada

- Terreno não projeta auto-sombra (`cast_shadow = OFF`): as colinas são suaves e
  o auto-sombreamento é imperceptível, mas projetar o mapa inteiro custava ~2 ms.
- Setorização restrita às malhas pesadas (evita multiplicar draw calls das peças
  pequenas). Draw calls ~250, nós ~86.
- `measure_performance.gd` passou a reportar **mediana e p10** (robusto a picos
  de carga externa da máquina). Medições absolutas na Iris Xe variam muito com
  Chrome/VS Code em execução; a conclusão qualitativa (60+ FPS em jogo, custo
  baixo das três features) foi confirmada por A/B interleaved no mesmo processo.

---

## 7. Problemas que ainda podem ser resolvidos

- Reflexões usam SSR (sem cubemap dedicado); em ângulos que saem da tela o reflexo desaparece (limitação do SSR, não bug).
- `celestial_detail`, `lamp_shadow_budget` e `shadow_distance` do preset continuam inertes (legado do código do céu/atmosfera); não afetam o ULTRA.
- O relevo é intencionalmente suave (cidade "GTA SA evoluída", não terreno montanhoso). Aumentar a amplitude exigiria revisar o `step_climber`/câmera.
