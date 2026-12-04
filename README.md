# MyGameMyLife — Protótipo (Fundação + Movimentação + Cidade 25 km² + Mapa/GPS)

Protótipo de mundo aberto 3D, single-player, câmera em terceira pessoa.
**Godot 4.x + GDScript + renderer Compatibility** (roda em PCs básicos).

> **Escopo atual: Módulo 04 — Geografia e Malha Urbana.** A cidade fictícia é
> gerada por código a partir de uma semente, com **5.000 × 5.000 m = 25 km²**,
> **litoral de 800 m** (80 m de praia + 720 m de mar com limite físico) e um
> **rio** sinuoso de 60 m com pontes. Inclui limites físicos nos quatro lados,
> ~47 categorias de pontos de interesse distribuídas pela cidade, minimapa
> circular com ícones por categoria, **mapa completo na tecla M** (representação
> 2D própria, painel branco centralizado em 80% da tela, com legenda por
> categoria, ícones uniformes e seleção de estabelecimentos por mouse) e
> **GPS por ruas**.
> A fundação e todos os sistemas de movimentação anteriores foram preservados.
>
> **Geografia variada (Módulo 04):** o terreno deixou de ser plano. Um
> `TerrainHeightfield` gera **relevo contínuo de 0 a ~39 m** (colinas, encostas,
> vales e depressões), plano no miolo urbano e aterrado no litoral. As ruas
> **acompanham o terreno** (986 de 1264 trechos em aclive/declive, inclinação
> máx. ~15%), a **malha viária é irregular** (espaçamento e ângulos variados,
> quarteirões de 36 a 248 m, **avenidas diagonais**), há **ferrovia com 32
> passagens de nível**, pontes sobre o rio e um viaduto. Vias, calçadas, prédios,
> tráfego, pedestres, mobiliário, chão físico, minimapa, mapa e GPS consultam a
> **mesma** altura do terreno — nada flutua nem afunda.

---

## Requisitos

- **Godot 4.x** (testado com **4.7.2 stable**).
  - Neste ambiente: `~/.local/share/godot-bin/Godot_v4.7.2-stable_linux.x86_64`.
- Linux, Windows ou macOS. GPU integrada é suficiente (Compatibility / OpenGL).

## Como executar

```bash
./run_game.sh          # abre o jogo (cidade — Main.tscn)
./run_arena.sh         # abre a ARENA DE TESTES de movimentação
./run_tests.sh         # roda TODOS os testes (4 suítes)
./run_game.sh -e       # abre o editor
./run_game.sh --shot   # gera screenshot em /tmp/mygame_shot.png
```

Os scripts procuram o Godot em `$GODOT`, no `PATH` ou no binário local.

### Comandos diretos de validação

```bash
godot --headless --path . --editor --quit                          # importa/valida
godot --headless --path . --script tools/validate_project.gd       # fundação
godot --headless --path . --script tools/validate_movement.gd      # movimentação
godot --headless --path . --script tools/validate_city.gd          # dados da cidade (vias, água, relevo, POIs, rotas)
godot --headless --path . --script tools/validate_city_runtime.gd  # streaming/minimapa/GPS
godot --headless --path . --script tools/validate_time.gd          # escala de tempo
godot --path .                                                     # roda o jogo
```

### Captura de telas de inspeção

```bash
godot --path . --script tools/capture_city_views.gd -- --out=/tmp/city
# gera /tmp/city_spawn.png, _aerial.png, _coast.png, _river.png, _hud.png

godot --path . --script tools/capture_visual_check.gd -- --out=/tmp/vis
# close-ups: _player_front.png, _player_side.png, _street.png, _car_close.png,
#            _ped_close.png, _facade.png

godot --path . --script tools/measure_performance.gd
# imprime FPS e draw calls em spawn / rua / vista aérea (PERF ...)
```

---

## Revisão gráfica (estilo GTA San Andreas)

A revisão foi **exclusivamente visual**: nenhuma mecânica, colisão, câmera,
controle, HUD, mapa ou posicionamento de objeto mudou. Toda a geometria da
cidade continua vindo dos mesmos dados (`CityMapData`), e a API do rig
(`get_joint`, `reset_pose`, `joint_height`) permaneceu idêntica — por isso os
testes de movimentação seguem passando sem alteração.

### O que mudou

| Área | Antes | Agora |
|---|---|---|
| **Personagem** | esferas/elipsoides lisas ("manequim de academia") | torso em *loft* anatômico (ombros largos → cintura), peitoral, deltoides, bíceps/antebraço cônicos, panturrilha, mãos com dedos e polegar, pés com solado/biqueira/cadarço, rosto com crânio, mandíbula, queixo, maçãs do rosto, nariz, olhos, sobrancelhas, boca, orelhas e cabelo |
| **Pedestres** | 2 caixas (corpo + cabeça) | 4 malhas MultiMesh (pernas, tronco com braços e pescoço, cabeça, cabelo), com cor de camisa/calça/pele/cabelo por instância |
| **Veículos** | 2 caixas (carroceria + cabine) | carroceria em degraus (saia, cintura, capô, porta-malas, teto, colunas A/B/C, retrovisores, para-choques), vidros, 4 rodas com pneu + aro e faróis/lanternas emissivos |
| **Prédios** | caixa lisa com shader de janelas | shader com laje entre pavimentos, caixilho, peitoril sombreado, pilastras, parapeito e grão de reboco; telhados de duas águas com beiral nas casas |
| **Superfícies** | cores chapadas | texturas procedurais (asfalto, calçada com placas, grama, areia, telha, concreto, madeira, folhagem, tecido, pele, metal) em mapeamento triplanar de mundo |
| **Árvores** | cubo | tronco cônico + copa de várias esferas low-poly, com variação de tom |
| **Mobiliário** | caixas | postes cônicos, luminárias com braço e difusor, semáforos com lentes, placas com mastro, lixeiras cilíndricas |
| **Iluminação** | ambient chapado, sem tonemap | céu mais natural, tonemap filmic, correção de cor (contraste/saturação), nevoeiro por distância, sombras com 3 splits |
| **Anti-aliasing** | desligado | MSAA 2× + filtro anisotrópico |

### Custo e desempenho

- Tudo é gerado **uma única vez** e compartilhado: as texturas ficam em cache
  estático (`TextureFactory`), os materiais no `CityKit`, e cada tipo de objeto
  continua sendo **um MultiMesh** (poucas draw calls).
- As malhas de detalhe (carro, pedestre, poste, árvore) são construídas por
  `MeshBuilder` em espaço local e reaproveitadas por todas as instâncias.
- Medido neste ambiente (Intel Iris Xe, renderer Compatibility):
  **~56–60 FPS** em spawn, rua e vista aérea; ~260–440 draw calls.
- SSAO foi testado e **desligado**: derrubava o spawn para ~30 FPS sem ganho
  visual relevante nesse estilo. O céu/ambiente/tonemap entregam o contraste
  sem esse custo.

### Onde ficam os arquivos

- `scripts/gfx/texture_factory.gd` — texturas procedurais em cache.
- `scripts/gfx/mesh_builder.gd` — acumulador de malhas (loft, esfera, caixa,
  cilindro, telhado de duas águas, quads).
- `scripts/city/city_kit.gd` — materiais compartilhados + `_tex_mat` triplanar.
- `shaders/facade.gdshader` — detalhes arquitetônicos por matemática.
- `scripts/player/humanoid_rig.gd` — anatomia do protagonista.
- `scripts/city/pedestrian_system.gd`, `traffic_system.gd`,
  `street_furniture.gd`, `terrain_features.gd` — malhas dos elementos urbanos.

---

## Controles

| Tecla | Função |
|-------|--------|
| `W` `A` `S` `D` | Movimentação (relativa à câmera) |
| `Shift` | Correr (mantém) |
| `Ctrl` | Agachar (mantém) / afundar na água |
| `Alt` | Furtivo (alterna) |
| `Espaço` | Pular / parkour contextual / subir na água |
| `M` | **Abrir/fechar o mapa completo** (painel centralizado; libera o cursor) |
| Mouse | Câmera (no jogo) / clique em estabelecimento (mapa aberto) |
| `Esc` | Fecha o mapa (quando aberto) / libera o cursor (no jogo) |
| `F1` | Painel de debug (inclui chunks ativos) |

> As teclas **N** (tempo) e **G** (ciclar GPS) foram **removidas**. O mapa e a
> seleção de destino do GPS agora acontecem pela tecla **M**.
>
> **Mapa completo (M):** painel branco centralizado ocupando **90% da largura e
> da altura**, dividido em **duas colunas independentes** — (esquerda) o
> **mapa**, com **~72% da largura interna** (faixa 70–75%), usando toda a altura
> e **sem nenhum painel sobreposto**; (direita) a **coluna lateral** com **~27%
> da largura interna** (faixa 25–30%), organizada verticalmente com as
> **informações do ponto de interesse** no topo (ícone, nome, categoria,
> descrição, região, botões *Definir destino GPS* e *Limpar rota*) e a **legenda**
> (ícone + nome + descrição por categoria) logo abaixo, em `ScrollContainer`
> próprio (rolagem independente, sem mover o mapa). A largura da coluna lateral é
> proporcional (entre 260 e 380 px) e se ajusta a diferentes resoluções. **Enquanto
> o mapa está aberto, os widgets de gameplay (minimapa, título, relógio, painel de
> debug e dica) ficam ocultos**, para nenhum painel cobrir a representação
> geográfica; ao fechar, tudo volta. Recursos do mapa:
> **zoom** com scroll do mouse e botões (− / + / ⤢), ancorado no cursor e
> limitado ao território; **clustering** de POIs no zoom afastado (ícones
> individuais ao aproximar); ícones de tamanho uniforme com cor por categoria;
> rota GPS, marcador do jogador e barra de escala. A ilha é enquadrada com
> margem de mar para a silhueta insular ficar evidente. Ao abrir, o cursor é
> liberado e o personagem é congelado; ao fechar (M, Esc ou botão **✕ Fechar**),
> o mouse volta a ser capturado e o personagem responde imediatamente — o estado
> de entrada é controlado em um único lugar (a HUD).
>
> **Cidade insular com relevo:** o mundo deixou de ser um retângulo plano. A
> malha urbana ocupa uma **ilha de contorno irregular** (baías, enseadas e praias
> no leste), cercada de mar, sobre um **relevo contínuo**. Os quarteirões variam
> de **36 a 248 m** (malha irregular, não uma grade uniforme), com avenidas
> diagonais e ruas que sobem e descem. A mesma máscara de ilha e o mesmo campo de
> altura alimentam vias, quadras, prédios, chão físico, minimapa, mapa e GPS —
> todos concordam entre si.

---

## Geografia e malha urbana (Módulo 04)

O ambiente urbano deixou de ser uma grade plana. Três peças novas sustentam a
variação, e todas consultam a mesma fonte de verdade.

### `TerrainHeightfield` — o relevo

`scripts/city/terrain_heightfield.gd` gera um **campo de altura contínuo** de
0 a ~39 m sobre os 5 × 5 km (grade de 25 m, 201 × 201 amostras), a partir de
ruído de valor em 4 oitavas + ridges + depressões. Regras do modelo:

- **Miolo urbano plano** (a cidade nasce legível no centro);
- **aterrado no litoral** (altura → 0 na praia, sobe ~320 m adentro);
- **vale suave** ao longo do rio;
- altura nunca negativa em terra (a lógica de água continua válida).

`height_at(Vector2)` devolve a altitude por interpolação bilinear; `slope_deg()`
e `normal_at()` apoiam o desenho. **Tudo** que é colocado no mundo lê daqui:

| Sistema | Como usa o relevo |
|---|---|
| Vias | `ya`/`yb` = altura do terreno nas duas pontas (rampa real) |
| Calçadas / meio-fio | topo em `height_at + CURB_HEIGHT` |
| Prédios | `base_y` = altura do lote |
| Chão físico | malha e colisão trimesh com a altura exata das quinas |
| Tráfego / pedestres / mobiliário | posicionados em `height_at` |
| Minimapa / mapa / GPS | altitudes coerentes com a malha |

### `RoadNetworkBuilder` — a malha irregular

`scripts/city/road_network_builder.gd` troca a grade uniforme por um **lattice
irregular**:

- **espaçamento variável** entre linhas (0,72×–1,34×) → quarteirões curtos,
  longos, largos e estreitos;
- **nós deslocados por ruído** de baixa frequência → vias com curvas e ângulos
  variados (nada de eixos paralelos eternos);
- cada via é um **segmento curto** entre dois nós, com altitude do terreno;
- **avenidas diagonais** cruzam a malha em ângulos não-ortogonais;
- **ferrovia** atravessa a cidade com passagens de nível;
- anel viário na borda de terra e marginal na orla;
- **rede de segurança** de mão única: se um trecho fica inalcançável, as vias
  incidentes viram mão dupla (o grafo do GPS permanece 100% alcançável).

As quadras são o **retângulo inscrito** no quadrilátero de nós (nenhum lote
invade a pista, mesmo com vias tortas) e quadras cortadas por diagonal viram
área aberta.

### `RoadGeometry` — geometria compartilhada

`scripts/city/road_geometry.gd` é o ponto único de cálculo de pista, calçada,
meio-fio, faixa e colisão. **Toda superfície é subdividida** (passo ~6 m no
comprimento, ~2,5 m na largura) e amostra `height_at()` em cada vértice — por
isso o asfalto acompanha curvas, aclives e declives sem flutuar nem afundar.
Visual e física usam os mesmos números (o que se vê é o que se pisa).

### Infraestrutura viária (Módulo 06)

- **Asfalto por hierarquia:** rodovia/arterial/avenida/comercial têm tons
  distintos (`CityKit.asphalt_for_class`), então a categoria é visível no mundo.
- **Calçadas com largura por categoria** (`RoadGeometry.sidewalk_width`):
  avenidas ~3 m, residenciais ~1,6 m — com **meio-fio** (parede vertical) e
  colisão própria.
- **Sinalização horizontal** (`RoadMarkings`): linha central (amarela contínua
  em arteriais, tracejada nas demais), divisórias de faixa, faixas de pedestres
  (zebra), linhas de retenção e demarcação de estacionamento — tudo colado ao
  relevo.
- **Canteiro central** em arteriais/rodovias.
- **Lombadas** com geometria e colisão em degraus baixos (não "salta").
- **Sinalização vertical:** placas PARE (vermelhas) e velocidade máxima.
- **Iluminação pública LED branca (~4500 K)** em todas as categorias, com
  espaçamento por hierarquia. As luzes reais (OmniLight3D) são um **pool de até
  12**, reatribuídas aos postes mais próximos do jogador — custo constante
  independente do tamanho da cidade.
- **Consistência mapa↔mundo:** o mapa usa a mesma classificação para colorir e
  dimensionar as vias (rodovia amarela, avenida/arterial branca larga, ruas
  brancas finas).

### Ferrovia, pontes e viaduto

A ferrovia é **infraestrutura física e visual** (trilhos, dormentes, passagens
de nível) — sem circulação de trens nesta etapa. As pontes sobre o rio usam
tabuleiro ao longo da via, e o viaduto é um elevado curto apoiado no relevo
local. Todos têm colisão caminhável.

---

## Câmera em terceira pessoa

A câmera usa **perfis de enquadramento por atividade**, centralizados em
`resources/camera_profiles.tres` (classe `CameraProfileSet`). Cada perfil define,
de forma independente, o **deslocamento horizontal**, a **distância**, a
**altura de foco** e o **FOV** — alterar um não mexe nos outros. O
`CameraDirector` (nó do `Player`) escolhe **um único perfil por vez** (sem
disputa entre estados) e interpola tudo suavemente e independente do FPS.

| Atividade | Deslocamento à esquerda | Distância | Foco |
|---|---|---|---|
| Andar / parado / agachado / furtivo | 15% (tela ≈35%) | 0,95 m | 1,42 m |
| Correr | 5% (tela ≈45%) | 2,20 m | 1,35 m |
| Pular / parkour | 5% (tela ≈45%) | 2,10 m | 1,45 m |
| Dentro de veículo | 0% (tela 50%) | 0,95 m | 1,42 m |
| Água parado | 15% (tela ≈35%) | 0,95 m | 1,42 m |
| Água nadando | 5% (tela ≈45%) | 2,20 m | 1,30 m |

A altura de foco agachado (0,98 m) é aplicada como modificador sobre o perfil
ativo. O deslocamento é calculado **relativo aos eixos da câmera** (nunca aos
eixos globais), então o personagem permanece no mesmo ponto da tela ao girar.
Velocidades de transição, amortecimento e distância mínima perante obstáculos
continuam em `MovementConfig`.

O perfil de **mira** já existe no conjunto (25% à esquerda, FOV reduzido) mas
está **desligado**: `set_camera_aim_mode(true)` está pronto para um sistema de
armas futuro, sem alterar a arquitetura. Quando um sistema externo de veículo
for integrado, ele deve chamar `set_camera_vehicle_mode(true)` ao entrar e
`set_camera_vehicle_mode(false)` ao sair.

---

## Subida automática de degraus (calçadas e escadas)

O personagem sobe calçadas, guias e escadas **andando ou correndo, sem pulo**,
de forma contínua e sem teletransporte. A implementação vive no componente
`StepClimber` (`scripts/player/step_climber.gd`), chamado pelo
`PlayerController` apenas quando o avanço é bloqueado por uma face vertical.

### Como decide

1. **Só consulta quando há bloqueio** por uma face quase vertical contrária ao
   movimento (`_blocked_by_step_face`) — nada de raycast por frame em terreno
   livre.
2. **Raio horizontal** localiza a face do degrau e mede a distância até ela.
   Faces inclinadas (rampas) são descartadas e seguem pelo deslizamento normal.
3. **Raio descendente** encontra a superfície superior (onde o pé apoia).
4. O desnível precisa estar em `[step_min_height, step_height]` (padrão
   **6 cm a 32 cm**) e a superfície precisa ser caminhável.
5. **`test_move`** confirma que a cápsula elevada avança sem colidir e um raio
   vertical confirma espaço livre acima do destino.

### Como executa (sem flutuar)

A subida é interpolada em `duration` (proporcional ao avanço ÷ velocidade):
primeiro o corpo **sobe** (`step_vertical_lead`, ~60%), depois **avança** na
direção original. A velocidade horizontal é preservada, então o ritmo de
caminhada/corrida continua. O avanço horizontal para logo após a face do
degrau (não até o centro), o que permite **encadear degraus de escada** um a um
sem pular para o topo.

### Escadas: um degrau por vez

Como cada subida resolve exatamente um degrau e aterrissa no patamar seguinte,
o próximo degrau é detectado no frame seguinte. O resultado é uma progressão
degrau a degrau (ver `26`–`28` na suíte), tanto andando quanto correndo.

### Descida automática de degraus (progressiva)

A descida usa a **mesma alternância de pernas e o mesmo contrato** da subida,
mas com lógica própria (`StepClimber.try_start_descend`), sem força vertical
negativa e sem queda livre:

1. **Piso atual** — raio descendente no corpo mede a altura onde os pés estão.
2. **Pré-checagem barata** — um único raio no bordo frontal da cápsula descarta
   terreno plano antes da varredura completa (importante em mundo aberto).
3. **Borda** — varredura em passos de 5 cm até o piso "acabar"; mede a
   distância horizontal até a face do degrau.
4. **Destino** — avança até a borda **mais o raio da cápsula** (para o corpo
   limpar a face) e mede o piso de destino; o desnível precisa estar em
   `[step_min_height, step_height]`. Acima disso é queda livre (a gravidade
   resolve); rampas são descartadas pela normal do topo.
5. **Execução** — primeiro **avança** (o pé alcança o degrau de baixo), depois
   **desce gradualmente** o corpo (`step_descend_vertical_lead`). Um degrau por
   vez, mantendo contato e sem atravessar geometria.

A detecção roda **antes** do `move_and_slide()` no `_physics_process`, porque o
floor snapping (0,35 m) baixaria o corpo um degrau inteiro de uma vez.

### Preservação de velocidade (caminhada / corrida / sprint)

A causa da sensação de "trocar de corrida para caminhada" era dupla: (a) a
velocidade preservada vinha da velocidade **já zerada** pela colisão com a face
do degrau; e (b) a velocidade-alvo era reaplicada sobre a velocidade degradada,
**encolhendo a cada degrau**. Correções:

- `PlayerController` restaura a velocidade horizontal **intencionada** quando o
  avanço é barrado por uma face de degrau, e passa ao `StepClimber` a
  velocidade-**alvo** da marcha (não a degradada), evitando acúmulo de perda.
- Durante a transposição, aplica-se um fator de retenção por marcha
  (`step_speed_retention_walk` = **100%**, `step_speed_retention_run` = **95%**,
  `step_speed_retention_sprint` = **95%**). Ao sair do degrau, a velocidade
  volta suavemente ao valor normal (`38`, `42`).
- Não há troca automática de estado: subir/descer correndo **permanece** em
  `Run` (`37`), sem desacelerações bruscas nem travamentos entre degraus
  (`41`).

### Alternância de pernas

A perna que inicia a transposição é a que está **à frente no ciclo da
animação** (`PlayerAnimationController.left_leg_forward()`), evitando
alternância aleatória; a partir daí alterna **estritamente** esquerda/direita a
cada degrau — tanto na subida (`29`) quanto na descida (`35`). A animação
(`_apply_step_up` / `_apply_step_down`) levanta a perna que lidera, apoia o pé,
transfere o peso e inclina o tronco — sincronizada ao deslocamento real.

### Limites e compatibilidade

- A calçada continua sendo **obstáculo físico real**: só é transposta dentro
  do limite de `step_height`. Acima disso (ex.: 0,50 m) o `ObstacleDetector`
  deixa de classificar como "degrau" e o **parkour** existente assume (`32`).
- A subida de calçada **não dispara** estados/animações de pulo, parkour ou
  escalada (`24`).
- Preserva caminhada, corrida, sprint, pulo, parkour, escalada de muros,
  furtividade, stamina e detecção de chão. Correr ao subir consome um pouco
  mais de resistência (`stamina_drain_step`).
- Parâmetros centralizados em `MovementConfig` (grupo *Subida Automática de
  Degraus*), nunca hardcoded.

> **Limitação de animação (transparência):** o rig atual (`HumanoidRig`) é um
> rig provisório articulado por pivôs (equivalente a `Skeleton3D`), sem malhas
> de pele nem clipes de captura. A alternância de pernas é feita por **pose
> procedural** das articulações reais de quadril/joelho/tornozelo (não é um
> deslocamento falso do corpo). Para animação definitiva de "levantar a perna e
> apoiar o pé", falta: (a) um `Skeleton3D` com skin weights no lugar dos pivôs,
> e (b) clipes de animação de subida por perna (esquerda/direita) disparados
> pelo sinal `StepClimber.step_started`. A API já expõe `step_started(height,
> foot)` para essa integração futura.

---

## Módulo 02 — Ambiente Urbano

### Escala e identidade

- Cidade fictícia **10.000 × 8.000 m** = 80.000.000 m², inspirada na escala
  urbana de uma cidade brasileira de ~1 milhão de habitantes (referência:
  Ribeirão Preto). Nenhum mapa, modelo, marca ou elemento proprietário de
  terceiros é usado — toda a geometria e todos os nomes são originais.
- Estrutura **modular**: a cidade é dados (`CityMapData`) + geradores. Ampliar
  o mapa é alterar `CityConfig`, não reconstruir sistemas.
- Nada de ruas estreitas ou quadras espremidas: larguras mínimas garantidas
  por `CityTypes` (rua residencial 9,5 m; comercial 16 m; avenida 22 m;
  rodovia 30 m).

### Litoral e rio

| Elemento | Dimensão | Observação |
|---|---|---|
| Faixa litorânea | **1.000 m** | à direita (leste) do mapa |
| Praia (areia) | **100 m** → 800.000 m² | contígua ao mar |
| Mar | **900 m** → 7.200.000 m² | proporção **9:1** em relação à praia |
| Limite do mar | parede de **40 m** | colisão invisível no fim do mar |
| Rio | **110 m** de largura | sinuoso, atravessa o mapa de norte a sul |
| Pontes | automáticas | toda via que cruza o rio recebe tabuleiro |

O lado do litoral é configurável (`coast_side`: `east`/`west`/`north`/`south`)
e as proporções são derivadas da configuração, não fixas no código.

### Organização urbana (9 regiões)

Centro financeiro · Corredor comercial · Alto padrão · Classe média · Bairro
popular · Distrito industrial · Lazer e entretenimento · Subúrbio · Expansão
urbana. A distribuição usa distância normalizada **por eixo** (mapa
retangular), com ruído para evitar anéis perfeitos; a orla recebe alto padrão
e lazer. Cada região tem paleta, altura, recuo e densidade próprios.

### Sistema viário

Grade de avenidas (a cada 800 m) e ruas (a cada 400 m), anel viário de
rodovia, avenida marginal beira-mar, **rotatória**, **viaduto com rampas**,
**quatro trevos** nos cantos, alças de acesso, **mão única** em ruas simples
(avenidas e rodovia são duplas), calçadas, faixas de pedestre, postes e
árvores. Vias nunca são criadas sobre água.

### Estabelecimentos

| Categoria | Meta | Obtido |
|---|---|---|
| Postos de gasolina | 12 | **12** |
| Restaurantes, academias, roupas, conveniência, supermercados, mercearias, bares, armas, acessórios, cabeleireiros, shoppings | 5–8 cada | **7 cada** |

Distribuídos por afinidade região↔categoria (ex.: shopping no centro/
comercial; mercearia no popular/subúrbio; posto no subúrbio/expansão/
industrial). Cada POI está vinculado a um prédio e a uma quadra válidos, com
nome único. Preparados para receber interiores, NPCs e compra/venda.

### Arquitetura e aparência

- **Um único** `ShaderMaterial` de fachada para toda a cidade, com variação
  por instância (`INSTANCE_CUSTOM`): cor, razão de vidro, andar iluminado,
  persiana, sujeira.
- Janelas, peitoris, molduras e **térreo comercial com vitrine e toldo** são
  gerados por matemática em `shaders/facade.gdshader` — **sem texturas de
  imagem**.
- Lajes de cobertura, guard-rails, pilares de viaduto, mobiliário urbano,
  vegetação e sinalização.
- **Não é low-poly cartunesco**: proporções reais, alturas de 3,4 m a 118 m.

### Desempenho

Medido neste ambiente (Intel Iris Xe, Compatibility, 1280×720):

| Métrica | Valor |
|---|---|
| Geração completa da cidade | **827 ms** (uma vez, no início) |
| Chunks ativos | **9 de 1.280** |
| Draw calls | **117** |
| Primitivas | **7.904** |
| Frame médio | **16,65 ms (~60 FPS)** |

Implementado: streaming com histerese, HLOD por chunk, MultiMesh por
categoria, colisão só em chunks próximos, orçamento de carga por frame,
emissão de janelas em vez de luzes (limite de 8 luzes/mesh no Compatibility),
`OccluderInstance3D` estático, MSAA 3D desligado.

---

## Estrutura

```
MyGameMyLife/
├── project.godot
├── resources/
│   ├── movement_config.tres
│   ├── time_config.tres                        # escala de tempo (2 s reais = 1 min)
│   └── city/
│       ├── city_config.gd / city_config.tres   # parâmetros da cidade
│       ├── district_profile.gd                 # perfis das 9 regiões
│       └── establishment_defs.gd               # catálogo e afinidades
├── scenes/
│   ├── main/{Main,HUD}.tscn
│   ├── player/Player.tscn
│   ├── world/World.tscn                        # ambiente + sol + CityWorld
│   └── testing/MovementTestArena.tscn
├── scripts/
│   ├── core/{game_info,hud}.gd
│   ├── city/
│   │   ├── city_types.gd                       # enums e larguras
│   │   ├── city_map_data.gd                    # fonte única de verdade
│   │   ├── city_generator.gd                   # orquestrador
│   │   ├── water_builder.gd                    # litoral + rio + pontes
│   │   ├── road_network_builder.gd             # malha viária
│   │   ├── district_planner.gd                 # regiões
│   │   ├── building_generator.gd               # lotes e prédios
│   │   ├── poi_placer.gd                       # estabelecimentos
│   │   ├── city_kit.gd                         # materiais/malhas
│   │   ├── city_chunk.gd                       # dados → geometria
│   │   ├── region_manager.gd                   # streaming
│   │   └── city_world.gd                       # raiz do mundo
│   ├── map/
│   │   ├── road_graph.gd                       # grafo direcionado + A*
│   │   ├── poi_registry.gd
	│   │   ├── poi_icons.gd                        # glifo vetorial por categoria
	│   │   ├── gps_router.gd
	│   │   ├── minimap.gd
	│   │   ├── minimap_proxy_builder.gd
	│   │   └── full_map.gd                         # mapa completo (tecla M)
	│   ├── player/ (inalterado, exceto `initial_yaw_deg` opcional)
	│   └── testing/movement_test_arena.gd
	├── shaders/{facade,water,minimap_mask}.gdshader
	└── tools/
	    ├── validate_project.gd
	    ├── validate_movement.gd
	    ├── validate_city.gd
	    ├── validate_city_runtime.gd
	    └── capture_city_views.gd
```

---

## Minimapa e GPS

- **Circular**, canto inferior esquerdo, ~220 px, fundo cinza-claro.
- Ruas e avenidas legíveis (maquete 3D simplificada em `SubViewport` com
  `own_world_3d`, portanto **sem custo de sombra/névoa do mundo real**).
  Em 25 km² a maquete é montada com **um MultiMesh por camada** (1 draw call
  por camada), não um nó por via/quadra.
- **POIs com ícone próprio por categoria** (azul-claro), **rota em laranja**,
  **destino destacado**, **indicador do jogador** no centro.
- **Rotaciona conforme a direção do personagem** e acompanha a posição.
- Consulta **apenas os POIs dentro do raio visível** (índice espacial).
- **GPS por ruas**: o destino é escolhido no mapa (tecla `M`); o caminho é
  resolvido com **A\* no grafo direcionado** (respeita mão única, prefere
  avenidas pela velocidade de projeto) e nunca é uma linha reta. Exemplo
  medido em 25 km²: rota de **5.190 m** contra **3.655 m** em linha reta,
  passando por 20 cruzamentos.

---

## Módulo 03 — Cidade 25 km², Mapa e GPS

### Escala e estrutura

- Cidade fictícia **5.000 × 5.000 m = 25 km²**. Escala e malha vêm de
  `CityConfig` (`extent_x`, `extent_z`, `street_spacing`); nada de coordenadas
  mágicas. Malha viária de 250 m, com avenidas a cada ~1 km e arteriais a
  cada ~3 km.
- **9 regiões** (centro financeiro, comercial, alto padrão, classe média,
  popular, industrial, lazer, subúrbio, expansão) atribuídas por distância
  normalizada por eixo + ruído, com a orla recebendo alto padrão e lazer.
- **Litoral de 800 m** (80 m de praia + 720 m de mar, proporção 9:1) e **rio**
  sinuoso de 60 m com pontes em toda via que o cruza.
- **Streaming por chunks** de 250 m: 20 × 20 = **400 chunks**, apenas 9 ativos
  por padrão (3 × 3 ao redor do jogador). Índice espacial evita varrer a
  cidade inteira por chunk.

### Limites físicos

- Barreiras invisíveis e espessas nos **quatro lados** do mapa
  (`WorldBoundaries`), alinhadas ao limite jogável. O mar já tem parede
  própria.
- Rede de segurança: se o jogador cair abaixo de `KILL_PLANE_Y` ou ficar fora
  da área jogável, é devolvido ao spawn.
- A contenção é **física**, sem paredes visíveis: o limite visual continua
  sendo o cenário (serra, orla, terreno).

### Pontos de interesse (marcadores)

- **47 categorias** cadastradas em `EstablishmentDefs` (comércio e vestuário,
  segurança e serviços, alimentação, automotivo, entretenimento,
  infraestrutura e áreas naturais).
- Cada POI tem **id único, nome, categoria, posição no mundo (Vector3) e
  posição no mapa normalizada (Vector2), ícone e região**.
- Duas famílias: **baseadas em prédio** (afinidade bairro × categoria, sem
  aglomerar na mesma quadra) e **fixas/geográficas** (praia, marina, doca,
  aeroporto, metrô, trem, ponto de ônibus, parque, área de natação).
- **Um ícone vetorial próprio por categoria** (`PoiIcons`), sem repetir símbolo
  entre categorias — desenhado por código, sem atlas de texturas.
- Nesta etapa **não há comércio, interior, NPC ou economia**: os POIs são
  apenas identificáveis e selecionáveis no mapa.

### Mapa completo (tecla M)

- Popup sobre o jogo; **representação 2D própria** desenhada a partir de
  `CityMapData` (água, quadras, regiões, vias, POIs, rota, jogador) — **não** é
  screenshot da câmera, e funciona mesmo com a cidade descarregada.
- **Cursor liberado dentro da janela** ao abrir (o mouse não gira a câmera);
  o jogador é congelado enquanto o mapa está aberto.
- **Clique num estabelecimento**: destaca, mostra nome/categoria/região e
  permite **definir como destino do GPS**. Botões de **Limpar rota** e
  **Fechar (M)**.
- **Legenda** de categorias com ícones.
- Fecha com `M`, `Esc` ou pelo botão; o cursor é recapturado.

---

## Ciclo dia/noite e escala de tempo

O tempo do jogo é regido por **um único relógio** (`scripts/city/day_night_cycle.gd`)
e por **uma única configuração** (`resources/time_config.tres`, classe
`TimeConfig`). Nenhum outro módulo guarda relógio próprio — todos leem a mesma
fonte.

| Tempo real | Tempo de jogo |
|---|---|
| 2 s | 1 minuto |
| 12 s | 6 minutos |
| 2 min | 1 hora |
| 48 min | 24 h (dia completo) |

- A velocidade vem de `TimeConfig.real_seconds_per_game_minute` (2 s por
  minuto). Mudar esse número (ou a duração do dia) altera tudo de uma vez.
- O avanço usa o `delta` real de `_process`: **independe de FPS** e não usa
  `Engine.time_scale`. Um limite por frame (`max_frame_step_seconds`) evita
  saltos de horário após travadas ou ao recuperar o foco da janela.
- **Pausa**: o nó herda o modo de processo padrão; quando a árvore está
  pausada o relógio congela. A tecla `N` liga/desliga o avanço automático.
- O ciclo controla posição e cor do sol, energia/intensidade das sombras,
  céu (topo/horizonte, com alaranjado no crepúsculo), ambiente, nevoeiro e a
  emissão das janelas (iluminação artificial à noite). As transições são
  suavizadas por `smoothstep` — sem saltos.
- **HUD**: relógio no topo (`HH:MM · Fase`) e linha "Horário" no painel de
  debug (F1).
- **Persistência**: `DayNightCycle.to_dict()` / `from_dict()` já serializam
  hora e dia de jogo para um futuro sistema de save.

---

## Validação

```bash
./run_tests.sh
```

Cinco suítes, todas executadas de fato (headless, física real):

| Suíte | Verificações | Resultado |
|---|---|---|
| `validate_project.gd` — fundação, cidade, streaming, HUD, colisão | 25 | **PASSOU** |
| `validate_movement.gd` — movimentação + subida/descida de calçadas/escadas | 198 | **PASSOU** |
| `validate_city.gd` — dados: vias, densidade, água, POIs, rotas | 88 | **PASSOU** |
| `validate_city_runtime.gd` — streaming, minimapa, GPS | 76 | **PASSOU** |
| `validate_time.gd` — escala de tempo e ciclo dia/noite | 22 | **PASSOU** |

Saída esperada: `RESULTADO: TODOS OS TESTES PASSARAM` em todas.

A suíte de movimentação cobre os critérios de aceitação da transposição
automática (itens `22`–`42`): subir/descer calçadas de alturas diferentes
andando e correndo, subir/descer escadas (caminhando, correndo e sprint),
alternância esquerda/direita a cada degrau (subida e descida), progressão de um
degrau por vez, preservação de velocidade/direção, ausência de travamentos
entre degraus, retorno suave à velocidade normal no plano, escadas com mudança
de direção, quinas, e a fronteira entre "degrau automático" (≤ 32 cm) e
"parkour" (> 32 cm).

Destaques verificados: mapa 10.000×8.000 m; praia 800.000 m² e mar
7.200.000 m² (9:1); limite do mar com 40 m; rio de 110 m com pontes em todas
as travessias; 12 postos e 7 unidades nas demais categorias; nenhum prédio na
água, na praia ou sobre via; grafo conectado sem nós órfãos; streaming carrega
9 de 1.280 chunks e descarrega os distantes; minimapa com máscara, POIs e
rota; rota mais longa que a linha reta e com arestas válidas.

---

## Problemas encontrados e corrigidos

1. **`return` em shader `fragment()`** — proibido no Godot 4; a cobertura
   passou a ser tratada por `mix()`.
2. **Contador de POIs não incrementado** — o laço rodava até o limite de
   tentativas e gerava centenas de lojas de uma categoria.
3. **Zona do viaduto apagava o centro financeiro** — a exclusão passou a
   ocorrer depois da atribuição das regiões, preservando o CBD.
4. **Avenida marginal fora da grade** — blocos não descontavam o leito dela e
   72 prédios invadiam a via; a marginal virou linha da grade.
5. **Conjunto de dados raro extinto** ("Expansão Urbana") — a garantia dos 9
   tipos passou a rodar após a criação de praças.
6. **`chunks_y` inexistente** e **`layer_names` em `StaticBody3D`** — erros de
   API corrigidos.
7. **Minimapa invisível** — o shader de máscara lia `TEXTURE` de um
   `ColorRect` (sem textura) e o `_draw` ficava sob a superfície; máscara
   movida para a `TextureRect` e desenho movido para um `Control` superior.
8. **Praia estourada em branco puro** — albedo alto em LDR; areia escurecida
   e exposição do sol/ambiente reduzida.
9. **Água lavada** — especular alto demais no Compatibility; rugosidade
   aumentada e metalicidade reduzida.
10. **`path_length` recusava o `Array` genérico do A\*** — assinatura passou a
    aceitar `Array`.
11. **Fachadas sem contraste** — vidro escurecido, molduras claras e emissão
    reforçada.
12. **Descida de escada sem progressão** — a descida dependia só da gravidade
    (snapping de 0,35 m baixava um degrau inteiro). Agora há `try_start_descend`
    com varredura de borda, um degrau por vez, mesma alternância de pernas.
13. **Perda de velocidade ao subir/descer** — a velocidade preservada vinha da
    velocidade já zerada pela colisão e era reaplicada sobre a degradada
    (encolhia a cada degrau). Agora usa a velocidade-**alvo** da marcha com
    retenção de 100% (andar) / 95% (correr/sprint), sem trocar de estado.
14. **Degraus "ponteados" pela cápsula** — treads de 0,34 m < diâmetro da
    cápsula (0,60 m) faziam o corpo flutuar sobre degraus rasos ao correr. A
    arena de teste passou a usar treads mais fundos (0,75 m) e mais degraus.

---

## Revisão de QA — sessão de jogo instrumentada

Para encontrar defeitos que só aparecem com uso contínuo, foi criado um
harness de sessão (`tools/play_session.gd`) que simula um jogador por vários
minutos de tempo de jogo: caminhada, corrida, agachamento, pulos, trocas de
destino no GPS e teleportes que forçam o streaming a carregar/descarregar
regiões. Enquanto isso, monitora vazamento de nós, teto de chunks, queda no
vazio, jogador preso em geometria e estados travados.

Também foi criado `tools/probe_issues.gd`, com sondagens pontuais de água,
limite do mar, rio, GPS e POIs.

### Resultado da sessão de 10 minutos (36.000 quadros)

```
Distância: caminhada 703 m · corrida 627 m
Pulos: 103 · Teleportes: 14 · Trocas de GPS: 40
Chunks ativos: pico 14 · teto 16
Nós na árvore: início 833 · fim 833  (sem vazamento)
Defeitos: nenhum
```

### Defeitos encontrados nesta revisão (e correções)

1. **[CRÍTICO] O jogador andava em pé sobre a superfície do mar.** A colisão
   do chão cobria o mapa inteiro, inclusive o oceano. Agora a colisão do chão
   cobre apenas a terra firme; o mar tem leito próprio.
2. **[CRÍTICO] O jogador andava em pé sobre a superfície do rio.** O chão de
   terra não excluía o leito do rio. A colisão do chão passou a ser montada em
   blocos que contornam o rio.
3. **[CRÍTICO] O jogador ficava PRESO no leito do rio/mar.** O leito estava a
   3 m de profundidade — impossível sair (o step-up é 0,32 m). Agora o leito é
   raso (mar 0,25 m, rio 0,30 m), abaixo do step-up: entra, atravessa e sai
   andando. Natação fica para um módulo futuro.
4. **[CRÍTICO] Queda infinita ao entrar no mar profundo.** Não havia fundo.
   Adicionado fundo profundo (caixa espessa, para não sofrer *tunneling*) e
   uma rede de segurança: quem afunda em água funda é resgatado para a praia.
5. **[MÉDIO] O oceano inteiro era atravessável a pé.** Restringido a uma
   faixa rasa de 25 m junto à praia, com barreira invisível além dela.
6. **[MÉDIO] Explosão de colisores no rio.** Uma primeira versão usava 40
   fatias por trecho (403 colisores por chunk, com 0 prédios). Substituída por
   uma única caixa rasa — mesmo comportamento, ~20x menos nós.
7. **[BAIXO] Sem rede de segurança fora dos limites.** Adicionada recuperação
   para o spawn quando o jogador cai abaixo do mundo ou sai da área jogável.

### Correções de falso positivo no próprio harness

Durante a revisão, o harness acusou "jogador travado por 25,7 s". A
investigação mostrou que era **um defeito do harness**: ele contava o modo
"parado" (intencional) como travamento. Corrigido para só contar travamento
quando o modo é de deslocamento. Isso é registrado aqui porque a diferença
entre "bug do jogo" e "bug do teste" importa.

### Novos testes de regressão

A suíte `validate_city_runtime.gd` cresceu de 34 para **43 verificações**,
incluindo: não andar sobre o mar, afundar em mar aberto, resgate para terra
firme, molhar os pés na faixa rasa, sair da água andando, entrar/atravessar o
rio e recuperação fora dos limites.

### Desempenho por região (Intel Iris Xe, 1280×720, Compatibility)

| Local | ms/quadro | Chunks | Draw calls | Primitivas |
|---|---|---|---|---|
| Spawn (praia) | 16,51 | 9 | 123 | 7.940 |
| Centro (CBD) | 16,52 | 9 | 219 | 27.926 |
| Industrial | 16,53 | 9 | 152 | 35.510 |
| Subúrbio | 16,52 | 9 | 125 | 30.626 |

Estável em ~60 FPS em todas as regiões.

---

## Revisão 3 — A cidade de verdade (correção do "mapa vazio")

### O diagnóstico honesto

A revisão anterior passou nos testes porque eles mediam **dados**, não a
**imagem**. Ao abrir o jogo, o resultado era de fato ruim: quadras de
**376 x 376 m** com predios apenas no perimetro, deixando **4,4% de cobertura
construida**. O resto eram terrenos vazios, exatamente o que o jogador relatou.

### Causa raiz

| Item | Antes | Depois |
|---|---|---|
| Espacamento das ruas | 400 m | **120 m** |
| Quadra mediana | 141.828 m2 | **10.056 m2 (100 x 100 m)** |
| Lotes por quadra | 25 (so no anel) | **19 lotes preenchendo a quadra** |
| **Cobertura construida** | **4,4%** | **44,0%** |
| Cruzamentos | 476 | **4.760** |
| Predios | 10.182 | **85.748** |
| Spawn | na praia, longe de tudo | **no centro urbano** |

### O que foi acrescentado

- **Hierarquia viaria** com 4 niveis: rodovia, **via arterial (26 m)**,
  avenida (18 m), rua de bairro (9,5 m), com mao unica nas ruas.
- **8 estilos arquitetonicos** por regiao: `tower` (centro), `shopfront`
  (comercio de rua com toldo), `apartment`, `house`, `terrace` (casas
  geminadas), `warehouse` (galpoes), `pavilion` e `church`.
- **Detalhes que distinguem os estilos** (renderizados por MultiMesh):
  telhado ceramico nas casas, toldo nas lojas, caixa d'agua nos sobrados,
  chamine no industrial e torre nas igrejas.
- **Mobiliario urbano**: postes de luz com braco sobre a via, **semaforos**
  nos cruzamentos sinalizados, placas e lixeiras.
- **Relevo e vegetacao**: 12 morros (nas franjas e quadras de expansao) e
  cerca de 1.000 arvores.
- **Minimapa**: corrigida a **seta invertida** (a camera do SubViewport
  olhava para tras) e adicionados **3 niveis de zoom** (Rua / Bairro /
  Cidade) com bussola.

### Desempenho (o ponto delicado)

A cidade ficou 8x mais densa, entao foi preciso otimizar:

| Metrica | Antes | Depois |
|---|---|---|
| Geracao total | 17.080 ms | **758 ms** (22x mais rapido) |
| Frame (centro) | - | **16,5 ms (~60 FPS)** |
| Draw calls | 117 | 282 |
| Instancias de mobiliario | 48.662 (mapa inteiro) | **319 (por chunk)** |

Os dois gargalos eram algoritmos O(n^2): o posicionador de POIs varria 85 mil
predios por tentativa (8,3 s) e o grafo viario procurava vizinhos em todos os
nos (6,0 s). Ambos passaram a usar indice pre-computado.

### Bug do minimapa (relatado)

A camera do SubViewport girava `-heading` enquanto o desenho 2D girava
`-heading`: o mapa mostrava **o que ficava atras** do personagem, entao a seta
(que aponta para cima = frente) parecia invertida. Corrigido para `+heading`
nos dois, e verificado por teste: um ponto 100 m a frente projeta dy = -52
(acima da seta).

### Novos testes de regressao

`validate_city.gd` passou de 76 para **82 verificacoes**, incluindo:
cobertura construida > 25%, nenhuma quadra > 260 m, malha com > 1.500
cruzamentos, quarteirao mediano entre 60 e 200 m, ao menos 6 estilos
arquitetonicos e spawn cercado por cidade.

---

## Revisão 4 — Escala compacta 300 x 300 m (mapa resumido)

### Por que mudar

O mapa de 10.000 x 8.000 m (80 km²) era correto em escala metropolitana, mas
inviável de percorrer e de avaliar a pé. A Revisão 4 reduz a cidade para
**300 x 300 m (9 hectares)**, mantendo **todos** os sistemas já existentes em
versão resumida — nada foi removido do código.

### O que continua presente

| Sistema | Como ficou na escala 300 m |
|---|---|
| Malha viária hierárquica | 7 classes (rodovia, arterial, avenida, comercial, rua, residencial, acesso), grade de **36 m** |
| Litoral | praia de **7 m** + mar de **63 m** (proporção 9:1 preservada) |
| Rio | 10 m de largura, sinuoso, cortando a cidade com **5 pontes** |
| 9 tipos de bairro | todos os 9 garantidos (CBD, comercial, alto/médio/popular, industrial, lazer, subúrbio, expansão) |
| Construções | ~160 prédios, 6 estilos arquitetônicos, lotes de 7–12 m |
| Mobiliário urbano | postes, semáforos, placas, lixeiras (espaçamento 22–120 m) |
| Viaduto, rotatória, trevos | presentes, redimensionados |
| Tráfego e pedestres | 16 veículos, 22 pedestres |
| Ciclo dia/noite | completo |
| Minimapa + GPS | 3 níveis de zoom (120/300/420 m) e rotas reais |
| Natação | preservada (mar fundo, faixa rasa, rio atravessável) |
| Relevo | morros nas franjas e parques, escalados |

### Como reverter para a metrópole

Todos os números de escala vivem em `resources/city/city_config.tres` e nas
constantes de layout de cada módulo (todas comentadas). Subir `extent_x` /
`extent_z` e reescalar `STREET_STEP`, larguras de via, perfis de lote, litoral
e rio devolve a cidade grande — a arquitetura não muda.

### Bugs reais encontrados e corrigidos nesta revisão

1. **Faixa rasa duplicada por chunk** — a faixa de água rasa era calculada a
   partir do pedaço de mar de *cada* chunk, criando uma "prainha" com colisão
   solta a cada 60 m no meio do oceano. Agora vem do retângulo global em
   `data.coast`, recortado por chunk.
2. **Rampas do viaduto invadiam a praia e o mar** — a rampa ia até x = 106
   (mar começa em x = 87), bloqueando a faixa rasa. Agora o tabuleiro é
   calculado a partir de `land_rect`, com as rampas inteiras em terra.
3. **Pontes cobriam o rio inteiro** — com vias a cada 36 m, toda travessia
   ganhava ponte e o leito nunca era alcançável. Agora há um vão mínimo de
   46 m entre pontes, e as vias sem ponte são **aparadas na margem**.
4. **Regiões raras desapareciam** — `_ensure_all_kinds_present` roubava a
   única quadra de outro tipo raro e `_apply_viaduct_zone` rodava depois,
   apagando CBD e Subúrbio. Ordem corrigida e proteção contra roubo.
5. **Rio não chegava ao fim do mapa** — o passo fixo da linha d'água parava
   antes da borda; agora há um ponto final forçado no limite.

### Testes

As 4 suítes continuam verdes: **25 + 67 + 82 + 59 = 233 verificações**. Os
limiares que eram absolutos de metrópole passaram a ser derivados da
`CityConfig`, então a mesma suíte valida qualquer escala.

---

## Limitações (próximas etapas)

- **Tráfego, veículos e pedestres** não implementados (a malha viária já expõe
  faixas, mão única e velocidade de projeto).
- **Interiores** de estabelecimentos, portas, NPCs e compra/venda: apenas a
  arquitetura de dados está pronta.
- **Occlusion culling**: o `OccluderInstance3D` estático é criado, mas o
  Compatibility não exibe o buffer de oclusão; o ganho real vem de streaming
  + HLOD. Em cenas abertas o ganho de oclusão é pequeno por natureza.
- **Save/carregamento** completo do jogo: o relógio já expõe
  `DayNightCycle.to_dict()` / `from_dict()` para ser persistido quando o
  sistema de save existir.
- **Rampas do viaduto**: a colisão é aproximada por degraus (funcional, não
  geometricamente exata).
- **Rio e mar**: sem natação. Hoje a água é rasa e transitável a pé; quem
  afunda em mar aberto é resgatado para a praia. Correnteza, reflexos e
  navegação ficam para um módulo futuro.
- **Save/carregamento** da cidade (os dados já são serializáveis).
- **Streaming** com orçamento por frame, mas sem *background loading* de thread.
- Cidade gerada em ~827 ms na inicialização; aceitável, mas pode ir para uma
  tela de carregamento em versões maiores.

---

## Sobre direitos autorais

Sem assets, nomes, personagens, marcas ou código de terceiros. Geometria,
shaders, nomes de estabelecimentos e código são originais. GTA San Andreas,
GTA IV, GTA V e GTA VI foram usados apenas como **referência de sensação
urbana**, sem copiar mapas, modelos, identidade visual ou elementos
proprietários.