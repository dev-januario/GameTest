# Design

## Context

Ver proposal.md (Why) e os specs `world-map` e `map-waypoint` para o
comportamento exigido. Estado atual que molda a abordagem:

- `scripts/map/full_map.gd` (~1130 linhas) monta um `PanelContainer` branco a 90%
  da tela com `HBoxContainer`: Área A (mapa em um `Control` "Canvas" que desenha
  tudo via `_draw_map`) + barra lateral (info do POI, botões, legenda).
  O Canvas só trata scroll e clique esquerdo (`_on_canvas_input`) e redesenha
  a 10 Hz.
- Todo o desenho do mapa (ilha, praia, vias, ferrovias, regiões, rótulos de rua,
  POIs, cluster, jogador, escala) já usa `MapStyle` e `_world_to_screen` /
  `_screen_to_world`; esse código é reaproveitado.
- O HUD (`scripts/core/hud.gd`) é a única autoridade de entrada: o mapa só emite
  `opened`/`closed`/`destination_requested(poi)`/`route_cleared`. Esc/M são
  tratados em `_unhandled_input` do HUD antes do mapa.
- `GpsRouter.set_destination(from, target)` usa só `target["pos"]` e
  `target["name"]`; já aceita um dicionário sem POI.
- `tools/validate_maps.gd` testa o mapa por chamadas diretas a métodos
  (`select_poi`, `_on_dest_pressed`, `street_labels`).

## Goals / Non-Goals

**Goals:**
- Mapa em tela cheia que se opera quase só com o mouse, com HUD flutuante mínimo.
- Reaproveitar o desenho existente; trocar layout, entrada e sobreposições.
- Interações testáveis em headless chamando os mesmos métodos que o `_gui_input`
  chama (arrastar, clicar, hover, filtros), sem depender de mouse real.

**Non-Goals:**
- Não muda a paleta, o norte para cima, o minimapa, o roteamento nem o grafo de vias.
- Sem pesquisa por texto, camadas de terreno, marcadores múltiplos, fast travel
  ou rotas alternativas (ficam como possíveis evoluções).
- Sem gamepad nesta mudança.

## Decisions

### D1. Alternativas de interface avaliadas (a imagem de referência)

A imagem enviada (mapa em tela cheia, chip de destino no topo, cartão junto ao
ícone, filtros embaixo à esquerda e barra de dicas) é **uma boa base e é
adotada**, com ajustes:

| Opção | Como é | Veredito |
|---|---|---|
| A. Painel lateral (atual) | Mapa pequeno + sidebar + botões | Rejeitada: rouba espaço, depende de botões |
| B. Tela cheia + HUD flutuante (imagem) | Mapa edge-to-edge, cartão contextual, chips | **Escolhida**, é o modelo do GTA V/IV |
| C. B + menu de pausa com abas (GTA V completo) | Abas, lista de locais, legenda em página | Rejeitada agora: escopo grande; o jogo não tem pausa/abas |
| D. Estilo GTA San Andreas puro | Mapa cru, só waypoint e legenda no canto | Parcial: adotamos o waypoint livre e a legenda em forma de filtros |

Ajustes sobre a imagem: (1) o cartão se posiciona **onde há espaço** (não fixo
embaixo à direita) e tem linha-guia até o ícone; (2) o cartão também é clicável
para confirmar, não só o ícone; (3) clique em terreno livre marca o destino
(waypoint do GTA), coisa que a imagem não mostra; (4) a barra de dicas fica
sempre visível e discreta (evita estado escondido); (5) a legenda lateral vira os filtros.

### D2. Estrutura: `Control` raiz tela cheia + Canvas + camada de HUD

Um único `Control` tela cheia (`PRESET_FULL_RECT`, `MOUSE_FILTER_STOP`) com:
`Canvas` (desenha o mapa e os ícones, recebe a entrada) e `HudLayer` (filhos
`Control` pequenos ancorados em cantos: título, chip de destino, zoom/fechar,
chips de filtro, escala, barra de dicas). A HUD usa `MOUSE_FILTER_STOP` só nos
elementos clicáveis (chips, fechar, cartão) e `IGNORE` no resto, para que arrastar
sobre áreas vazias da HUD ainda mova o mapa. `_map_rect` passa a ser o
viewport inteiro. Alternativa: desenhar tudo no Canvas com `draw_*`; rejeitada
porque chips, hover e acessibilidade ficam mais simples com `Control`s.

### D3. Entrada: uma pequena máquina de estados no Canvas

Estados: `IDLE`, `PRESSED(pos, button)`, `DRAGGING`. Pressionar guarda a posição;
mover além de 5 px (limiar `DRAG_THRESHOLD`) entra em `DRAGGING` e aplica
`_view_center -= delta / px_per_m` com `_clamp_view()`; soltar em `PRESSED`
(sem arrastar) é um **clique**. Isso separa clique de arrasto sem timers.
Inércia: ao soltar em `DRAGGING`, guarda a velocidade das últimas amostras e a
decai exponencialmente em `_process` (`INERTIA_DECAY`), cancelada por novo
clique/scroll. Botão direito: `route_cleared` imediato. Hover: `_hover_item`
recalculado em `InputEventMouseMotion` (usa o mesmo teste de `_select_at`).
Zoom suave: `_zoom_target` e `_zoom` interpolados em `_process` mantendo o
ponto-âncora; scroll e +/− só mudam o alvo.

### D4. Cartão do POI

`CalloutCard` é um `PanelContainer` filho da HUD, posicionado por uma função
pura `card_rect(icon_pos, card_size, map_rect, avoid: Array[Rect2]) -> Rect2`
que testa os quatro lados do ícone (direita-abaixo primeiro) e escolhe o
primeiro que cabe sem cobrir o ícone, o jogador ou a HUD; senão, o de maior
área visível. A linha-guia é desenhada pelo Canvas (ou por uma `Line2D`) do ícone
até a borda mais próxima do cartão. Distância/tempo: `GpsRouter` ganha uma
consulta `preview(from, target) -> {distance_m, walk_seconds, via_road}` que
roda o A* existente **sem** ativar a rota (não altera `route`).
Tempo a pé = distância / `WALK_SPEED` (1,4 m/s, constante em `MapStyle`).

### D5. Destino livre

`destination_requested(poi)` passa a aceitar um dicionário sintético
`{pos: Vector3, name: "Destino marcado", subtitle: "perto da Av. X", free: true}`
montado por `full_map` ao clicar em terra livre. Terra livre = ponto dentro do
polígono da ilha (`_data.island`) e fora de `water`/`river`. A rua citada vem de
`RoadGraph.nearest_road`. Sem novo sinal: o HUD continua chamando
`_gps.set_destination`. A rota já usa o nó mais próximo como meta, o que dá
"rota até a via mais próxima" sem mudar o roteador. O pin do minimapa já desenha o
alvo da rota, então nada muda lá.

### D6. Filtros em lugar de legenda

`_hidden_categories: Dictionary` filtra `_rebuild_poi_items` (e os clusters).
Os chips são gerados de `_registry.categories_present()` com `PoiIcons.draw_badge`
(mesmo ícone da legenda atual). O destino ativo e o POI selecionado são
desenhados fora do filtro. Resetado em `open()`.

### D7. Esc em duas etapas

O HUD hoje fecha o mapa em Esc/M. O mapa ganha `handle_cancel() -> bool`
(retorna `true` se fechou o cartão). O HUD chama primeiro `handle_cancel()` e só
fecha o mapa se retornar `false`; M continua fechando sempre.

### D8. Migração dos testes

`select_poi`, `_on_dest_pressed` e `street_labels` continuam existindo como API
de teste (o primeiro seleciona e abre o cartão; `confirm_destination()`
substitui `_on_dest_pressed`). `validate_maps.gd` migra para
`confirm_destination()` e ganha testes de arrasto, clique, hover, filtros,
waypoint livre, Esc em duas etapas e sobreposição da HUD.

## Risks / Trade-offs

- [Clique acidental marca destino ao tentar arrastar] → limiar de 5 px e clique
  só no soltar; o destino anterior é substituído (não acumulado) e o botão direito
  desfaz.
- [Mapa em tela cheia esconde o jogo e o minimapa] → já era assim; Esc/M fecham;
  o jogador continua congelado como hoje (o HUD aplica o estado).
- [Redesenho a 10 Hz fica travado ao arrastar/zoom suave] → durante
  arrasto, inércia e zoom animado, `queue_redraw` roda por quadro; o custo é o
  mesmo desenho 2D atual, em cena de 100×100 m. Cidade legada de 25 km²: ainda
  coberta pelo mesmo caminho de desenho; medir o tempo de quadro na validação.
- [Cartão cobrir HUD/ícones em telas pequenas] → `card_rect` com lista `avoid`
  e teste em 1280×720 e 960×540.
- [Reescrita grande de `full_map.gd`] → reaproveitar `_draw_*` intactos e
  mexer em camadas, mantendo cada etapa executável e coberta por teste.
- [`BREAKING`: some a barra lateral] → decisão do usuário; a informação que ela
  trazia vai para o cartão e para os filtros.

## Migration Plan

Sem dados persistidos. Implementar em etapas que mantêm o mapa funcionando
(layout → entrada → cartão → destino livre → filtros → HUD/Esc → testes).
Reversão: `git revert` do commit; nenhuma mudança de formato de dados.

## Open Questions

- Atalho para centralizar no jogador: espaço e `C` são suficientes ou prefere
  outra tecla? (não muda specs; é só uma constante)
