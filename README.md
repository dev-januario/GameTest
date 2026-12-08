# MyGameMyLife — v1.0 · Refinamento Atmosférico, Astronômico, Iluminação e Vegetação

Protótipo de mundo aberto 3D, single-player, câmera em terceira pessoa.
**Godot 4.x + GDScript + renderer Compatibility** (roda em PCs básicos).

> **Escopo atual: v1.0 — Refinamento de céu, Sol, Lua, nuvens, iluminação
> pública e vegetação.** Correção de defeitos da v0.9.0 sem reconstruir nada:
> os postes usam pool de luzes reais com poças baratas (sem "luz inventada" e
> sem faixas no chão), a noite fica de fato escura e a luz da Lua acompanha a
> fase,
> a Lua tem **quatro fases** com textura/crateras e iluminação coerente, as
> nuvens ganham formas orgânicas em quatro morfologias, o Sol deixa de ser uma
> esfera branca e a vegetação é revisada em todo o mapa (sem árvores dentro de
> casas) com geometria mais orgânica. **Os aprimoramentos ficam restritos ao
> preset ALTO.** **Preservado integralmente:** movimentação, câmera, HUD,
> minimapa, mapa, GPS, ciclo dia/noite, clima, color grading, colisões e o
> cenário.
>
> Relatório completo: [`docs/RELATORIO-refinamento-v1.md`](docs/RELATORIO-refinamento-v1.md)
> · Capturas: [`docs/capturas/`](docs/capturas/)

---

## Requisitos

- **Godot 4.x** (testado com **4.7.2 stable**).
  - Neste ambiente: `~/.local/share/godot-bin/Godot_v4.7.2-stable_linux.x86_64`.
- Linux, Windows ou macOS. GPU integrada é suficiente (Compatibility / OpenGL).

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
- **Pool de luzes reais (só desempenho)**: as `SpotLight3D` dinâmicas continuam
  limitadas às **6 luminárias mais próximas** (`REAL_LIGHT_POOL`). O LOD é
  **estruturalmente separado do visual**: as luzes dos postes têm
  `light_cull_mask` que **exclui a camada do chão** (`GROUND_RENDER_LAYER`), de
  modo que o piso é iluminado **apenas pela poça aditiva** (global). A luz real
  reforça só personagem, veículos e fachadas — por isso o switch é invisível
  (salto medido **0,0000** ao caminhar até um poste).
- **Iluminação BRANCA (LED ~5000 K)**: luz real, bulbo emissivo, halo e poça no
  chão usam o mesmo branco levemente frio `(0.93, 0.96, 1.00)`; a poça usa
  `(0.433, 0.433, 0.459)`. Energia da luz real 16 → 13 → **11,05** (branco
  estourava o asfalto).
- **Noite 15% mais escura (v1.7)**: ambiente 0,42 → **0,357** (piso 0,30 →
  0,255), Lua cheia 0,22 → **0,187**, luz real 13 → **11,05** e poça
  recalibrada para **0,433**. Medido: chão de 0,2716 → **0,2291** (−15,6 %),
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
| `scripts/scenario/scenario_lights.gd` | Iluminação pública: **relé fotoelétrico GLOBAL** (acende todos juntos pela elevação do Sol, fade de 3 s). Duas camadas separadas: **visual** (bulbo + halo + poça, só a rampa global) e **LOD** (6 `SpotLight3D` reais que **não iluminam o chão**). Cor **branca**. Sombras de poste desligadas por padrão. |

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
| `shaders/sky_atmosphere.gdshader` | Céu completo: gradiente dia/noite/crepúsculo, disco solar + halo, **Lua com fase geométrica** e crateras, estrelas em 3 camadas, Via Láctea, **nuvens em 2 camadas** com movimento independente, escurecimento e relâmpago. |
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

### Captura de telas do céu

```bash
./run_game.sh --sky   # /tmp/sky_*: nascer, manhã, meio-dia, pôr do sol, noite, tempestade
./run_game.sh --atmo  # /tmp/atmo_*: vistas de rua em horários/climas variados
```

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
| `M` | Abrir/fechar o mapa completo (painel centralizado; libera o cursor) |
| Mouse | Câmera (no jogo) / clique em estabelecimento (mapa aberto) |
| `Esc` | Fecha o mapa (quando aberto) / libera o cursor (no jogo) |
| `F1` | Painel de debug |

---

## Testes

`./run_tests.sh` executa seis suítes (todas headless):

| Suíte | O que valida |
| --- | --- |
| `validate_project.gd` | Cena principal, renderer, jogador, câmera, HUD, colisão e física básica. |
| `validate_movement.gd` | Módulo de movimentação completo (198 checagens na arena). |
| `validate_scenario.gd` | Dimensões, seções das vias, sinalização, residências, ausência de agentes, limites, integridade geométrica e orientação dos postes (47 checagens). |
| `validate_scenario_runtime.gd` | Física do jogador sobre as superfícies, colisão de casas, contenção do paredão, travessia pela faixa, canteiro caminhável e iluminação dos postes (25 checagens). |
| `validate_time.gd` | Escala de tempo e ciclo dia/noite (22 checagens). |
| `validate_atmosphere.gd` | Céu procedural, trajetória solar, fases lunares, climas diurnos/noturnos, transições, relâmpagos, chuva, molhagem, color grading, bloom, god rays, pool de postes, noite escura e configuração gráfica (126 checagens). |

Os testes do gerador antigo de 25 km² foram preservados em
`tools/legacy_city/` e **não** fazem parte da suíte atual.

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
