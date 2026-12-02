# MyGameMyLife — Protótipo (Fundação + Movimentação)

Protótipo de mundo aberto 3D, single-player, câmera em terceira pessoa.
**Godot 4.x + GDScript + renderer Compatibility** (roda em PCs básicos).

> **Escopo atual: Prompt 02 — Sistema completo de movimentação humana.**
> A fundação do Prompt 01 (personagem, câmera, mundo, HUD) foi preservada e
> recebeu por cima um sistema modular de movimentação: caminhadas, furtividade,
> agachamento, corrida, resistência, condicionamento físico, pulo, transposição
> de obstáculos, ruído de passos, animação separada da lógica e arena de testes.

---

## Requisitos

- **Godot 4.x** (testado com **4.7.2 stable**).
  - Neste ambiente: `~/.local/share/godot-bin/Godot_v4.7.2-stable_linux.x86_64`.
- Linux, Windows ou macOS. GPU integrada é suficiente (Compatibility / OpenGL).

## Como executar

```bash
./run_game.sh          # abre o jogo (mundo aberto — Main.tscn)
./run_arena.sh         # abre a ARENA DE TESTES de movimentação
./run_tests.sh         # roda TODOS os testes (fundação + movimentação)
./run_game.sh -e       # abre o editor
./run_game.sh --shot   # gera screenshot em /tmp/mygame_shot.png
```

Os scripts procuram o Godot em `$GODOT`, no `PATH` ou no binário local.
Para usar outra versão: `GODOT=/caminho/do/godot ./run_game.sh`.

### Comandos diretos de validação

```bash
godot --headless --path . --editor --quit           # importa e valida o projeto
godot --headless --path . --script tools/validate_project.gd    # fundação
godot --headless --path . --script tools/validate_movement.gd   # movimentação
godot --path .                                       # roda o jogo
```

---

## Controles

| Ação | Tecla |
|------|-------|
| Mover | `W` `A` `S` `D` |
| Correr | `Shift` |
| Agachar | `C` |
| Furtivo | `Ctrl` |
| Caminhada lenta | `Alt` |
| Caminhada rápida | `X` |
| Pular | `Space` |
| Transpor obstáculo | `E` |
| Girar câmera | Mouse |
| Liberar / recapturar cursor | `Esc` / clique |
| Alternar painel de debug | `F1` |

**Combinações de corrida** (todas com `Shift`):
`Shift` = corrida normal · `Shift + Alt` = corrida leve · `Shift + X` = corrida intensa.

Todas as teclas vêm do **Input Map** do projeto (`project.godot`), não estão
espalhadas pelo código. Para remapear, edite em *Project Settings → Input Map*.

---

## Parâmetros de movimentação

Todos centralizados em `resources/movement_config.tres` (classe `MovementConfig`).
Nenhuma velocidade fica hardcoded no código.

| Modalidade | Velocidade |
|---|---|
| Caminhada lenta | 1,2 m/s |
| Caminhada normal | 1,5 m/s |
| Caminhada rápida | 2,2 m/s |
| Caminhada furtiva | 0,8 m/s |
| Caminhada agachada | 1,0 m/s |
| Caminhada agachada rápida | 1,5 m/s |
| Caminhada furtiva agachada | 0,5 m/s |
| Corrida leve | 3,5 m/s |
| Corrida normal | 5,0 m/s |
| Corrida intensa | 6,0 m/s |

Resistência: máximo base 100 (+50 no condicionamento 100) · consumo 2/3/4 pts/s
(leve/normal/intensa) · recuperação 7/s em repouso e 3/s caminhando · atraso de
2 s para começar a regenerar.

Condicionamento: 0–100, ganho com retornos decrescentes. Influencia resistência
máxima, recuperação, velocidade de corrida (até +12%) e custo de escalada
(até -30%).

Transposição: obstáculo baixo até 0,65 m · médio até 1,20 m · alto até 1,80 m.
Tudo configurável.

---

## Estrutura

```
MyGameMyLife/
├── project.godot                       # Cena principal, Input Map, renderer
├── resources/
│   └── movement_config.tres            # Parâmetros de movimentação (fonte única)
├── scenes/
│   ├── main/
│   │   ├── Main.tscn                   # Mundo aberto (World + Player + HUD)
│   │   └── HUD.tscn                    # Cabeçalho + painel de debug (F1)
│   ├── player/
│   │   └── Player.tscn                 # PlayerController + componentes
│   ├── world/
│   │   └── World.tscn                  # Chão, ruas, prédios, luz, ambiente
│   └── testing/
│       └── MovementTestArena.tscn      # Arena de testes (geometria procedural)
├── scripts/
│   ├── core/
│   │   ├── game_info.gd                # Nome/versão/estágio
│   │   └── hud.gd                      # Cabeçalho + debug em tempo real
│   ├── player/
│   │   ├── player_controller.gd        # Orquestra input, física, postura, pulo
│   │   ├── movement_config.gd          # Resource de parâmetros
│   │   ├── movement_state_machine.gd   # Estados e transições
│   │   ├── stamina_component.gd        # Resistência
│   │   ├── conditioning_component.gd   # Condicionamento físico
│   │   ├── obstacle_detector.gd        # Detecção/classificação de obstáculos
│   │   ├── traversal_controller.gd     # Transposição suave (sem teletransporte)
│   │   ├── movement_noise.gd           # Ruído dos passos (sinais p/ NPCs futuros)
│   │   └── player_animation_controller.gd  # Animação separada da lógica
│   └── testing/
│       └── movement_test_arena.gd      # Constrói a arena por código
└── tools/
    ├── validate_project.gd             # Testes da fundação
    ├── validate_movement.gd            # Testes de movimentação (20 itens)
    └── capture_screenshot.gd           # Gera PNG do jogo
```

---

## Arquitetura (por que assim)

- **`MovementConfig` (Resource)** — fonte única de todos os parâmetros. Trocar
  valores = editar um arquivo (ou o `.tres` no inspector).
- **Componentes pequenos e independentes** — resistência, condicionamento,
  ruído, detecção e transposição não se conhecem entre si. O
  `PlayerController` orquestra. Sem dependências circulares.
- **Lógica de animação separada** — `PlayerAnimationController` recebe o estado
  e decide como representar. Se houver `AnimationPlayer`/`AnimationTree` com
  animações reais, ele as toca; senão anima proceduralmente o boneco
  provisório. O personagem funciona sem assets.
- **Sem teletransporte em animações** — a transposição interpola o corpo ao
  longo de uma trajetória validada (agarrar → suspender → apoiar → passar).
- **Sinais para o futuro** — `noise_emitted`, `traversal_*`, `stamina_changed`,
  etc. permitem plugar polícia/NPCs/combate sem mexer na movimentação.
- **Desempenho** — raycasts de detecção limitados a ~8×/s; `move_and_slide`
  único por frame; nenhum cálculo pesado por frame.

### APIs para integrações futuras

- `ConditioningComponent.add_exercise(points)` — academias/exercícios aumentam
  o condicionamento.
- `MovementNoise.noise_emitted(intensity, position, kind)` — NPCs escutam.
- `PlayerController.request_jump()`, `request_traversal()`,
  `reset_movement_state()`, `force_crouch()` — controle programático.

---

## Validação

```bash
./run_tests.sh
```

Executa dois conjuntos em física real (headless):

**Fundação** — cena principal, renderer, colisões, HUD, repouso no chão,
deslocamento e bloqueio por prédio.

**Movimentação (20 itens)** — caminhada normal/lenta/rápida/furtiva/agachada/
furtiva-agachada, corrida, consumo e recuperação de resistência, exaustão,
evolução do condicionamento, pulo parado/em movimento, aterrissagem,
transposição baixa/média, escalada alta, bloqueio de obstáculo impossível,
movimento sob teto baixo, rampas e escadas.

Saída esperada: `RESULTADO: TODOS OS TESTES PASSARAM` nos dois conjuntos.

### Checklist manual (o que só você pode confirmar)

1. **Mouse gira a câmera** suavemente; `Esc` libera e clique recaptura.
2. **Câmera não atravessa paredes** (SpringArm).
3. **O personagem vira** para a direção em que anda.
4. **Membros animam** ao caminhar/correr; agachar abaixa o boneco.
5. **`F1`** alterna o painel de debug (velocidade, resistência, etc.).
6. **`E`** diante dos obstáculos baixo/médio/alto dispara a transposição;
   diante da parede alta, é recusado.
7. **`C`** sob o teto baixo não permite levantar.
8. **Framerate estável** (monitor com `F3` → 60 FPS).

---

## Sobre direitos autorais

Este projeto **não usa nenhum asset, nome, personagem, mapa, música ou código
de terceiros**. Tudo é geometria primitiva e código original.

---

## Próximos passos (não implementados)

Interação (raycast + portas), inventário/dinheiro/lojas, veículos, polícia,
NPCs com rotina, save e exportação. O sistema de ruído já expõe sinais prontos
para a futura IA de NPCs.
