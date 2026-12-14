# Proposal

## Why

A interface do jogo mistura estilos: a HUD tem painéis azul-acinzentados com
textos creme, verde e laranja soltos; a tela de carregamento tem outro azul;
o minimapa e o mapa completo (M) são claros, com moldura escura; e a HUD do mapa
recém-criada usa preto com amarelo. Não há uma identidade única. O usuário
escolheu uma: **preto** com **roxo, laranja e azul claro** como cores de
detalhe. Depois de ver a primeira versão (tudo preto), o usuário pediu uma
**mistura**: o mapa e o menu do mapa voltam a ser claros (parques verdes, vias
claras), e o preto fica na HUD sobre o jogo e na tela de carregamento.

## What Changes

- Nova **paleta única** de interface: preto nas superfícies sobre o jogo e três
  acentos com papéis fixos: **roxo** = rota, caminho e navegação; **laranja** =
  ação e destaque (seleção, destino, chamada do cartão); **azul** = informação
  (títulos, distâncias, jogador no mapa).
- HUD do jogo (hora, GPS, avisos, debug) e tela de carregamento: **pretas**, com os
  acentos.
- Mapa, minimapa e **menu do mapa claros**: terra, quadras, parques verdes, água
  azul e vias brancas como antes; painéis brancos com texto escuro; rota roxa,
  pino do destino laranja, jogador azul; teclas de dica em cápsula escura (o
  laranja fica só nas ações).
- Ícones de lugar em três cores (roxo, laranja, azul) sobre disco branco.
- Todas as telas leem as cores de **um único lugar** (`UiTheme`).
- **BREAKING (visual)**: some o amarelo da HUD do mapa e as cores antigas da HUD do
  jogo; o jogador no mapa deixa de ser roxo.

## Capabilities

### New Capabilities
- `ui-theme`: paleta única da interface (preto + roxo, laranja e azul claro),
  papéis de cada cor, contraste mínimo e a regra de que toda tela de interface
  lê as cores de um só lugar.

### Modified Capabilities
- `minimap`: o jogador passa a ser um aviãozinho azul (a rota continua roxa e o
  destino laranja).

## Impact

- Novo `scripts/core/ui_theme.gd` (cores, estilos e `Theme` do jogo);
  `scripts/map/map_style.gd` passa a derivar tudo dele.
- `scenes/main/HUD.tscn` (estilos e cores embutidos), `scripts/core/hud.gd`,
  `scripts/core/loading_screen.gd`, `scripts/map/minimap.gd`,
  `scripts/map/full_map.gd` (constantes `HUD_*`), `scripts/map/poi_icons.gd` e
  `resources/city/establishment_defs.gd` (cores por categoria → três acentos).
- `tools/validate_maps.gd` (verificações de cor), capturas de tela e README.
- Não muda geometria, câmera, GPS nem comportamento do mapa; sem dependências novas.
