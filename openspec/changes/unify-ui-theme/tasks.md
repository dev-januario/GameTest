# Tasks

## 1. Tema único

- [x] 1.1 Criar `scripts/core/ui_theme.gd` (`UiTheme`) com fundo, painel, linha, texto, roxo, laranja e azul claro, helpers de `StyleBoxFlat` e `make_theme()`. Verificar: teste carrega o script e confere as constantes e um `Theme` com estilos de painel, botão e label.
- [x] 1.2 Teste de contraste: texto branco, cinza e cada acento sobre o painel `#101018` ≥ 4,5:1 (luminância relativa WCAG). Verificar: o teste passa; ajustar os tons se falhar.

## 2. Mapas claros com rota roxa, destino laranja e jogador azul

- [x] 2.1 `MapStyle` na paleta clara (terra, quadra, parque verde, água, via branca) com rota roxa forte, pino laranja, jogador azul e moldura original. Verificar: `validate_maps.gd` confere vias brancas, parques verdes e as cores do `UiTheme`.
- [x] 2.2 Aplicar nos dois mapas (materiais do proxy, minimapa e mapa completo). Verificar: capturas de `capture_maps.gd` e teste de que os dois mapas usam as mesmas cores.
- [x] 2.3 Pino do destino laranja e jogador azul claro nos dois mapas. Verificar: teste lê as cores de `MapStyle` e a captura com rota confirma.

## 3. HUD do mapa e ícones

- [x] 3.1 Menu do mapa claro (painéis brancos, texto escuro, barra roxa, distância azul, teclas escuras, chamada laranja) via `UiTheme`. Verificar: teste só com cores do tema e captura do cartão e do chip.
- [x] 3.2 `icon_color` por grupo em roxo, laranja ou azul; disco branco no `PoiIcons`. Verificar: toda categoria cai em um dos três acentos.

## 4. HUD do jogo e carregamento

- [x] 4.1 `HUD.tscn`/`hud.gd`: remover estilos e cores embutidos e aplicar `UiTheme.make_theme()`; GPS roxo, avisos laranja, debug azul claro. Verificar: teste percorre os `Label` e `PanelContainer` da HUD e confirma que só há cores do tema; captura da HUD.
- [x] 4.2 `loading_screen.gd`: fundo preto e textos/progresso nos acentos. Verificar: teste lê as cores do nó de fundo e dos textos.

## 5. Verificação final

- [x] 5.1 Atualizar README com a paleta e os papéis das cores; rodar `./run_tests.sh` completo e `tools/capture_maps.gd`. Verificar: suíte verde e capturas conferidas (mapa, cartão, destino, minimapa, HUD).
