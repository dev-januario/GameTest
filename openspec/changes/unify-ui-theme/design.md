# Design

## Context

Ver proposal.md (Why) e os specs `ui-theme`, `minimap` e `world-map`. Estado atual
das cores, espalhadas em cinco lugares:

- `scenes/main/HUD.tscn`: `StyleBoxFlat` embutidos (painéis `Color(0.05,0.06,0.08)`,
  borda verde `#40997A` no debug) e `theme_override_colors` por label (creme,
  laranja-claro, azul-claro, verde).
- `scripts/core/loading_screen.gd`: fundo e textos próprios (azul-acinzentado).
- `scripts/map/map_style.gd`: paleta **clara** compartilhada por minimapa e mapa
  completo (`LAND`, `BLOCK`, `PARK`, `WATER`, `ROAD_*`, `ROUTE`, `PLAYER`, `HALO`,
  `FRAME_*`, `READOUT_*`, `STREET_LABEL`...), lida por `minimap.gd`,
  `minimap_proxy_builder.gd` (materiais do mundo do minimapa) e `full_map.gd`.
- `scripts/map/full_map.gd`: constantes `HUD_*` (preto + amarelo) criadas na change
  `interactive-world-map`.
- `resources/city/establishment_defs.gd`: uma cor por categoria (`icon_color`),
  usada por `poi_icons.gd`, chips e cartão.

## Goals / Non-Goals

**Goals:** uma fonte única de cores (`UiTheme`); papéis fixos por cor; mapas
escuros legíveis; contraste verificável por teste.

**Non-Goals:** não muda layout, fontes, geometria, câmera, GPS nem o mundo 3D
(céu, luz, materiais da cena); não cria temas alternativos (claro/escuro) nem
opção de troca em jogo.

## Decisions

### D1. Paleta

| Papel | Cor | Uso |
|---|---|---|
| Fundo escuro | `#07070B` / painel `#101018` | HUD do jogo, carregamento |
| Papel / tinta | `#FFFFFF` / `#14141C`, apoio `#5B6472`, linha `#C3CBD8` | menu do mapa |
| **Roxo** | `#A06BFF` (sobre escuro), `#7B2FF7` (sobre claro) | rota, navegação |
| **Laranja** | `#FF8A1F` | ação, seleção, pino do destino (preenchimento) |
| **Azul** | `#6EC8FF` (sobre escuro), `#0B74C9` (sobre claro) | informação, jogador no mapa |

O contraste de cada texto sobre seu painel (≥ 4,5:1) é verificado por teste. O
laranja nunca é texto fino sobre branco (2,4:1); aparece como cápsula com texto
escuro (7,8:1). Revisão: a primeira versão era toda preta e o usuário pediu uma
mistura; o mapa voltou aos tons claros e o preto ficou nas telas sobre o jogo.

### D2. Fonte única: `UiTheme`

`scripts/core/ui_theme.gd` (`class_name UiTheme`) com as constantes, helpers de
estilo e `make_theme()`. `MapStyle` referencia `UiTheme` nas cores de rota,
destino e jogador; as cores de terra, quadra, parque, água e via ficam no
`MapStyle` (paleta clara original). `full_map.gd` usa `UiTheme.PAPER/INK/...`.

### D3. HUD e tela de carregamento

`HUD.tscn` sem cores embutidas; `hud.gd` aplica `UiTheme.make_theme()` e os papéis
(GPS roxo, aviso laranja, debug/relógio azul). `loading_screen.gd` usa as mesmas
constantes.

### D4. Menu do mapa claro

Painéis brancos (95%) com borda fina, texto escuro, barra roxa no título, chip do
destino com base roxa, distância em azul, teclas de dica em cápsula escura e
chamada do cartão em cápsula laranja com texto escuro. Chips de filtro brancos
com ícone na cor do grupo.

### D5. Ícones de lugar em três cores

`EstablishmentDefs.icon_color(cat)` devolve roxo forte, laranja ou azul forte por
grupo (laranja: comida, combustível, comércio; azul: saúde, transporte, serviços,
natureza; roxo: moda, beleza, lazer). Disco branco com anel e glifo na cor.

### D6. Jogador no mapa

Azul forte com contorno branco (a rota é roxa e o pino laranja); halo branco.

## Risks / Trade-offs

- [Cor da categoria deixa de distinguir tipos] → o glifo continua distinguindo; o
  cartão e os chips mostram o nome.
- [Muitas telas editadas] → cada grupo de tarefas entrega uma tela com teste e
  captura; tudo atrás de `UiTheme`, então reverter é trocar valores.

## Migration Plan

Sem dados persistidos. Ordem: `UiTheme` → mapas → ícones → HUD/carregamento →
testes/capturas. Reversão: `git revert`.

## Open Questions

- Tons finais de roxo/laranja/azul (D1) e do mapa (D4): ajustados nas capturas,
  sem mudar specs.
