# Tasks

## 1. Linha de base

- [x] 1.1 Medir o custo real das árvores atuais (soma de `index_count/3` ou `vertex_count/3` das 5 malhas `Trees_*`) e registrar o valor em `docs/RELATORIO-arvores.md`. Verificar que bate com ~55.612 tri; se divergir, usar o valor medido como base do teto de 110%.
- [x] 1.2 Rodar `tools/capture_trees.gd` (criar a ferramenta com os enquadramentos de D9: rua, canteiro, quintal com porta, parque, praça, vista de cima, noite) sobre as árvores atuais para ter o "antes". Verificar que as imagens saem em `docs/capturas/arvores/antes/`.

## 2. Registro dos lotes e regras de posição

- [x] 2.1 Escrever primeiro, em `tools/validate_scenario.gd`, as checagens de posicionamento do spec: corredor da porta livre (≥ 1,0 m), garagem e rampa livres, no máximo uma árvore por quintal, copa a ≥ 0,45 m dos prédios, a ≥ 0,5 m de luminárias e de cabeças e braços de semáforo, troncos a ≥ 1,6 m dos postes, espaçamento ≥ 0,7 × soma dos raios, nenhuma folha sobre a pista. Verificar que as que dependem do novo posicionamento falham e que as demais continuam passando.
- [x] 2.2 Em `_build_houses`, gravar por lote `door_x`, o retângulo da garagem e da rampa, a fachada e a borda da calçada, sem mudar o rng das casas. Verificar que as casas geradas são idênticas (mesmas posições e malhas) às de antes.
- [x] 2.3 Implementar os filtros comuns e as regras de quintal, canteiro e parque de D6 (incluindo encolher a copa até −20% antes de descartar). Verificar que as checagens de 2.1 passam e registrar no relatório quantas árvores ficaram por área; se algum trecho de rua ficar sem nenhuma árvore, parar e mostrar ao usuário antes de afrouxar a regra.

## 3. Gerador de árvores

- [x] 3.1 Escrever as checagens de forma e tamanho: tronco com galhos sob a copa, copa feita de cartões de folha (não esferas), as cinco espécies, ≥ 2 ipês-rosa e ≥ 2 de cachos amarelos, palmeiras sem galhos e com ≥ 12 frondes, vizinhas diferentes, alturas por área (canteiro 6,0–10,4 m, quintal 4,2–8,1 m, parque/praça 6,8–13,8 m, palmeira baixa 4,7–7,5 m), altura ≥ 3× a do jogador e fuste limpo ≥ 2,4 m sobre calçada, ciclovia, caminho e rampa. Verificar que falham com as árvores atuais.
- [x] 3.2 Criar `scripts/scenario/tree_generator.gd` (D1/D2): tronco afunilado e curvo, galhos primários e secundários em tubos, cachos de cartões cruzados com normais esféricas misturadas, determinístico por semente, com as três espécies. Verificar com um teste que a mesma semente gera os mesmos vértices duas vezes e que cada árvore fica perto de ~1.150 tri no preset alto.
- [x] 3.3 Gerar em `TextureFactory` as texturas `leaf_cluster` (RGBA com recorte) e de casca, e criar no `ScenarioKit` os materiais de casca e das quatro copas (três verdes e o amarelo). Verificar que as texturas têm canal alfa com regiões transparentes e que os quatro tons são distintos.
- [x] 3.4 Trocar a montagem em `scenario_builder.gd` para usar o gerador, emitindo malhas não indexadas com os nomes `Trees_Trunks` e `Trees_Crowns_0..3`. Verificar que as checagens de 3.1 passam, que `validate_atmosphere` (59–60b) e o item 55 de `validate_scenario` continuam passando e atualizar os itens 47–55 que mudaram de sentido.

- [x] 3.5 Trocar as espécies pelas das fotos de referência do usuário (D2): verde redonda, ipê-rosa, verde com cachos amarelos, jerivá e fênix. Inclui frondes de palmeira, texturas `palm_frond` e `palm_trunk`, seleção de tom e textura por UV2 e as flores em `Trees_Crowns_3`. Verificar nas capturas que as cinco espécies aparecem e que as checagens de 3.1 (atualizadas para as palmeiras) passam.

## 4. Vento

- [x] 4.1 Escrever as checagens de vento: todo vértice de árvore tem `COLOR` com peso de balanço 0 na base do tronco e crescente com a altura, folhas com peso de tremor > 0, fases diferentes entre árvores vizinhas, e o deslocamento calculado (mesma fórmula do shader, replicada no teste) dá 1–5 cm no topo com vento 0 e até ~25 cm com tempestade. Verificar que falham antes da implementação.
- [x] 4.2 Criar `shaders/tree_wind.gdshaderinc`, `shaders/tree_bark.gdshader` e `shaders/tree_leaves.gdshader` (D3/D4) e gravar os pesos em `COLOR` no gerador. Verificar que as checagens de 4.1 passam e que os shaders compilam sem erro no log do Godot.
- [x] 4.3 Expor o vento atual na atmosfera (sinal ou getter) e fazer o `ScenarioWorld` repassá-lo suavizado ao uniform das árvores. Verificar com um item novo em `validate_atmosphere` que trocar de céu limpo para tempestade aumenta o vento das árvores sem salto (variação por frame limitada).

## 5. Colisão

- [x] 5.1 Escrever as checagens: toda árvore tem uma caixa de colisão no tronco, com ≥ 2,5 m de altura (em `validate_scenario`), e o jogador que anda contra um tronco do canteiro é bloqueado (em `validate_scenario_runtime`). Verificar que falham antes da implementação.
- [x] 5.2 Adicionar `_add_collision_box` em cada tronco (D5). Verificar que as checagens de 5.1 passam e que os testes de caminhada no canteiro e na calçada (itens 3–11 do runtime) continuam passando.

## 6. Custo e preset de detalhe

- [x] 6.1 Escrever as checagens de custo: no máximo 5 malhas de árvore, triângulos reais ≤ 110% da base de 1.1, e o preset baixo mantém as mesmas árvores nos mesmos lugares com menos triângulos. Verificar que passam (ou falham pelo motivo certo) contra a implementação de 3.4.
- [x] 6.2 Implementar o preset baixo (D7) no gerador. Verificar que as checagens de 6.1 passam com `tree_detail` 0 e 1 e que `set_tree_detail()` em runtime troca o detalhe sem mudar posições.
- [x] 6.3 Rodar `tools/measure_scenario_cost.gd`. Se o total do cenário subir até 15% sobre a base atual (202 malhas, 38.523 tri), atualizar `BASE_PRIMS` com comentário explicando a mudança de métrica; se subir mais, **parar e perguntar ao usuário** antes de recalibrar. Verificar que o gate fica verde.

## 7. Evidências e relatório

- [x] 7.1 Rodar `tools/capture_trees.gd` com as árvores novas (mesmos enquadramentos de 1.2, mais dois quadros com vento) em `docs/capturas/arvores/depois/` e inspecionar as imagens: nenhuma árvore em frente a porta ou garagem, copas sem tocar luminárias e semáforos, silhueta de galhos e folhas legível a 1,7 m. Verificar que a diferença entre os dois quadros de vento aparece só nas copas.
- [x] 7.2 Completar `docs/RELATORIO-arvores.md` com antes/depois, custos medidos, contagem por área e espécie e os valores finais de brisa e tempestade. Verificar que os números do relatório batem com a saída dos testes.

## 8. Integração

- [x] 8.1 Rodar `./run_tests.sh` e verificar que as 8 suítes estão verdes.
- [x] 8.2 Rodar `openspec validate improve-urban-trees --strict` e verificar que passa.

## 9. Revisão do formato com fotos do usuário

- [x] 9.1 Refazer a copa das árvores de folha (D1): tronco curto com bifurcação em V, galhos grossos, secundários e raminhos levando a tufos separados numa cúpula mais larga que alta. Verificar nas capturas de retrato que a copa lê como "conjunto de galhos e tufos" e não como bola.
- [x] 9.2 Aproximar a fênix da foto (D1): estipe fino e curvo com textura de losangos, coroa com 56+ frondes, frondes velhas pendentes, lado da fronde fixo. Verificar no retrato da fênix.
- [x] 9.3 Escrever as checagens 55y (tufos separados na ponta de galhos), 55z (copa de parque ≥ 1,25× mais larga que alta, bifurcação ≤ 30% da altura) e 55c2 (fênix fina, curva, ≥ 40 frondes, pendentes). Verificar que passam. *Nota:* escritas depois do código; o limite de 1,25× foi escolhido para reprovar as copas antigas (~1,14×).
- [x] 9.4 Recapturar `docs/capturas/arvores/depois/` (com os novos `retrato_*`), atualizar `docs/RELATORIO-arvores.md` (custos e contagens) e rodar `./run_tests.sh` com as 8 suítes verdes.
- [x] 9.5 Trocar a árvore de cachos amarelos pendentes por um ipê-amarelo todo florido, a pedido do usuário (foto de referência). Verificar no retrato `retrato_yellow_bloom` e com a bateria completa.

## Workflow follow-up

- Arquivar a mudança depois da revisão do usuário.
