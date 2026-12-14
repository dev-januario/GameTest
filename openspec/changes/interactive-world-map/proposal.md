# Proposal

## Why

O mapa completo (tecla M) hoje é um painel com barra lateral: para fazer qualquer
coisa o jogador precisa de botões ("Definir como destino GPS", "Limpar rota",
"Fechar (M)"), e o mapa em si só responde a scroll e clique esquerdo em um ícone.
Não dá para arrastar, não dá para marcar um ponto qualquer, não há informação ao
passar o mouse. Jogos como GTA San Andreas, GTA IV e GTA V tratam o mapa como a
própria interface: mapa em tela cheia, interações diretas (arrastar, clicar
para marcar, botão direito para limpar) e informação contextual sobre o mapa. O
mapa deve ficar assim, mantendo a identidade visual limpa que o minimapa e o
mapa já compartilham.

## What Changes

- O mapa passa a ocupar a **tela inteira** (sem painel branco centralizado e sem
  barra lateral); o jogo some por trás, o minimapa continua oculto como hoje.
- **Interação direta** no mapa, sem depender de botões:
  - arrastar com o botão esquerdo (ou do meio) move o mapa, com inércia leve;
  - scroll dá zoom ancorado no cursor (já existe) e passa a ter zoom suave;
  - clicar num ícone abre um **cartão de informações junto ao ícone** (nome,
    categoria, distância e tempo a pé, nome da rua pela qual a rota segue) com a
    ação "clique para marcar o destino";
  - clicar em qualquer ponto do mapa **marca um destino** ali (pin do usuário,
    como o waypoint do GTA), e a rota é traçada até a via mais próxima;
  - botão direito limpa o destino/rota;
  - passar o mouse sobre um ícone o destaca e mostra o nome.
- Teclas de apoio: **espaço/C** centraliza no jogador, **+/−** e **Home** dão
  zoom/reenquadramento, **Esc/M** fecham (como hoje).
- **HUD flutuante** sobre o mapa, mínimo e discreto: nome do bairro no canto
  superior esquerdo, chip de destino GPS (distância e tempo a pé) no topo, nível de
  zoom e botão de fechar no canto superior direito, filtros de categoria como
  chips na parte inferior esquerda, escala no canto inferior direito e uma
  **barra de dicas de controles** na parte inferior (CLIQUE / DIREITO / SCROLL /
  ARRASTAR).
- **Filtros por categoria** (substituem a legenda lateral): chips liga/desliga que
  mostram ou escondem os ícones daquela categoria; a legenda é o próprio filtro.
- Estilo e paleta do `MapStyle` **não mudam**; o mapa continua norte para cima,
  sem calçadas, árvores ou construções.
- **BREAKING (interface do mapa)**: somem a barra lateral, o botão "Definir como
  destino GPS", o botão "Limpar rota" e a legenda lateral; o destino agora pode ser
  um ponto qualquer (não só um POI).

## Capabilities

### New Capabilities
- `map-waypoint`: destino livre marcado pelo jogador em qualquer ponto do mapa
  (pin do usuário, rota até a via mais próxima, distância e tempo estimados,
  remoção), independente de existir um POI no local.

### Modified Capabilities
- `world-map`: layout em tela cheia com HUD flutuante, interação direta
  (arrastar, clicar, botão direito, atalhos de teclado), cartão de informações
  contextual, filtros por categoria e barra de dicas, no lugar da barra lateral
  e dos botões; substitui o requisito "Full map interaction is unchanged".

## Impact

- `scripts/map/full_map.gd` (reescrita de layout/entrada; desenho do mapa em si
  reaproveitado), `scripts/map/map_style.gd` (cores/helpers do HUD e do pin do
  destino livre).
- `scripts/map/gps_router.gd`: aceitar alvo sem POI (nome gerado a partir da rua)
  e expor tempo a pé estimado; `scripts/core/hud.gd`: sinal de destino livre,
  `Esc` com o cartão aberto fecha o cartão antes do mapa.
- `tools/validate_maps.gd` e `run_tests.sh`: novos testes de interação; as
  verificações antigas que usam `_on_dest_pressed` precisam migrar.
- Sem novas dependências e sem mudanças no minimapa, exceto exibir o pin do
  destino livre pelo mesmo caminho do destino atual.
