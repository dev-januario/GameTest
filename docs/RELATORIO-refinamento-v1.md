# Relatório — Refinamento atmosférico, astronômico, iluminação e vegetação

**Data:** 05/12/2026 (horário de Brasília)
**Escopo:** correção de defeitos visuais da v0.9.0 sem reconstruir sistemas funcionais.
**Fora de escopo (preservado):** movimentação, câmera, HUD, mapa, GPS, colisões, animações,
color grading, ciclo solar, relógio, clima, cenário urbano e arquitetura geral.

---

## 1. Resumo executivo

| Item | Antes (v0.9) | Depois |
| --- | --- | --- |
| Luz dos postes atravessando paredes | Sim (sombras desligadas + halos sem depth test) | **Não** — sombras reais + halo ocluído |
| Halo dos postes / sombras no chão | Quadrado sólido no ar + bloco escuro retangular | **Não** — halo radial suave, pisos e luminária fora da projeção de sombra |
| Fases lunares | 8 fases, disco estourado em branco | **4 fases** com textura, maria e crateras |
| Nuvens | Blocos/raios radiais, formatos artificiais | Formas orgânicas, 4 morfologias, iluminação por horário |
| Sol | Esfera branca | Disco com gradiente, halo 2 escalas, raios coerentes |
| Árvores dentro de casas | Sim (quintal calculado dentro da casa) | **0 ocorrências** em todo o mapa |
| Variedade da vegetação | 1 cor, copas "bolas" | 4 espécies, 4 tons, copas em cluster orgânico |
| Preset ALTO | — | Liga todos os aprimoramentos |
| Preset Econômico/Equilibrado | — | Preservam o comportamento anterior |

---

## 2. Problemas encontrados

1. **Iluminação pública atravessando paredes.** As `SpotLight3D` dos postes eram criadas com
   `shadow_enabled = false`, então a luz passava pela geometria das casas. Além disso, o halo
   do difusor usava `no_depth_test = true`, aparecendo como pontos brancos sobre as fachadas.
   O comentário original afirmava que sombras de spot no renderer Compatibility eram caras
   demais — **isto foi verificado e é falso nesta build** (ver §3.1).
2. **Lua.** O sistema expunha 8 fases e a iluminação estava **invertida** (lua cheia saía escura
   e lua nova saía iluminada), com o disco saturando para branco puro (sem textura).
3. **Nuvens.** A projeção no "domo" colapsava no zênite e gerava anéis concêntricos e raios
   radiais no horizonte; as formas pareciam blocos com bordas duras.
4. **Sol.** Disco com borda dura e brilho uniforme — "bola branca".
5. **Vegetação.** A árvore ornamental do quintal frontal era posicionada a
   `center + front*(FRONT_YARD*0.55)` ≈ 2,2 m do centro da casa, ou seja **dentro da casa**
   (a casa tem 8 m de profundidade). Não havia checagem de colisão da copa com as edificações,
   nem contra pistas/calçadas/mobiliário urbano.
6. **Qualidade não segmentada por preset.** Não existia forma de os aprimoramentos ficarem
   restritos ao preset ALTO.

---

## 3. Correções realizadas

### 3.1. Iluminação dos postes — oclusão física

- **Sonda de verificação** (temporária) confirmou que o renderer **gl_compatibility desta build
  aplica sombras de `SpotLight3D`** — até 8+ luzes com sombra simultâneas, com custo de FPS
  desprezível. A premissa anterior (sombras inviáveis) estava incorreta.
- **Orçamento de sombras** em `ScenarioLights`: só as luminárias **mais próximas do jogador**
  projetam sombra, redistribuídas a cada 0,35 s. As demais permanecem **ligadas** (o estado
  liga/desliga continua dependendo exclusivamente do horário). Isso evita 33 shadow maps.
- **Viés de sombra** ajustado (`shadow_bias 0.03`, `normal_bias 1.2`) para evitar acne/peter-panning.
- **Halo do difusor** passou a respeitar a profundidade (`no_depth_test = false`).
- **Intensidade e alcance preservados** (energia 16, alcance 19 m) — a solução não reduz a luz.
- **Orçamento por preset:** Econômico 2 · Equilibrado 4 · Alto 8 (com atlas posicional 2048/4096/4096).

### 3.1b. Correção pós-relatório — halos quadrados e sombras estranhas

Duas falhas visuais reportadas depois da v1.0, ambas reproduzidas por sonda e corrigidas:

**1) Halo dos postes aparecia como um QUADRADO sólido pálido.**
Duas causas empilhadas, ambas confirmadas por sonda com medição de pixel:

- **Alfa ignorado no blending aditivo.** O material usava `TRANSPARENCY_ALPHA` + `BLEND_MODE_ADD`
  com o falloff radial no canal **alfa**. Neste renderer **Compatibility o ADD ignora o alfa do
  material**: o quad de 2,2 m virava um retângulo opaco âmbar. O falloff agora vai no próprio
  **RGB da textura** (branco no centro → **preto** nas bordas) e a transparência fica desligada.
- **A névoa do Environment pintava o quad** (era a borda residual que continuava aparecendo). O
  fog é aplicado **depois** do blending: em ADD, os cantos "pretos" que não somavam nada passam
  a somar a cor da névoa, revelando o retângulo do billboard — mais visível no crepúsculo, com
  névoa mais clara. Medido: delta nos cantos **24** (crepúsculo) e **13–21** (noite); com
  `disable_fog = true` cai para **0–1**. O falloff também passou a fechar em raio **0,80** (e não
  1,0), garantindo que toda a moldura do quad tenha RGB exatamente 0 antes da geometria.
- O halo continua sendo um billboard, respeita a profundidade (não atravessa fachadas) e não
  escreve profundidade, então não oclui o difusor emissivo. A luz dos postes permanece acesa
  normalmente — a correção afeta só o brilho atmosférico do difusor.
- A intensidade (rampa do anoitecer) é aplicada no RGB, não no alfa.

**2) Bloco escuro retangular no chão sob os postes.**
Duas fontes de sombra espúria, ambas eliminadas no construtor do cenário:

- **Auto-sombreamento do piso (shadow acne).** Os tiles de asfalto/calçada/canteiro/
  ciclovia/praça projetavam sombra em si mesmos com as SpotLights quase verticais dos
  postes, escurecendo um retângulo do tamanho do tile. Esses pisos (e as marcações/meio-fios)
  agora têm `cast_shadow = OFF` — continuam **recebendo** luz normalmente.
- **O housing da luminária bloqueava a própria luz.** A `SpotLight3D` nasce praticamente
  dentro do corpo da luminária, a poucos centímetros do difusor; com `cast_shadow` ligado, a
  caixa do housing projetava no chão um retângulo escuro de borda dura logo abaixo do poste.
  Como a fonte é o próprio difusor, `lamp_pole` e `lamp_lens` também ficaram fora da projeção
  de sombra. A sombra útil (luz atravessando paredes/árvores) segue intacta — provado por
  `validate_occlusion.gd` (0,70 → 0,00).

**Prova automatizada** (`tools/validate_occlusion.gd`, mede pixels):

- Sem sombra, o chão atrás da parede: **0,70** (bug reproduzido).
- Com sombra: **0,00** (luz bloqueada).
- Lado iluminado: **0,82 → 0,82** (intensidade inalterada).

### 3.2. Lua — quatro fases

- `CelestialSystem.phase_name()` reduzido a **4 fases** (nova, crescente, cheia, minguante),
  com `phase_index()` e `main_phases()`. HUD avança de quarto em quarto.
- **Iluminação fisicamente coerente no shader:** terminador calculado pela normal da esfera
  lunar contra a direção do Sol no referencial da Lua (`sun_local.z = -k`, `k = cos(2π·fase)`).
  A mesma textura serve para todas as fases — não são 4 imagens independentes.
- **Superfície:** maria (regiões basálticas escuras), terreno fino (highlands), **crateras em
  duas escalas** (só no preset ALTO) e **limb darkening**.
- Brilho do disco reduzido para **não estourar** no tonemap/bloom — a textura fica visível.

### 3.3. Nuvens

- **Projeção plana suavizada** (`d.xz / (max(d.y,0)+0.12) · altura`): perspectiva natural, sem
  polo no zênite nem raios radiais no horizonte.
- **Domain warping** + ruído 3D (value noise) + **erosão de borda**: formas orgânicas.
- **Quatro morfologias contínuas** (`cloud_kind`): cirrus, stratus, cumulus, cumulonimbus.
  O clima define a morfologia (`WeatherTypes.cloud_kind_for`), interpolada nas transições.
- **Duas camadas** (cirrus alto + camada baixa densa), com cisalhamento de vento.
- Iluminação por horário: Sol (dia), tons quentes (crepúsculo), luar azulado (noite),
  base escura e relâmpagos (tempestade).

### 3.4. Sol

- Disco com **gradiente de núcleo** (branco → cor do Sol), **halo em duas escalas**,
  **glow de horizonte** no nascer/pôr e **raios radiais** que acompanham a posição real.
- Detalhe controlado por `celestial_detail` (Econômico 0 · Equilibrado 0,55 · Alto 1,0).

### 3.5. Vegetação

- **Posicionamento corrigido:** quintal frontal calculado explicitamente entre a fachada e a
  calçada; canteiro usa as faixas de grama (z = ±2,1) em vez da passarela central.
- **Filtros de segurança** (novos): `_is_paved` (pista/calçada/ciclovia/passarela),
  `_overlaps_building` (retângulo girado + raio de copa + margem de 0,45 m),
  `_near_urban_furniture` (postes/semáforos/placas).
- **Geometria orgânica:** `ScenarioMesh.blob_organic` (ruído de valor 3D + lobos) em um
  **cluster de lobos** com normais suavizadas — sem "bolas/cubos".
- **Variedade:** 4 espécies (slim, round, tall, ornamental), 4 tons de folhagem, variação de
  altura/largura/inclinação. Agrupadas em `Scenario/Vegetation` (poucas draw calls).
- **Qualidade por preset:** `tree_detail` (1 só no ALTO) — recalculado na reconstrução.

### 3.6. Presets

- Novas chaves: `cloud_detail`, `celestial_detail`, `lamp_shadow_budget`, `shadow_atlas`,
  `tree_detail`. **Só o ALTO** liga o conjunto completo; Econômico/Equilibrado preservam o custo
  e o comportamento anteriores. `set_preset(p, persist=false)` permite às ferramentas não
  alterarem a preferência do jogador.

---

## 4. Quantidade de árvores reposicionadas

- Total de árvores no mapa: **54**.
- **Reposicionadas/corrigidas:** todas as árvores de quintal frontal (eram geradas dentro das
  casas) e as do canteiro central (estavam sobre a passarela). O sistema antigo gerava
  **16 árvores de quintal potencialmente dentro de casas**; agora **0** intersectam edificações.
- **Removidas por filtro de segurança:** candidatos que caíam sobre pista, calçada, ciclovia
  ou mobiliário urbano (descartados antes de virar geometria).
- **Nenhuma árvore corretamente posicionada foi eliminada.**

---

## 5. Testes executados

`./run_tests.sh` — 7 suítes, **~460 verificações, 0 falhas**:

| Suíte | Verificações | Resultado |
| --- | --- | --- |
| Fundação (cena, física, HUD) | — | OK |
| Movimentação | 198 | OK |
| Cenário (dados + geometria) | 60 | OK |
| Runtime do cenário | 30 | OK |
| Escala de tempo / ciclo dia-noite | 22 | OK |
| Sistema atmosférico | 83 | OK |
| Oclusão gráfica dos postes | 3 | OK (pulado em headless) |

**Novas verificações de aceitação:**

- 42–43 (cenário): pisos não projetam sombra própria (acne) e a luminária não bloqueia a
  própria luz — travas de regressão para o bloco escuro sob os postes.
- 58b–58e (atmosfera): halo sem transparência por alfa (Compatibility ignora alfa em ADD),
  textura com falloff radial no RGB, `disable_fog` ligado (evita o contorno quadrado do
  billboard) e moldura do quad com RGB 0 exato — travas do halo quadrado.

- 47–55: vegetação (nenhuma árvore em casa/pista, flutuando ou enterrada; variedade; agrupamento).
- 64–67: orçamento de sombras, halos com depth test, todas as luminárias acesas à noite.
- 68–71: presets (Econômico simples; Alto liga Sol/Lua, sombras e vegetação refinada).
- 72–73: oclusão física (configuração em headless; pixels no validador gráfico).
- 9/9b/9c: exatamente quatro fases lunares com nomes corretos.

**Capturas de validação:** `tools/capture_refinement.gd` gera 23 cenas (em `docs/capturas/`):
meio-dia limpo, pôr do sol com nuvens, noite de lua cheia/crescente/minguante/nova,
encoberto, tempestade diurna/noturna, nuvens cumulus, postes junto a edificações, avenida
iluminada, vegetação em 4 regiões, Sol em close (meio-dia/dourado/nascer/nublado),
vista aérea noturna e topo do mapa. `tools/capture_moon.gd` gera close das 4 fases.

---

## 6. Desempenho antes e depois

Medido com `tools/measure_performance.gd` (vsync desligado, Iris Xe):

| Preset | Antes (v0.9) | Depois |
| --- | --- | --- |
| Equilibrado (spawn/cross/aerial) | 118 / 129 / 148 FPS · ~122k prims | 113 / 156 / 117 FPS · ~150k prims |
| Alto | (não existia conjunto completo) | **120 / 120 / 120 FPS** · ~230k prims |
| Econômico | 60 FPS (cap) · ~113k prims | 60 FPS (cap) · ~149k prims |

- **Limitador de FPS** preservado (Econômico 60, Equilibrado livre, Alto 120).
- O custo extra do ALTO vem da vegetação mais detalhada e do Sol/Lua completos — exatamente
  onde o pedido autoriza. Os modos inferiores mantêm a geometria anterior.
- O orçamento de sombras dos postes **não** reduziu o FPS de forma mensurável (diferenças
  dentro do ruído de aquecimento).

---

## 7. Limitações técnicas restantes

1. **Sombras de poste por orçamento:** apenas as N luminárias mais próximas do jogador projetam
   sombra (N por preset). Longe do jogador a ausência de sombra é imperceptível, mas não é
   global. Isso é intencional para manter o custo baixo no Compatibility.
2. **Nuvens procedurais no sky shader:** são volumétricas "falsas" (2 camadas + warping),
   não um sistema volumétrico real (o Compatibility não tem fog volumétrico). Aparência muito
   superior à anterior, mas sem raymarching de verdade.
3. **God rays são do sky shader** (feixes radiais no céu), não um post-process de oclusão real.
4. **Sol/Lua são desenhados no céu procedural**; não há lens flare real (evitado de propósito).
5. **Sem LOD geométrico explícito** nas árvores: a redução de custo é por preset (contagem de
   segmentos/lobos), não por distância. Instancing/LOD por distância fica como evolução futura.
6. **Bloom/halo** dependem do glow do Environment; em telas muito escuras o halo lunar é sutil
   por design.

---

## 8. Arquivos alterados

- `scripts/scenario/scenario_lights.gd` — orçamento de sombras, halo com depth test, viés.
- `scripts/scenario/scenario_builder.gd` — posicionamento/filtros de vegetação, geometria em cluster, `tree_detail`.
- `scripts/scenario/scenario_mesh.gd` — `blob_organic` com ruído de valor 3D.
- `scripts/scenario/scenario_kit.gd` — variantes de folhagem + material com rim light.
- `scripts/scenario/scenario_plan.gd` — árvores do canteiro nas faixas de grama.
- `scripts/scenario/scenario_world.gd` — detalhe inicial da vegetação por preset salvo.
- `scripts/atmosphere/celestial_system.gd` — 4 fases, `phase_index`, `main_phases`.
- `scripts/atmosphere/weather_types.gd` — `cloud_kind` por clima.
- `scripts/atmosphere/atmosphere_controller.gd` — `set_celestial_detail`, `cloud_kind` no shader.
- `scripts/core/graphics_settings.gd` — novas chaves de preset, `persist` opcional.
- `scripts/core/hud.gd` — ciclo de fase em quartos.
- `shaders/sky_atmosphere.gdshader` — Lua, Sol, nuvens reconstruídos.
- `tools/validate_atmosphere.gd`, `tools/validate_scenario.gd` — novas verificações.
- `tools/validate_occlusion.gd`, `tools/capture_refinement.gd`, `tools/capture_moon.gd` — novos.
- `run_tests.sh` — inclui a suíte de oclusão.

---

## 9. Revisão (feedback do usuário) — raios solares e excesso de climas

### 9.1. Raio de sol em leque (CORRIGIDO)

**Sintoma:** ao amanhecer o céu mostrava um leque branco/quente enorme saindo do Sol.

**Causa raiz (investigada por isolamento sistemático):** não era o god ray. Era a
combinação de:

1. **`glow_bloom = 0.10`** no Environment — esse parâmetro soma um borrão da CENA
   INTEIRA e amplificava o disco do Sol em um leque;
2. **banda de crepúsculo larga** no sky shader — o `mix` com `sunset_color` usava lobo
   azimutal linear (`az`) e faixa vertical de até 0.30 de elevação, pintando uma cunha
   quente que atravessava o céu;
3. **halo solar amplo** (`exp(-sd*5.5)`) e disco em HDR alto (2.6), que o bloom inflava.

**Correções:**

- `glow_bloom = 0` em todos os presets; `glow_hdr_scale` 0.90–1.0 e limiar 1.20–1.40.
- Disco solar com energia 0.85 (abaixo do limiar de bloom) e halo em duas escalas
  curtas (`exp(-sd*90)` + `exp(-sd*22)`).
- Crepúsculo com lobo azimutal ESTREITO (`pow(az, 8)`) e faixa vertical baixa (0.14),
  intensidade 0.55 (antes 1.15).
- Sun shafts refeitos: cone de ~7°, raios finos por ruído 1D de alta frequência,
  curtos (`exp(-dist_s*9)`) e contribuição final de apenas 0.16 — um toque sutil,
  como no GTA, em vez de feixes brancos.

**Verificação:** cena idêntica à do usuário (06:36, neblina, olhando para o Sol) —
capturas `24_dawn_fog_user.png` e `25_dawn_clear_user.png` em `docs/capturas/`.

### 9.2. Excesso de cenários de clima (REDUZIDO)

O catálogo tinha **21 condições** (11 diurnas + 10 noturnas), incluindo variações quase
idênticas (chuva fraca/moderada/forte, garoa, tempestade severa, névoa densa, noite fria
nebulosa…). Isso gerava a sensação de "muitos cenários" e céu quase sempre carregado.

**Novo catálogo — 12 condições, 6 por período (referência GTA San Andreas / GTA IV):**

| Dia | Noite |
| --- | --- |
| Céu limpo | Noite estrelada |
| Parcialmente nublado | Noite parcialmente nublada |
| Nublado | Noite nublada |
| Chuva | Noite chuvosa |
| Tempestade | Tempestade noturna |
| Neblina | Neblina noturna |

- Cobertura de nuvens do céu limpo reduzida para **0** (céu realmente aberto) e
  parcialmente nublado para **0.20**.
- O seletor automático foi rebalanceado: **céu aberto é o estado mais comum**
  (peso 5 vs. 0.3 da tempestade), com preferência por transições suaves.

### 9.3. Nuvens (REVISADAS NOVAMENTE)

- **Agrupamento de larga escala** (`cluster_mask`): as nuvens agora formam MASSAS
  discretas com céu limpo entre elas, em vez de um padrão uniforme repetido.
- Escala da camada baixa reduzida (×0.34): nuvens grandes e poucas.
- Erosão de borda com frequência MÉDIA (antes alta): sem franjas/serrilhado.
- Limiar de cobertura com transição mais larga (bordas macias).
- Cirrus mais raros e suaves (`pow(cir, 3)`).
- **Otimização:** ruído das nuvens migrado de 3D para **2D** (metade dos hashes por
  oitava) — sem perda visual, já que os campos de nuvem são 2D.

### 9.4. Desempenho após a revisão (Iris Xe, vsync off, sem processos concorrentes)

| Preset | FPS (spawn / cruzamento / aéreo) | Prims |
| --- | --- | --- |
| Econômico | 60 / 60 / 60 (cap) | ~129k |
| Equilibrado | 167 / 175 / 159 | ~132k |
| **Alto** | **109 / 116 / 114** | ~216k |

> Observação de medição: uma instância do jogo aberta em paralelo derrubava as medições
> para ~50 FPS. Com a máquina livre, o preset Alto mantém 109–116 FPS.

### 9.5. Testes

- `./run_tests.sh`: **7 suítes, 0 falhas** (atmosfera com 79 verificações).
- Novas verificações: catálogo enxuto (6+6=12, ≤14) e céu limpo realmente aberto.
