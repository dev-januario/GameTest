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

Capturas do depois: `docs/capturas/arvores/depois/` (mesmos enquadramentos do
antes, mais `vento_a`, `vento_b` e `vento_diff`).

### O que mudou

- **Cinco espécies**, escolhidas a partir das fotos de referência do usuário:
  - árvore redonda verde (`rounded`);
  - ipê-rosa (`pink_bloom`), com a copa inteira florida;
  - árvore de cachos amarelos (`yellow_bloom`), com 45% dos cachos em flor
    pendurada;
  - palmeira alta e fina, tipo jerivá (`palm_tall`);
  - palmeira baixa e grossa, tipo fênix (`palm_short`).
- **Forma:**
  - tronco afunilado com galhos primários e secundários;
  - copa feita de cartões de folha recortados (textura procedural com alfa),
    não de esferas;
  - as palmeiras têm estipe anelado e frondes arqueadas.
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
| Trees_Trunks | 4.200 | 9.508 (troncos, galhos e estipes) |
| Trees_Crowns_0 | 10.756 | 7.546 (folhas, tom 1) |
| Trees_Crowns_1 | 15.200 | 7.386 (folhas, tom 2) |
| Trees_Crowns_2 | 12.460 | 8.696 (folhas, tom 3) |
| Trees_Crowns_3 | 12.996 | 7.776 (flores) |
| **Total** | **55.612 (50 árvores)** | **40.912 (44 árvores)** |

- O depois fica em 74% da base, abaixo do teto de 61.173. As árvores
  continuam em 5 malhas.
- Preset baixo: as mesmas 44 árvores com **24.880** triângulos (55% dos cachos
  de folha, a mesma semente).

### Contagem por área e espécie

| Área | palm_tall | palm_short | rounded | pink_bloom | yellow_bloom | Total |
|---|---|---|---|---|---|---|
| Canteiro | 5 | – | 5 | – | – | 10 |
| Praças | 6 | – | – | – | – | 6 |
| Quintais | – | – | 6 | 4 | 3 | 13 |
| Parques | 1 | 4 | 2 | 4 | 4 | 15 |
| **Total** | 12 | 4 | 13 | 8 | 7 | **44** |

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
  tempestade diferem em 41.824 pixels, concentrados nas copas e nas frondes.
  Fora delas só aparece ruído fraco das sombras das nuvens.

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
  15%, por isso `BASE_PRIMS` **não foi recalibrado** e aguarda essa decisão.

### Nota de processo

As checagens das tarefas 3.x foram escritas **depois** da implementação, e não
antes dela como as tarefas pediam. Por isso não foi verificado que elas
falhavam com as árvores antigas. A cobertura está na suíte (itens 47–55x de
`validate_scenario`, 12a–12b de `validate_scenario_runtime` e 60c de
`validate_atmosphere`).
