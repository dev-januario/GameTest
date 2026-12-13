# Relatório — árvores urbanas (`improve-urban-trees`)

## Linha de base (antes da mudança)

Medido com `tools/capture_trees.gd` (triângulos reais via `Mesh.get_faces()`,
que expande malhas indexadas):

| Malha | Triângulos |
|---|---|
| Trees_Trunks | 4.200 |
| Trees_Crowns_0 | 10.756 |
| Trees_Crowns_1 | 15.200 |
| Trees_Crowns_2 | 12.460 |
| Trees_Crowns_3 | 12.996 |
| **Total (50 árvores, 5 malhas)** | **55.612** |

Teto da mudança (spec "Tree drawing cost stays bounded"): 110% de 55.612 =
**61.173 triângulos** no preset alto.

Capturas do antes: `docs/capturas/arvores/antes/`.

## Depois

Capturas do depois: `docs/capturas/arvores/depois/`. São os mesmos
enquadramentos do antes, mais `vento_a`, `vento_b`, `vento_diff` e os retratos
`retrato_*` (uma fênix e uma árvore de cada espécie de copa, de perto).

### O que mudou

- **Cinco espécies**, escolhidas a partir das fotos de referência do usuário:
  - árvore verde de copa larga (`rounded`);
  - ipê-rosa (`pink_bloom`), com a copa inteira florida;
  - ipê-amarelo (`yellow_bloom`), com a copa inteira florida (na primeira
    versão era uma árvore verde com 45% de cachos amarelos pendentes);
  - palmeira alta e fina, tipo jerivá (`palm_tall`);
  - palmeira baixa, tipo fênix (`palm_short`).
- **Forma das árvores de copa:**
  - tronco curto que bifurca em V em galhos grossos (até 30% da altura);
  - galhos secundários e raminhos levam a tufos de folha separados;
  - os tufos se espalham numa cúpula mais larga que alta (≥ 1,25× nos parques),
    com vãos por onde aparecem galhos e céu;
  - as folhas são cartões recortados (textura procedural com alfa), não
    esferas.
- **Forma das palmeiras:**
  - o jerivá tem estipe anelado e frondes arqueadas;
  - a fênix tem estipe fino e curvo com textura de losangos, uma coroa de 56–60
    frondes e frondes velhas que pendem abaixo do topo do estipe.
- **Altura:** toda árvore tem ≥ 3× a altura do jogador (5,4 m). Fuste limpo de
  ≥ 2,4 m sobre calçada, ciclovia, caminho e rampa.
- **Colisão:** o tronco tem colisão (caixa até 2,6 m acima do chão). O
  jogador para encostado no tronco (teste de runtime 12b: parou em z = −1,55
  com o tronco em −2,10).
- **Posicionamento:**
  - nenhuma árvore fica no corredor da porta (meia-largura 0,7 m) nem no da
    garagem (1,3 m);
  - a copa não invade a pista de rolamento;
  - a copa não toca prédios, luminárias nem semáforos;
  - há espaçamento mínimo entre copas;
  - vizinhas são de espécies diferentes; o canteiro alterna palmeira alta e
    árvore redonda.
- **Vento:**
  - o balanço é calculado no vertex shader (`shaders/tree_wind.gdshaderinc`) e
    cresce com a altura do vértice;
  - as folhas e as frondes também tremulam;
  - cada árvore tem uma fase própria, escolhida para ficar longe da fase das
    vizinhas, então elas não balançam em uníssono;
  - o `AtmosphereController` suaviza a força do vento (no máximo 0,35/s) e a
    repassa aos materiais pelo sinal `wind_changed`.

### Custo medido (preset alto)

| Malha | Antes | Depois |
|---|---|---|
| Trees_Trunks | 4.200 | 13.190 (troncos, galhos, raminhos e estipes) |
| Trees_Crowns_0 | 10.756 | 4.974 (folhas, tom 1) |
| Trees_Crowns_1 | 15.200 | 4.800 (folhas, tom 2) |
| Trees_Crowns_2 | 12.460 | 7.360 (folhas, tom 3) |
| Trees_Crowns_3 | 12.996 | 12.828 (flores rosa e amarelas) |
| **Total** | **55.612 (50 árvores)** | **43.152 (43 árvores)** |

- O depois fica em 78% da base, abaixo do teto de 61.173. As árvores
  continuam em 5 malhas.
- Preset baixo: as mesmas 43 árvores com **28.734** triângulos. Ele usa menos
  cachos por tufo, menos lados nos tubos e menos segmentos nas frondes, com a
  mesma semente.

### Contagem por área e espécie

| Área | palm_tall | palm_short | rounded | pink_bloom | yellow_bloom | Total |
|---|---|---|---|---|---|---|
| Canteiro | 5 | – | 5 | – | – | 10 |
| Praças | 6 | – | – | – | – | 6 |
| Quintais | – | – | 5 | 7 | 2 | 14 |
| Parques | 1 | 3 | 1 | 5 | 3 | 13 |
| **Total** | 12 | 3 | 11 | 12 | 5 | **43** |

### Vento: valores finais

| Parâmetro | Valor |
|---|---|
| Deslocamento máximo, brisa (tempo limpo, `wind` = 0,12) | 0,028 m numa árvore de 9 m |
| Deslocamento máximo, tempestade (`wind` = 0,8) | 0,20 m numa árvore de 9 m |
| Escala por altura | linear com a altura (referência 9 m), limitada a 1,25× |
| Movimento lateral | 25% do balanço principal |
| Tremor das folhas | 0,006 m (calmo) a 0,03 m (tempestade) |
| Suavização da força | `WIND_RATE` = 0,35 por segundo |

- O shader e o gêmeo em GDScript (`TreeGenerator.max_offset`) usam as mesmas
  constantes. O teste 55u compara as duas listas por regex.
- Na captura `vento_diff`, os quadros com 0,6 s de diferença sob vento de
  tempestade diferem em 62.460 pixels, concentrados nas copas e nas frondes.
  Fora delas só aparece ruído fraco das sombras das nuvens.

### Revisão do formato (fotos do usuário)

Depois da primeira versão, o usuário enviou uma foto de ipê amarelo e outra de
fênix e apontou dois problemas:

- as árvores de copa tinham tronco alto e terminavam numa "bola padronizada";
- a fênix precisava ficar mais parecida com a foto.

Mudanças nas árvores de copa:

- O gerador agora sorteia primeiro os centros dos tufos, numa cúpula larga de
  topo achatado e com distância mínima entre eles. Depois abre o tronco em
  4–5 galhos grossos em V e liga cada tufo ao galho mais próximo, por
  secundários e raminhos.
- O líder central alto saiu. As espécies verde e amarela ganharam um líder
  curto que leva folha ao topo.
- O raio nominal da copa subiu de 0,36–0,42 h para 0,54–0,58 h. Os tufos e os
  cartões crescem com a copa.
- Nos quintais a copa nominal fica em no máximo 2,75 m, porque o entorno já
  corta nesse valor. Sem esse limite, o corte abaixo de 80% tirava a árvore de
  5 lotes.

Mudanças na fênix:

- Estipe fino (raio 0,16 m + 0,008 × h, antes 0,30 m + 0,01 × h), curvo em "S"
  e com textura nova de losangos.
- Coroa de 56–60 frondes (antes 34–36): as novas sobem, e as velhas saem mais
  abaixo na coroa e pendem.
- Defeito corrigido: frondes que passavam da vertical viravam fitas finas,
  porque o lado da tira vinha da tangente local, que inverte nesse ponto. Agora
  o lado é fixo pela direção da fronde.

Ipê-amarelo: a pedido do usuário, a espécie `yellow_bloom` deixou de ser
verde com cachos pendentes e virou ipê-amarelo todo florido, como na foto. As
flores usam os mesmos cachos de cartões do ipê-rosa, com o tom amarelo do
shader. O total de triângulos não mudou, porque o sorteio é o mesmo e só os
cachos passaram de folha para flor.

Custo e testes:

- O custo passou de 40.912 para 43.152 triângulos. Os raminhos aumentaram a
  malha da casca e as folhas diminuíram.
- Checagens novas: 55y (tufos separados, cada um na ponta de um galho), 55z
  (copa de parque ≥ 1,25× mais larga que alta, bifurcação ≤ 30% da altura) e
  55c2 (fênix fina e curva, ≥ 40 frondes, frondes pendentes).
- Também foram escritas depois do código. O limite de 1,25× do 55z foi
  escolhido porque as copas antigas, elipsoides, davam cerca de 1,14× e seriam
  reprovadas.

### Ajustes feitos durante a implementação

- **Praças:**
  - as palmeiras das praças ficam a |z| = 48,4. A margem de borda do mapa caiu
    de HALF − 2 para HALF − 1,2 para que elas coubessem;
  - a copa nominal delas usa a mesma faixa estreita do canteiro (2,3–2,6 m),
    porque a praça fica a 2,4 m do fim do asfalto;
  - sem esses dois ajustes a praça ficava sem árvores. O teste 53a (árvores em
    todas as áreas) foi criado para pegar esse caso.
- **Palmeira baixa:** a altura mínima de 5,4 m exigiu subir o ponto das frondes
  (o topo do estipe passou de h − 2,5 para h − 1,8).
- **Flores:** os tons ficaram mais claros e as flores recebem mais
  translucidez que as folhas, porque o rosa saía cor de vinho e o amarelo,
  apagado.

### Gate de custo do cenário (`tools/measure_scenario_cost.gd`)

- O gate reporta **67.679 triângulos contra a base de 35.493 (+90,7%)**.
- Isso é um efeito da métrica, não um aumento real de custo:
  - o gate conta `vértices ÷ 3`;
  - as copas antigas eram malhas indexadas, contadas como ~11.756
    triângulos quando na verdade tinham 51.412;
  - as malhas novas não são indexadas (cartões com alfa), então o gate agora
    conta os triângulos reais.
- O custo real da cena caiu de ~82.379 para 67.679 triângulos.
- A tarefa 6.3 pede para parar e consultar o usuário quando o aumento passa de
  15%. Com a aprovação do usuário, `BASE_PRIMS` foi recalibrado de 35.493 para
  **67.679**, com um comentário no script explicando a mudança de métrica. O
  gate voltou a dar OK: 202 malhas e +0,0% de triângulos.
- Depois da revisão do formato, o gate mede **69.919 triângulos (+3,3% sobre
  67.679)**, dentro da tolerância de 10%. Não houve nova recalibração.

### Nota de processo

As checagens das tarefas 3.x foram escritas **depois** da implementação, e não
antes dela como as tarefas pediam. Por isso não foi verificado que elas
falhavam com as árvores antigas. A cobertura está na suíte (itens 47–55x de
`validate_scenario`, 12a–12b de `validate_scenario_runtime` e 60c de
`validate_atmosphere`).
