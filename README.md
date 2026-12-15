# MyGameMyLife — v2.0 · Evolução Gráfica (Forward+ · Preset ULTRA)

Protótipo de mundo aberto 3D, single-player, câmera em terceira pessoa.
**Godot 4.x + GDScript + renderer Forward+ (Vulkan)** — fallback mobile em Compatibility.

> **Escopo atual: v2.0 — Evolução gráfica.** O renderer passou de
> `gl_compatibility` para **Forward+**, liberando **SSAO, SSR e névoa
> volumétrica** reais. Os materiais ganharam **normal maps** procedurais
> (PBR), as superfícies molhadas passam a **refletir** postes e céu, as
> **fachadas** ganharam profundidade geométrica real (soco, cornija, faixas de
> pavimento, pilastras, batentes, calhas e sacadas com guarda-corpo) e as
> praças verdes ganharam **relevo real com colisão** (colinas caminháveis).
> A qualidade é **fixa no preset ULTRA** — não há menu/atalho de troca.
> O chão deixou de ser fragmentado em tiles (Forward+ é clustered): **~51 nós
> de desenho / ~240 draw calls**.
>
> **Preservado integralmente:** movimentação, câmera, HUD, minimapa, mapa,
> GPS, ciclo dia/noite, clima, fases da Lua, céu/Sol/nuvens e a iluminação
> noturna (32 luzes reais + poças).
>
> Relatório completo: [`docs/RELATORIO-evolucao-grafica-v2.md`](docs/RELATORIO-evolucao-grafica-v2.md)
> · Capturas: [`docs/capturas/v2-ultra/`](docs/capturas/v2-ultra/)

---

## Requisitos

- **Godot 4.x** (testado com **4.7.2 stable**).
  - Neste ambiente: `~/.local/share/godot-bin/Godot_v4.7.2-stable_linux.x86_64`.
- Linux, Windows ou macOS. GPU com Vulkan (Forward+). Em GPU sem Vulkan, o
  fallback mobile roda em Compatibility (sem SSAO/SSR/névoa volumétrica).

## Como executar

```bash
./run_game.sh          # abre o jogo (bairro experimental — Main.tscn)
./run_arena.sh         # abre a ARENA DE TESTES de movimentação
./run_tests.sh         # roda TODOS os testes (7 suítes)
./run_game.sh -e       # abre o editor
./run_game.sh --shot   # gera screenshot em /tmp/mygame_shot.png
./run_game.sh --sky    # captura o céu em horários/climas (requer display)
./run_game.sh --ref    # capturas de validação v1.0 (céu, Sol, Lua, postes, vegetação)
./run_game.sh --moon   # close das quatro fases da Lua (requer display)
```

Os scripts procuram o Godot em `$GODOT`, no `PATH` ou no binário local.

### Comandos diretos de validação

```bash
godot --headless --path . --editor --quit                            # importa/valida
godot --headless --path . --script tools/validate_project.gd         # fundação
godot --headless --path . --script tools/validate_movement.gd        # movimentação (198 checagens)
godot --headless --path . --script tools/validate_scenario.gd        # cenário: dados + geometria (47)
godot --headless --path . --script tools/validate_scenario_runtime.gd # física do cenário (25)
godot --headless --path . --script tools/validate_time.gd            # escala de tempo (22)
godot --headless --path . --script tools/validate_atmosphere.gd      # céu, sol, lua, clima, postes (126)
godot --path .                                                       # roda o jogo
```

### Captura de telas de inspeção

```bash
godot --path . --script tools/capture_scenario.gd -- --out=/tmp/scn
# gera /tmp/scn_spawn.png, _cross.png, _avenue.png, _street.png, _top.png
```

---

## O cenário (v0.7.0)

Um bairro residencial compacto, todo em **1 unidade = 1 metro**, centrado na
origem, ocupando `x, z ∈ [-50, +50]`.

### Planta

- **Avenida principal** no eixo **X** (leste-oeste), 100 m de extensão.
- **Rua residencial** no eixo **Z** (norte-sul), 100 m de extensão total
  (pista de 92 m + duas praças de encerramento de 4 m), **sem saída**.
- **Cruzamento central** perpendicular (90°) em `(0,0)`.
- **Paredão de contenção** de concreto (4 m de altura) ao redor de todo o
  perímetro, **fora** dos 100 m jogáveis.

### Seção transversal da rua (12 m de pista + 2 calçadas de 2 m)

```
calçada │ estacionamento │ circulação │ circulação │ estacionamento │ calçada
 x[-8,-6]│   [-6,-3]      │  [-3,0]    │   [0,3]    │    [3,6]       │ [6,8]
```

- Linha **dupla amarela contínua** no centro, sem ultrapassagem.
- Linhas brancas delimitando as faixas de estacionamento e demarcação
  individual das vagas (paralelas).
- Linhas de retenção e **faixas de pedestres** antes do cruzamento.

### Seção transversal da avenida (6 faixas de 3 m + canteiro + ciclovias)

```
calçada │ estacion. │ circ. │ circ. │ ciclovia │ canteiro │ ciclovia │ circ. │ circ. │ estacion. │ calçada
 z 16.1 ← 13.6 ← 4.6 ← 3.0 → 0 → 3.0 → 4.6 → 13.6 → 16.1
```

- **Canteiro central elevado** (6 m) com gramado, árvores e **calçada central**
  para pedestres, interrompido no cruzamento com "nariz" arredondado.
- **Ciclovias vermelhas** (1,6 m) de cada lado do canteiro, ao longo de toda a
  avenida, com pavimentação claramente distinta do asfalto e da calçada.
- **Calçadas externas** de 2,5 m dos dois lados.

### Sinalização, semáforos e iluminação

- **4 semáforos** tricolores (vermelho/amarelo/verde) com mastro na esquina e
  braço sobre a pista, lentes voltadas ao condutor.
- **8 placas verticais** de referência brasileira: 2× **R-1 PARE** (só nas
  aproximações da rua), 2× orientação de via, 2× travessia de pedestres
  (A-32b) e 2× velocidade máxima (R-19).
- **32 postes** de iluminação padronizados: 20 nas calçadas (avenida e rua),
  **8 no canteiro central** e **4 nas esquinas do cruzamento**. Base
  tronco-cônica com plinto, mastro esbelto com anéis, **braço curvo tipo
  "cobra"** e luminária afilada com **difusor LED branco** (~5000 K). O braço
  aponta **sempre para a pista** (as esquinas apontam para o centro).
- **Acendimento GLOBAL — relé fotoelétrico** (`ScenarioLights`): o estado
  ligado/desligado é **UM só para a cidade inteira**, decidido pela **elevação
  do Sol** (`PHOTOCELL_SUN_ELEVATION`, ~3° acima do horizonte) e aplicado por
  uma rampa única (`SWITCH_DELAY_SECONDS = 3 s`). **Bulbo, halo e poça no chão
  acendem e apagam JUNTOS**, como um relé fotoelétrico real — nenhum poste
  acende porque o jogador chegou perto.
- **Sem LOD: todas as 32 luzes reais sempre acesas (v1.8)**: o pool de luzes
  dinâmicas foi **removido**. Medido nesta build, manter as 32 `SpotLight3D`
  acesas custa apenas **~8 % de FPS** (178 → 164), e o pool era justamente o
  que fazia as paredes/fachadas "acenderem" ao aproximar. Agora nenhuma luz
  entra ou sai por distância: o acendimento é 100 % global.
- **Iluminação BRANCA (LED ~5000 K)**: luz real, bulbo emissivo, halo e poça no
  chão usam o mesmo branco levemente frio `(0.93, 0.96, 1.00)`; a poça é um
  realce suave `(0.12, 0.12, 0.127)`. Energia da luz real 16 → 13 → **6,1**
  (recalibrada quando as 32 luzes passaram a somar no chão).
- **Noite 15% mais escura**: ambiente 0,42 → **0,357** (piso 0,30 → 0,255),
  Lua cheia 0,22 → **0,187**. Medido: chão de 0,2716 → **0,2319** (−14,6 %),
  mantendo o piso de legibilidade e a fase lunar perceptível.
- **Sombras dos postes DESLIGADAS por padrão** (`LAMP_SHADOWS_ENABLED =
  false`). Medido nesta build (Iris Xe, `gl_compatibility`): ligar
  `shadow_enabled` numa SpotLight de poste deixa o chão **1,5–1,6× mais
  claro** (luz "inventada") e, em ângulo rasante, o shadow map gera **faixas
  paralelas** no chão. A sombra não compensa — o luar é fraco e as poças já dão
  a leitura.
- **Noite de fato escura**: ambiente com fonte de **cor** e energia **0,42**
  (era 0,70), cor fria/azulada, e a **luz da Lua é proporcional à fase**
  (cheia ≈ 0,22 · crescente/minguante ≈ metade · nova ≈ 0). O **tamanho**
  aparente da Lua não influencia a luz. O color grade **não** eleva mais a
  exposição à noite (antes ia a ~1,24 e clareava tudo).
- **Sombra do Sol condicionada**: só projeta sombra com energia >= 0,08 **e**
  elevação >= ~20 graus, com distância curta à noite (60 m) e longa de dia
  (220 m) — evita faixas de shadow map em ângulo rasante.
- **Modo debug de iluminação (F2)**: liga/desliga uma fonte por vez (`1` Sol,
  `2` Lua, `3` ambiente, `4` postes, `5` sombra do Sol, `6` sombra dos postes,
  `7` névoa, `8` grade, `9` glow; `0` restaura) e mostra no painel F1 a
  elevação do Sol/Lua, a energia de cada luz, **o estado do relé fotoelétrico**
  (rampa e quantas luminárias estão acesas), **quais luzes projetam sombra** e
  a **luminância do chão longe dos postes**.

### Residências

- **20 lotes**: 16 casas (80%) + 4 pequenos edifícios residenciais (20%).
- Casas independentes estilo subúrbio norte-americano: **gramado frontal**,
  recuo de 4 m, **telhados de duas ou quatro águas**, cores de fachada
  variadas, portas, garagens e caminhos de entrada.
- **Fachadas abertas** — nenhum muro frontal separando os lotes.
- **Sem comércio**: nada de lojas, restaurantes ou supermercados.
- **Sem veículos, pedestres ou NPCs**: a infraestrutura de trânsito existe
  (faixas, semáforos, placas, ciclovias, vagas), mas as vagas estão vazias e as
  ruas e calçadas livres.

---

## Organização técnica

O cenário é modular e separado por responsabilidade:

| Arquivo | Papel |
| --- | --- |
| `scripts/scenario/scenario_plan.gd` | **Fonte única das medidas**: larguras, alturas, layout dos lotes, posições de placas/postes/semáforos. Não desenha nada. |
| `scripts/scenario/scenario_mesh.gd` | Acumulador de geometria com pilha de transformação; primitivas (caixa, telhado, cilindro, disco, placa) em espaço de mundo. |
| `scripts/scenario/scenario_kit.gd` | Materiais compartilhados (reaproveita `TextureFactory` e o shader de fachada). |
| `scripts/scenario/scenario_builder.gd` | Constrói asfalto, calçadas, canteiro, ciclovias, marcações, casas, vegetação, postes, semáforos, placas e paredão; gera a colisão. |
| `scripts/scenario/scenario_world.gd` | `extends CityWorld`; preenche `CityMapData` (vias, cruzamentos, quadras, POIs) e monta o grafo/GPS, o ciclo dia/noite e o ponto de nascimento. |
| `scripts/scenario/scenario_lights.gd` | Iluminação pública: **relé fotoelétrico GLOBAL** (acende todos juntos pela elevação do Sol, fade de 3 s). **Sem pool/LOD** — as 32 `SpotLight3D` ficam sempre acesas e só leem a rampa global. Cor **branca**. Sombras de poste desligadas por padrão. |

### Desempenho

- A geometria é **mesclada por material**: cada material vira **uma**
  `MeshInstance3D`. O cenário inteiro tem **42 nós de desenho** e **~11,6 mil
  triângulos** — **60 FPS** estáveis neste ambiente (Intel Iris Xe,
  Compatibility), com ~235–240 draw calls totais na cena (incluindo HUD,
  minimapa e sombras).
- Colisão: um `StaticBody3D` com caixas (chão, calçadas, canteiro, praças,
  casas giradas, postes, placas, paredão). O jogador anda sobre calçadas,
  atravessa as faixas de pedestres, sobe o meio-fio e é contido pelo paredão.

### Reuso da infraestrutura existente

`ScenarioWorld` **herda** de `CityWorld` e mantém a mesma API que o resto do
jogo consome (`data`, `road_graph`, `poi_registry`, `day_night`,
`spawn_point()`, `vehicle_count()`, `pedestrian_count()`, `time_of_day_label()`).
Por isso **HUD, minimapa, mapa completo (M), GPS, tela de carregamento e ciclo
dia/noite continuam funcionando sem alteração**. Os contadores de agentes
retornam 0 (não há tráfego nem pedestres).

---

## Sistema atmosférico (céu, Sol, Lua, estrelas e clima)

Evolução do ambiente: um **céu procedural vivo**, com ciclo solar contínuo,
Lua com fases, campo de estrelas, Via Láctea e **21 condições climáticas
dinâmicas** com transições graduais, chuva, relâmpagos e superfícies molhadas.
Tudo em um único sky shader (sem texturas) — pensado para o renderer
**Compatibility** a 60 FPS.

| Arquivo | Papel |
| --- | --- |
| `shaders/sky_atmosphere.gdshader` | Céu completo: gradiente dia/noite/crepúsculo, **Sol com disco HDR de 2°, aura em duas camadas e oclusão por nuvens**, **Lua com fase geométrica** e crateras, estrelas em 3 camadas, Via Láctea, **nuvens em 2 camadas sobre textura de ruído tileável**, escurecimento e relâmpago. |
| `scripts/atmosphere/celestial_system.gd` | Matemática pura: direção/elevação do Sol (nasce no **leste +X**, põe no **oeste −X**), arco da Lua, fase lunar pelo calendário simulado. |
| `scripts/atmosphere/weather_types.gd` | Catálogo dos presets (11 diurnos + 10 noturnos): cobertura, densidade, chuva, neblina, tempestade, vento, molhagem. |
| `scripts/atmosphere/weather_system.gd` | Máquina de estados do clima com **transições interpoladas** (sem saltos) e escolha automática natural. |
| `scripts/atmosphere/atmosphere_fx.gd` | Chuva em `CPUParticles3D`, relâmpagos (flash variável, intervalos aleatórios) e trovões sintetizados com atraso por distância. |
| `scripts/atmosphere/atmosphere_controller.gd` | **Controlador único**: escreve no céu, Sol, Lua, ambiente, nevoeiro, chuva, relâmpagos e materiais molhados. Substitui a aplicação visual do `DayNightCycle` (que segue dono do relógio). |
| `scripts/atmosphere/atmosphere_config.gd` | Todos os parâmetros ajustáveis (sol, lua, ambiente, céu, nuvens, clima, chuva, relâmpagos, ciclo lunar). |

- **Relógio único:** o `DayNightCycle` continua sendo a autoridade do tempo e
  **delega** a parte visual ao `AtmosphereController` (`bind_atmosphere`). A
  iluminação pública (`ScenarioLights`) segue ligando/desligando **só pelo
  horário**, independentemente do clima.
- **Noite jogável:** o ambiente mantém piso de energia alto (a noite nunca fica
  preta), a sinalização branca preserva retrorrefletividade e os postes
  permanecem acesos mesmo em tempestade.
- **Modo manual (teclas):** `T` alterna o clima do período atual; `L` percorre
  as 8 fases lunares; `N` alterna o horário. O HUD mostra horário · fase do dia ·
  clima, e o painel de debug (F1) detalha clima, lua, energia solar/lunar e chuva.
- **Desempenho:** 60 FPS estáveis (Intel Iris Xe) em spawn, cruzamento e vista
  aérea. O céu é um único shader; as nuvens animam por uniform (`cloud_time`)
  sem recalcular o cubemap em tempo real.

### Nuvens por clima e Sol atmosférico (v1.9)

Duas correções de fundo, ambas diagnosticadas por medição e não por inspeção.

**1. As nuvens só apareciam em tempestade.** Duas causas independentes:

- `cluster_mask = smoothstep(0.32, 0.62, cluster)` usava um ruído de frequência
  **0.11**. No céu visível (câmera a 28° de elevação) esse campo variava apenas
  de `0.109` a `0.203` — o `smoothstep` retornava **0 em todo o céu** e zerava
  a densidade. Só `storm` escapava porque usava `max(shape, cov*0.95)`, que
  ignora o campo.
- `thr = mix(1.05, 0.05, cov)` estava fora da faixa real do campo (`0.12..0.65`):
  `cov=0.20` pedia limiar `0.85` (acima de tudo → 0% de nuvem) e `cov=0.78`
  pedia `0.27` (abaixo da mediana → céu fechava de uma vez).

Medição antes/depois (fração de céu visivelmente nublado):

| clima | cobertura | antes | depois |
| --- | --- | --- | --- |
| `partly_cloudy` | 0.20 | 0.2% | 20.1% |
| `overcast` | 0.78 | 0.2% | 78.7% |
| `rain` | 0.84 | 0.2% | 80.8% |
| `storm` | 0.95 | 84.7% | 79.2% |
| `fog` | 0.22 | 0.2% | 21.9% |

A correção: **um único campo de densidade** para todas as morfologias (a
morfologia controla só cor e sombreamento — antes o stratus misturava com a
constante `0.62` e o cumulonimbus usava `max(campo, cov*0.95)`, deslocando a
distribuição e tornando impossível calibrar), e um **limiar vindo de uma tabela
de 21 nós** (`CLOUD_THR`) derivada invertendo a curva medida no engine
nos a cada 0.05 de cobertura, de 0.00 a 1.00.
(`tools/calibrate_cloud_texture_thr.py`). A calibração é feita com a mesma métrica do
aceite, não com um proxy numérico.

Nuvens noturnas: a base recebe **luz urbana refletida** (o clássico céu nublado
iluminado por baixo). Sem isso as nuvens ficavam a `+15%` da luminância do céu
limpo e o céu "fechava" sem parecer fechado. Agora ficam a `+42%`, com p90
`0.121` contra `0.060` do céu limpo.

**2. O Sol era um círculo branco chapado.** O disco misturava **55% de branco**,
achatando a cor, e o halo tinha só duas exponenciais curtas. Agora:

- cor **quente graduada pela elevação** (o branco entra só no núcleo, a 30%);
- **limb darkening** (borda mais escura e mais vermelha, como a fotosfera real);
- **granulação sutil** no disco, que quebra o contorno de "adesivo";
- halo em **três escalas** — núcleo (~0.5°), aureola (~2°) e brilho largo (~8°).

O ruído da granulação só é amostrado a menos de 3 raios solares do disco
(guarda `sd < disk_r * 3.0`): um `fbm()` de 4 oitavas em todo pixel de céu
derrubava o FPS de 152 para 47 na Iris Xe. Nenhum pixel satura (pico 0.99,
0.004% acima de 0.99) — o Sol não estoura em clarão.

### Nuvens brancas e espalhadas (v1.9.1)

Três queixas, todas medidas antes de mexer:

**1. Sombras muito escuras.** A base da nuvem era `topo * 0.62` e o
sombreamento interno tinha fator `6.0`. Medido **dentro do núcleo** da nuvem,
`p10/p90` era `0.23–0.25` — a sombra tinha um quarto do brilho do topo. Agora:
base `topo * 0.78`, fator `3.2`, janela de `lit_low` mais larga, e stratus
(céu fechado) recebe `lit_low = 0.72` para não ganhar manchas que não existem
numa camada fina e uniforme.

| clima | sombra/topo no núcleo (antes) | agora |
| --- | --- | --- |
| `partly_cloudy` | 0.23 | **0.71** |
| `overcast` | 0.25 | **0.69** |
| `rain` | 0.25 | **0.72** |
| `night_overcast` | 0.39 | **0.60** |
| `night_rain` | 0.44 | **0.69** |

**2. Nuvens cinzas.** Duas causas somadas. A opacidade do núcleo tinha piso
`0.62`, então em `partly_cloudy` (densidade 0.34) a opacidade máxima era 0.75 —
**25% do azul do céu atravessava o núcleo** e a nuvem saía azulada. E a cor da
luz urbana noturna era `(0.46, 0.37, 0.30)`, que puxava para o marrom e, somada
ao luar azul, dava o tom cinza-sujo. Agora a opacidade tem piso `0.86` (cumulus
é opaco: a cobertura decide *quanto* do céu tem nuvem, não quão transparente
ela é) e a luz urbana é quase neutra `(0.60, 0.58, 0.55)`.

Saturação HSV do núcleo: `partly_cloudy` **0.156**, `overcast` **0.011** —
praticamente branco puro.

**3. "Todas juntas".** O céu visível atravessava apenas **~2 células** de ruído,
então o campo inteiro virava uma massa só. A escala do campo passou de `0.34`
para `0.55`: o céu agora mostra **~8 nuvens distintas** e a maior ocupa 33% do
céu nublado (antes: 3 nuvens, a maior com 73%). O warp caiu de `0.70` para
`0.45` — acima disso ele funde nuvens vizinhas de volta numa massa.

Em `overcast` (cobertura 0.78) uma massa contínua é o comportamento correto:
céu fechado *é* uma massa só. A diferença aparece em `partly_cloudy`.

`CLOUD_THR` foi recalibrada duas vezes (mudar escala e opacidade desloca a
distribuição do campo). Cobertura final verificada: `partly_cloudy` 20.2%
(alvo 20), `overcast` 78.6% (alvo 78), `fog` 22.6% (alvo 22).

### Nuvens com bordas e Sol com brilho (v2)

Evolução do céu existente — sem trocar o shader nem o pipeline.

**Nuvens.** O campo era `fbm2` + `billow2` **procedurais por pixel**. Um fbm de
3–4 oitavas não tem borda definida por construção: era isso que produzia as
manchas borradas. Subir as oitavas custaria caro no renderer Compatibility.
Agora as nuvens amostram uma **textura tileável de 512² com 3 canais**
(`resources/cloud_noise.png`: forma, detalhe, fiapos), mipmaps e filtro
trilinear — **1.0 MB em VRAM** e detalhe de alta frequência de graça.

Duas camadas com paralaxe real (a alta a 2.6× a altura e 0.34× a velocidade),
luz falsa por 1–2 amostras deslocadas na direção do Sol, borda prateada perto
dele e fade de horizonte em `smoothstep(0.015, 0.115, up)`.

**Sol.** O pico do disco era **1.04** e o `glow_hdr_threshold` é **1.25** — o
Sol **nunca disparava o bloom**, daí o disco chapado sem brilho ao redor.
Agora: disco de **2°** com `hdr = mix(7.0, 3.2, ...)`, aura em duas camadas
(interna `exp(-sd·26)`, externa `exp(-sd·3.4)`), clareamento do céu com
`pow(dot, 6.0)`, cor por elevação (branco → `#FFB066` → `#FF7A33`) e **oclusão
por nuvens** com `pow(1−occ, 3.5)` no disco e curva suave na aura.

Perfil radial medido (luma por raio):

| raio | antes | depois |
| --- | --- | --- |
| 1° | 0.886 | **0.999** |
| 4° | 0.664 | **0.933** |
| 12° | 0.525 | **0.777** |
| 25° | 0.418 | **0.621** |

**Presets** (reaproveitando os existentes): Econômico = 1 camada sem luz
(**3.0 ms**), Equilibrado = 2 camadas + 1 amostra (**4.4–5.1 ms**), Alto = 2
camadas + 2 amostras (**5.3 ms**). Custo isolado das nuvens: **+1.6 ms**.

**Debug:** `F3` liga o modo do céu — `[` `]` horário, `,` `.` cobertura,
`;` `'` vento, `/` camadas, `\` amostras de luz, `0` limpa. O painel `F1` mostra
o estado.

**Validação:** `tools/validate_sky_battery.gd` gera 48 capturas (5 horários ×
4 climas × 2 direções + giro 360°). `tools/analyze_sky_seams.py` mede costura
(isolamento máx **2.15**, limite 5.0) e estiramento (`gx/gy` **0.84–1.14**).
Detalhes em `docs/RELATORIO-nuvens-sol-v2.md`.

### Captura de telas do céu

```bash
./run_game.sh --sky   # /tmp/sky_*: nascer, manhã, meio-dia, pôr do sol, noite, tempestade
./run_game.sh --atmo  # /tmp/atmo_*: vistas de rua em horários/climas variados
```

Ferramentas de medição (não fazem parte do jogo):

```bash
godot --path . --script tools/measure_sky_clouds.gd -- --out=/tmp/msc
godot --path . --script tools/capture_sun.gd -- --out=/tmp/sun
godot --path . --script tools/measure_sun_profile.gd      # perfil radial do Sol
godot --path . --script tools/measure_sun_cloud_interaction.gd
godot --path . --script tools/measure_sky_cost.gd         # ms por preset
godot --path . --script tools/validate_sky_battery.gd -- --out=/tmp/skybat
godot --path . --script tools/verify_cloud_texture.gd     # integridade da textura
python3 tools/analyze_sky_seams.py /tmp/skybat            # costura/estiramento
python3 tools/make_cloud_noise.py                         # regerar a textura
python3 tools/calibrate_cloud_texture_thr.py              # recalibrar CLOUD_THR
```

Os scripts em Python precisam de `numpy` e `pillow` num venv local
(`python3 -m venv .venv && .venv/bin/pip install numpy pillow`).

---

## Refinamento visual (v0.9.0)

Evolução de qualidade gráfica **sem reconstruir** o cenário nem os sistemas.

| Arquivo | Papel |
| --- | --- |
| `shaders/color_grade.gdshader` | Pós-processo fullscreen: exposição, **saturação por canal** (R/G/B), contraste em S, balanço de branco, split-toning (sombras frias / luzes quentes) e vinheta sutil. |
| `scripts/atmosphere/color_grade.gd` | `CanvasLayer` que dirige o shader de grade e o adapta ao **horário e ao clima** (manhã quente, meio-dia neutro, tarde dourada, noite azulada, chuva dessaturada). Camada abaixo da HUD (não tinge a interface). |
| `scripts/atmosphere/lighting_debug.gd` | Modo debug de iluminação (`F2`):
toggles por fonte, elevação do Sol/Lua, sombras ativas e luminância do chão. |
| `scripts/core/graphics_settings.gd` | Presets de qualidade **Econômico / Equilibrado / Alto** (bloom, god rays, sombras, MSAA, nuvens) + **limitador de FPS** (60/0/120). Tecla `G` cicla. |
| `shaders/sky_atmosphere.gdshader` | Ganhou **god rays** (feixes solares dependentes da posição real do Sol, mais fortes com Sol baixo/neblina) e `cloud_detail` (qualidade das nuvens). |
| `scripts/scenario/scenario_lights.gd` | Postes com **acendimento gradual** (17h→19h), intensidade maior, e **halos luminosos** (billboards aditivos) — a luz realmente ilumina a via. |
| `scripts/scenario/scenario_mesh.gd` | Novo `commit_smooth()` (welding + normais suavizadas) usado nas **copas das árvores** — silhueta arredondada, sem facetas. |
| `scripts/scenario/scenario_builder.gd` | Copas com **5 lóbulos irregulares** (jitter aleatório, escala variada) em vez de 3 blocos; tronco com mais segmentos. |

### Diagnóstico da "caixa vermelha"

As caixas vermelhas das imagens de referência **não eram gizmos de depuração**:
são a **ciclovia vermelha** e a **grama do canteiro central** vistas em ângulo
rasgado junto ao personagem. Não existe nenhum `DebugDraw`/bounding box no
projeto; o rig do personagem é geometria real. A validação `63. Sem caixas
vermelhas de depuração no personagem` confirma isso.

### Desempenho (medido)

- **Vsync ligado:** 60 FPS estáveis em todas as vistas.
- **Sem limite (headroom real, Intel Iris Xe):** ~70–97 FPS em spawn/cruzamento/vista aérea.
- Bloom custa ~6 FPS, color grade ~1 FPS — ambos desligáveis no preset **Econômico**.
- Primitivas ~120 mil (copas arredondadas) — ainda folgado para o Compatibility.

---

## Controles (inalterados + clima + gráficos)

| Tecla | Função |
| ------- | -------- |
| `W` `A` `S` `D` | Movimentação (relativa à câmera) |
| `Shift` | Correr (mantém) |
| `Ctrl` | Agachar (mantém) |
| `Alt` | Furtivo (alterna) |
| `Espaço` | Pular / parkour contextual |
| `N` | **Atalho de hora** — alterna Noite → Anoitecer → Dia → Amanhecer (para testar a iluminação sem esperar) |
| `T` | **Atalho de clima** — percorre as condições do período atual (dia/noite) |
| `L` | **Atalho de lua** — percorre as 8 fases lunares |
| `G` | **Qualidade gráfica** — alterna Econômico → Equilibrado → Alto |
| `M` | Abrir/fechar o mapa completo (tela cheia; libera o cursor) |
| Mouse | Câmera (no jogo) / mapa aberto: ver abaixo |
| `Esc` | Mapa aberto: fecha o cartão do lugar e, depois, o mapa / no jogo: libera o cursor |
| `F1` | Painel de debug |

### Tema da interface

Toda a interface usa **fundo preto** e cores de detalhe definidas em um só lugar
(`scripts/core/ui_theme.gd`; o `MapStyle` deriva dele), cada uma com um papel:

| Cor | Papel |
| ------- | -------- |
| **Azul** `#2E9BFF` / azul claro `#6EC8FF` | rota do GPS (com brilho) e jogador (seta branca com brilho azul) |
| **Vermelho** `#FF3B3B` | **só** o destino: pino de GPS padrão e o ícone do painel DESTINO |
| **Roxo** `#A06BFF` | destaques de navegação (distância no DESTINO, seleção, título do bairro) |
| **Laranja** `#FF8A1F` | ação e distâncias da lista de lugares (cartão, "• 80 m") |

O mapa completo e o minimapa usam uma **cartografia escura e leve** (inspirada na
vista de cima dos GTA, sem custo de imagem aérea): terra e quadras cinza-escuro, asfalto
grafite com borda mais clara, **pegadas planas dos prédios** em cinza, parques e canteiros
verde-escuro e água azul-petróleo. Nada de volume, sombra, árvore, calçada, faixa de pedestre
ou **traços de faixa** (desligados por `MapStyle.LANE_MARKS_ON = false`). Os prédios e as
faixas vêm de `scripts/map/map_markings.gd`, calculados uma vez e compartilhados pelos dois
mapas; o minimapa desenha os prédios como uma malha por camada e o
mapa completo só os desenha com zoom suficiente e só o que está na tela. O contraste do
texto sobre os painéis é verificado por teste (≥ 4,5:1).

### Mapa completo (`M`) — controles do mouse e do teclado

O mapa tem **viewport próprio** à esquerda e uma **coluna reservada** à direita com
blocos escuros translúcidos, **todos da mesma largura**: zoom e fechar; **DESTINO**
(pino vermelho, distância em roxo e tempo a pé); **LUGARES** (busca sem acento/caixa,
chips de categoria que filtram mapa e lista, e a lista dos lugares do mais perto ao mais
longe com "• N m" — clicar num lugar marca o destino e centraliza o mapa nele); e os
**comandos** (chip da tecla, barra e ação). Nada da interface cobre ruas, quadras ou
parques; sobre o mapa ficam só o nome do bairro, a escala e o cartão do lugar. Em
janelas estreitas (< 900 px) a coluna encolhe; abaixo de 640 px ela vira uma faixa sob o
mapa (sem os chips). Enquanto a busca tem o foco, as teclas vão para ela (Esc sai do
campo antes de fechar o mapa). Opera-se direto, como nos GTA:

| Ação | Função |
| ------- | -------- |
| Arrastar (botão esquerdo ou do meio) | Move o mapa (com inércia) |
| `Scroll` | Zoom no ponto sob o cursor (1× a 8×) |
| Clique num ícone | Abre o cartão do lugar (distância, tempo a pé, rua); clique no cartão ou no ícone de novo marca o destino |
| Clique em terra livre | Marca um destino ali (rota até a via mais próxima) |
| Botão direito | Limpa o destino e a rota |
| Passar o mouse | Destaca o ícone e mostra o nome |
| Linha da lista LUGARES | Marca o lugar como destino e centraliza o mapa nele |
| Chips de categoria (em LUGARES) | Mostram/escondem cada categoria no mapa e na lista |
| `+` / `−` · `Home` · `Espaço` ou `C` | Zoom · enquadra a cidade · centraliza no jogador |

### GPS por faixas

A rota não corre mais no eixo da via: ela segue o **centro de uma faixa real**
(`scripts/map/road_lanes.gd` guarda número, largura, posição e sentido das faixas, com as
medidas do cenário; trânsito pela direita). O roteador (`gps_router.gd`) busca primeiro
um caminho **só no sentido convencional** e, se não houver, repete permitindo a
**contramão** (com penalidade), sempre sobre vias e cruzamentos reais; trechos podem ser
bloqueados (`RoadGraph.set_road_blocked`) e a rota se refaz sem passar por eles. A linha
(`route_line.gd`) escolhe a faixa pela próxima manobra (direita → externa, esquerda →
interna), troca de faixa em rampa suave (≥ 10 m por faixa) e faz curvas arredondadas que
nunca saem do asfalto (`RoadLanes.is_drivable`). Só os conectores tracejados (jogador →
pista e pista → porta) saem da pista. A rota só é recalculada quando o destino muda, o
jogador sai dela por mais de 20 m ou um trecho muda de disponibilidade; a linha fica em
cache. Não há multas nem perseguição: a contramão só é marcada na rota.

**Chegada:** a menos de 6 m do pino (fim da rota desenhada), com o mapa completo
fechado, o destino é limpo — rota e pino somem dos dois mapas e a HUD mostra
**"Você chegou ao seu destino!"** por 3 s. Um ponto marcado colado no jogador só é limpo quando o mapa
fecha.

---

## Testes

`./run_tests.sh` executa dez suítes (todas headless, exceto a de oclusão); `tools/validate_gps.gd`
cobre faixas, roteamento (alternativas, contramão, bloqueio, recálculo), a linha da rota,
os dados de faixa que alimentam a rota, os prédios do mapa e a chegada ao destino.

| Suíte | O que valida |
| --- | --- |
| `validate_project.gd` | Cena principal, renderer, jogador, câmera, HUD, colisão e física básica. |
| `validate_movement.gd` | Módulo de movimentação completo (198 checagens na arena). |
| `validate_scenario.gd` | Dimensões, seções das vias, sinalização, residências, ausência de agentes, limites, integridade geométrica e orientação dos postes (47 checagens). |
| `validate_scenario_runtime.gd` | Física do jogador sobre as superfícies, colisão de casas, contenção do paredão, travessia pela faixa, canteiro caminhável e iluminação dos postes (25 checagens). |
| `validate_time.gd` | Escala de tempo e ciclo dia/noite (22 checagens). |
| `validate_atmosphere.gd` | Céu procedural, trajetória solar, fases lunares, climas diurnos/noturnos, transições, relâmpagos, chuva, molhagem, color grading, bloom, god rays, pool de postes, noite escura, cobertura de nuvens por clima, aparência das nuvens (sombreamento, brancura, espalhamento), halo solar e configuração gráfica (153 checagens). |

Total atual: **514 verificações**. Os testes do gerador antigo de 25 km² foram
preservados em `tools/legacy_city/` e **não** fazem parte da suíte atual.

---

## Histórico

- **v0.6.0** — Cidade de 25 km² gerada por semente (litoral, rio, relevo,
  bairros, POIs, mapa e GPS).
- **v0.7.0 — O Recomeço** — Substituição do mapa por um **bairro experimental de
  100 × 100 m**, construído e validado com foco em qualidade geométrica.
- **v0.8.0 — Atmosfera Viva** — Sistema atmosférico completo: céu procedural com
  Sol (leste→oeste), Lua com fases, estrelas e Via Láctea, 21 climas dinâmicos
  com transições suaves, chuva, relâmpagos, trovões e superfícies molhadas.
  Relógio único preservado; 60 FPS.
- **v0.9.0 — Refinamento Visual** — Color grading cinematográfico (saturação por
  canal e por horário), tonemap filmico, bloom e god rays; postes com
  acendimento gradual e halos; copas arredondadas com smooth shading; sistema
  de qualidade gráfica com presets e limite de FPS. 60 FPS estáveis.
- **v1.9 — Sol atmosférico e nuvens por clima** — Nuvens passam a renderizar em
  **todos** os climas (antes só em tempestade): máscara de agrupamento que
  zerava o campo e limiar fora da faixa foram substituídos por uma tabela de
  quantis calibrada no engine. Sol deixa de ser círculo branco chapado: cor
  quente graduada pela elevação, limb darkening, granulação sutil e halo em três
  escalas. Nuvens noturnas recebem luz urbana refletida. 496 verificações.
- **v1.9.1 — Nuvens brancas e espalhadas** — Sombras das nuvens clareadas
  (`p10/p90` no núcleo de 0.23 para 0.71), núcleo opaco (o azul do céu
  atravessava e deixava a nuvem azulada) e luz urbana neutra (era marrom).
  Escala do campo de 0.34 para 0.55: de 3 nuvens (a maior com 73% do céu) para
  8 nuvens (maior com 33%). Cobertura por clima preservada. 506 verificações.
- **v2 — Nuvens e Sol realistas** — Nuvens passam a amostrar uma textura de
  ruído tileável de 512² com 3 canais (bordas definidas, volume por luz falsa,
  duas camadas com paralaxe) em vez de fbm procedural por pixel. Sol deixa de
  ser disco chapado: HDR acima do limiar do bloom, aura em duas camadas, cor
  por elevação e oclusão por nuvens. Modo debug F3. 514 verificações.
