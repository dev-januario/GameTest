# Tasks

## 1. Linha de base e ferramentas

- [x] 1.1 Criar `tools/capture_maps.gd` (precisa de display) com os enquadramentos: minimapa no meio da avenida olhando para leste e para norte, no cruzamento, na borda do cenário, com rota ativa até a Praça Norte (andando e parado) e o mapa completo (M) com e sem rota. Rodar sobre o código atual e verificar que as imagens "antes" saem em `docs/capturas/mapas/antes/`.
- [x] 1.2 Criar `tools/validate_maps.gd` (headless) e incluí-lo em `run_tests.sh` como suíte própria ("Validação dos mapas"). Começar com as checagens que já valem hoje (minimapa no HUD, ancorado embaixo à esquerda, `MinimapViewport` próprio com `own_world_3d`) e verificar que `./run_tests.sh` passa.

## 2. Paleta compartilhada

- [x] 2.1 Criar `scripts/map/map_style.gd` (`class_name MapStyle`, D1) com as cores, as larguras de via por classe, a largura mínima em tela e os helpers de desenho de marcador (pino de destino, ponto roxo com seta) que recebem um `CanvasItem`. Em `validate_maps.gd`, checar que as larguras crescem com a importância da classe (rodovia/arterial ≥ avenida > rua > residencial/acesso) e que as cores de terra, quadra, parque, água e via são distintas. Verificar que a suíte passa.

## 3. Mundo simplificado do minimapa

- [x] 3.1 Escrever em `validate_maps.gd` as checagens do mundo do minimapa: só camadas simplificadas (sem calçada, faixa, árvore, poste, semáforo ou prédio), todos os materiais sem luz e sem sombra, número de nós de desenho fixo (não cresce com vias/quadras), contorno de via abaixo do preenchimento, e cores vindas de `MapStyle`. Verificar que as que dependem da nova paleta/contorno falham.
- [x] 3.2 Reescrever `minimap_proxy_builder.gd` (D3, D5): paleta de `MapStyle`, vias em duas camadas (contorno + preenchimento) com larguras por classe, ordem de camadas do design e um shader `spatial` unshaded compartilhado com esmaecimento por distância até a cor de fundo (uniforms de início/fim). Verificar que as checagens de 3.1 passam.

## 4. Minimapa retangular e inclinado

- [x] 4.1 Escrever em `validate_maps.gd` as checagens de forma e câmera: retângulo com razão 1,5–1,7, cerca de 288×180 na base 1280×720, a ≤ 32 px da esquerda e de baixo; câmera em perspectiva com inclinação entre 45° e 65°; jogador projetado no terço inferior e centralizado (±4 px); ruas convergem (largura projetada da avenida menor no alto do quadro do que perto do jogador). Verificar que falham com o minimapa circular.
- [x] 4.2 Em `HUD.tscn`, redimensionar o nó `Minimap` para o retângulo e reposicionar `GpsInfo` acima dele sem sobrepor; em `minimap.gd`, trocar a máscara circular por `TextureRect` sem máscara + `Frame` com borda dupla (D4), ajustar o tamanho do `SubViewport` à escala do conteúdo, configurar o `Environment` (fundo na cor da terra, sem céu, sem névoa) e apagar `shaders/minimap_mask.gdshader`. Verificar com `validate_project.gd` e com a checagem de forma de 4.1.
- [x] 4.3 Implementar a câmera inclinada (D2) que segue o yaw da câmera do jogo, com fallback para o yaw do `Visual` quando não houver câmera ativa. Verificar que as checagens de câmera e convergência de 4.1 passam e, em `validate_maps.gd`, que girar só o `Visual` não muda o yaw da câmera do minimapa e girar a câmera do jogo muda.
- [x] 4.4 Implementar o zoom por velocidade (D8) e remover `cycle_zoom`, `zoom_name` e o rótulo de zoom. Verificar em `validate_maps.gd` que, simulando a velocidade de corrida por 2 s, o fator de zoom sobe de forma gradual (sem salto maior que 10% por frame a 60 Hz) e volta ao parar; confirmar com `grep` que não sobrou chamada a `cycle_zoom`.
- [x] 4.5 Trocar `_world_to_minimap()` por projeção via `unproject_position` com corte pelo retângulo (D7) e redesenhar os badges de POI em pé com tamanho constante. Verificar em `validate_maps.gd` que a Praça Norte à frente cai dentro do quadro e que um ponto atrás da câmera é descartado.
- [x] 4.6 Desenhar o marcador "N" sobre a moldura (D7). Verificar em `validate_maps.gd` que, com a câmera virada para norte, leste e sul, o "N" fica na borda de cima (centralizado), na esquerda e na de baixo, respectivamente, e nunca sobre a caixa de distância.

## 5. Rota, jogador, balões e distância

- [x] 5.1 Em `gps_router.gd` (D9), gravar o id da via de cada trecho da rota e adicionar `remaining_distance(player_xz)` e `road_names_ahead(player_xz, count)`, além da função de formatação ("850 m", "12,9 km"). Em `validate_maps.gd`, verificar: andar 100 m ao longo da rota reduz a distância em 100 ± 2 m; 12 940 m formata como "12,9 km" e 850 m como "850 m"; numa rota avenida → rua, os nomes retornados são "Avenida Principal" e "Rua Residencial".
- [x] 5.2 Criar a fita da rota (preenchimento roxo + contorno) e o halo do jogador como malhas no chão do mundo do minimapa (D6), reconstruindo a fita só quando a rota muda e recortando o trecho já percorrido. Verificar em `validate_maps.gd` que a fita existe só com rota ativa, que não é reconstruída a cada frame sem mudança de rota, e que o halo segue o jogador no chão.
- [x] 5.3 Desenhar no overlay o ponto roxo com seta (ângulo = yaw do personagem − yaw da câmera), o pino de destino, os balões roxos da rua atual e da próxima (sem sobreposição, dentro do quadro) e a distância no canto superior esquerdo só com rota ativa. Verificar em `validate_maps.gd` que os retângulos dos balões não se sobrepõem nem cobrem o jogador, que ficam dentro do quadro, e que sem rota não há balão nem distância.
- [x] 5.4 Atualizar os comentários de `hud.gd` e o cabeçalho de `minimap.gd` (não é mais circular) e rodar `tools/capture_maps.gd` para `docs/capturas/mapas/depois/`. Verificar nas capturas: retângulo com moldura dupla, horizonte suave sem céu, nada de calçada/faixa/árvore, rota roxa no chão estreitando com a distância, balões legíveis, distância no canto e o "N" na moldura. Mostrar as capturas ao usuário para ajustar inclinação, FOV e cores.

## 6. Mapa completo no mesmo estilo

- [x] 6.1 Escrever em `validate_maps.gd` as checagens do mapa completo: usa as cores de `MapStyle` (mesma cor do minimapa para terra, quadra, parque, água e via), não pinta distritos, rota e jogador em roxo, e rótulos de rua não se sobrepõem entre si nem aos badges. Verificar que as que dependem do novo estilo falham.
- [x] 6.2 Em `full_map.gd` (D10), trocar a paleta pela de `MapStyle`, desenhar vias em contorno + preenchimento com larguras por classe escaladas pelo zoom, remover as cores de distrito (mantendo os nomes), desenhar a rota roxa com contorno, o pino e o ponto roxo com os helpers compartilhados e escrever os nomes das ruas ao longo das vias (nunca de cabeça para baixo, só quando cabem). Verificar que as checagens de 6.1 passam e que abrir com M, zoom, seleção de POI, "definir destino", legenda, barra de escala e agrupamento continuam funcionando (itens já existentes em `validate_project.gd` passam).
- [x] 6.3 Atualizar a legenda do mapa completo, se ela mostrar cores de rota/jogador ou distritos, e rodar `tools/capture_maps.gd` para o mapa completo. Verificar nas capturas que "Avenida Principal" e "Rua Residencial" aparecem ao longo das vias e que as cores batem com as do minimapa.

## 7. Integração

- [x] 7.1 Rodar `./run_tests.sh` completo e verificar que todas as suítes passam (incluindo "Validação dos mapas").
- [x] 7.2 Jogar o cenário pelo `run_game.sh`: definir destino pelo mapa completo, andar até a Praça Norte e girar a câmera. Verificar que a rota aparece nos dois mapas, que o minimapa gira com a câmera e não com o corpo, que a distância cai até sumir ao chegar, e que o minimapa some com o mapa aberto e volta atualizado ao fechar.

## 8. Ajustes após o primeiro teste em jogo

- [x] 8.1 Canteiro central: gravar `median` (m) na avenida do cenário, gerar as faixas do canteiro (interrompidas onde outra via cruza) no mundo do minimapa e no mapa completo. Verificar em `validate_maps.gd` que a avenida tem duas faixas de canteiro, uma de cada lado do cruzamento, e nenhuma sobre a rua.
- [x] 8.2 Ícone do jogador: aviãozinho roxo estilo Telegram, com contorno branco e ≥ 20 px, nos dois mapas. Verificar em `validate_maps.gd` o tamanho do polígono e que o nariz aponta para a frente do personagem (leste → direita no mapa completo).
- [x] 8.3 Rota a partir do jogador: a linha sai da posição do jogador, segue paralela à via do jogador até a próxima curva e é recalculada quando ele se afasta > 20 m. Verificar em `validate_maps.gd` que o primeiro ponto desenhado é o jogador, que não há volta para trás nem diagonal atravessando a avenida, e que afastar 25 m gera uma rota nova.
- [x] 8.4 Pino de destino em gota com contorno branco, ≥ 24 px de altura no minimapa (maior no mapa completo). Verificar a altura em `validate_maps.gd` e nas capturas.
- [x] 8.5 Imagem do minimapa com 85% de opacidade (marcadores, textos e moldura opacos). Verificar em `validate_maps.gd` e nas capturas; rodar `./run_tests.sh` e refazer as capturas em `docs/capturas/mapas/depois/`.

## 9. Segundo teste em jogo: horizonte, vias, GPS e nomes

- [x] 9.1 Aviãozinho simétrico (espelhado no eixo nariz–cauda) e câmera mais "horizonte" (inclinação 28°–40°, campo de visão menor, alcance e esmaecimento recalculados). Verificar em `validate_maps.gd` a simetria do polígono, a inclinação e a convergência (no quinto superior do quadro a rua tem ≤ metade da largura que tem junto ao jogador).
- [x] 9.2 Vias só onde existem: estender as pontas apenas onde encontram outra via, nos dois mapas. Verificar em `validate_maps.gd` que a avenida termina em x = ±50 e a rua em z = ±46, e que o cruzamento continua cheio.
- [x] 9.3 GPS pela pista: rota sai do ponto do jogador na via para o lado que chega antes; na avenida dividida a linha corre na pista (do jogador ou a da direita), nunca no canteiro. Verificar em `validate_maps.gd` com o jogador perto da ponta leste (sem desvio para trás) e que nenhum trecho ao longo da avenida fica a menos de meio canteiro do eixo.
- [x] 9.4 Nomes de rua escritos no asfalto (deitados no chão, cinza bem claro, com siglas, nunca de cabeça para baixo, fora do canteiro) no minimapa, sem balões; mapa completo com as mesmas siglas e cor, evitando o canteiro. Verificar em `validate_maps.gd` os textos, a orientação após girar 180°, a posição fora do canteiro e a ausência de balões.
- [x] 9.5 Câmera com o jogador visto a ~35° do chão (inclinação ≤ 30°) e aviãozinho deitado no chão, em perspectiva. Verificar em `validate_maps.gd` o ângulo, o achatamento e as asas maiores perto da câmera.
- [x] 9.6 Rodar `./run_tests.sh` e refazer as capturas em `docs/capturas/mapas/depois/`.

## Workflow follow-up

- Arquivar a change depois que o usuário aprovar as capturas e o teste em jogo.
