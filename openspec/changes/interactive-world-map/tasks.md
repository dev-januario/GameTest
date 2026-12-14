# Tasks

## 1. Layout em tela cheia e HUD flutuante

- [x] 1.1 Trocar o painel centralizado + barra lateral por um `Control` tela cheia com `Canvas` e `HudLayer`; `_map_rect` passa a ser a janela inteira. Verificar: abrir o mapa a 1280×720 e 960×540 e conferir (teste + `capture_maps.gd`) que o mapa chega às quatro bordas e não existe barra lateral.
- [x] 1.2 Criar os elementos de HUD nos cantos (bairro, chip de destino, zoom + fechar, escala, barra de dicas CLIQUE/DIREITO/SCROLL/ARRASTAR) em `MapStyle`-paleta. Verificar: teste confirma que nenhum retângulo de HUD se sobrepõe a outro nas duas resoluções.
- [x] 1.3 Remover botões e legenda lateral (`_dest_btn`, `_clear_btn`, `_build_legend`, `_tool_button`). Verificar: `grep` não encontra as referências e `./run_tests.sh` compila o mapa.

## 2. Arrastar, zoom e atalhos

- [x] 2.1 Implementar a máquina de estados de entrada (pressionar/arrastar/clicar com limiar de 5 px, botões esquerdo e do meio) com `_clamp_view()`. Verificar: testes de arrasto (ponto sob o cursor preservado), micro-movimento como clique e limite da cidade.
- [x] 2.2 Adicionar inércia ao soltar o arrasto e zoom suave (`_zoom_target` interpolado) mantendo a âncora no cursor. Verificar: teste do ponto sob o cursor após o zoom, e limites 1×–8×.
- [x] 2.3 Atalhos: `+`/`−`, `Home`, espaço/`C` (centralizar no jogador). Verificar: teste dispara cada tecla e confere `_view_center`/`_zoom`.

## 3. Cartão contextual e hover

- [x] 3.1 Adicionar `GpsRouter.preview(from, target)` (distância, tempo a pé, rua) sem alterar `route`, e a constante de velocidade a pé. Verificar: teste unitário (rota ativa inalterada; 310 m → ~4 min).
- [x] 3.2 Implementar o cartão do POI (`card_rect` puro + linha-guia + CTA "CLIQUE PARA MARCAR O DESTINO"). Verificar: testes de posicionamento perto das quatro bordas (cartão sempre visível, sem cobrir ícone/jogador/HUD).
- [x] 3.3 Hover: ícone destacado com halo + nome e cursor de mão. Verificar: teste chama o tratador de movimento e confere `_hover_item`.
- [x] 3.4 Clicar no cartão ou ícone de novo confirma o destino; clicar no vazio fecha o cartão. Verificar: teste de `confirm_destination()` traça a rota nos dois mapas (substitui `_on_dest_pressed` em `validate_maps.gd`).

## 4. Destino livre (`map-waypoint`)

- [x] 4.1 Clique em terra livre cria o alvo sintético ("Destino marcado", "perto da Av. X"), ignora água/rio, e substitui destino anterior. Verificar: testes dos três cenários de clique (terra, substituição, água).
- [x] 4.2 Chip de destino no topo (distância + tempo a pé, atualizando; escondido sem rota) e botão direito limpando rota e pin nos dois mapas; texto do GPS do HUD usa o nome do destino livre. Verificar: teste com rota ativa, limpar com direito e conferir `gps.is_active() == false`.

## 5. Filtros e fechamento

- [x] 5.1 Chips de filtro por categoria (ícone + nome, escurecidos quando ocultos) substituindo a legenda; destino/seleção sempre visíveis; resetar ao abrir. Verificar: teste esconde "Parque" e confere itens desenhados e o pin do destino.
- [x] 5.2 Esc em duas etapas: `handle_cancel()` no mapa e uso no `hud.gd` antes de fechar; M sempre fecha. Verificar: teste com cartão aberto, Esc duas vezes.

## 6. Documentação e verificação final

- [x] 6.1 Atualizar `README.md`/`docs` com os controles novos do mapa. Verificar: o texto descreve CLIQUE, DIREITO, SCROLL, ARRASTAR, espaço/C, Home e +/−.
- [x] 6.2 Rodar `./run_tests.sh` completo e `tools/capture_maps.gd` e inspecionar as capturas (tela cheia, cartão, filtros, destino livre). Verificar: suíte verde e capturas conferidas contra a imagem de referência.
