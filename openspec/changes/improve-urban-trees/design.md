# Design

## Context

Ver `proposal.md` (Why) para a motivação e `specs/urban-trees/spec.md` para os
requisitos. Estado atual que molda a solução:

- As 50 árvores (ornamental 27, slim 5, round 11, tall 7) são montadas em
  `scenario_builder.gd` com `ScenarioMesh`. Os troncos são cilindros e as copas
  são aglomerados de esferas deformadas (`blob_organic`). Tudo vai para 5 malhas:
  `Trees_Trunks` (4.200 tri) e `Trees_Crowns_0..3` (10.756 / 15.200 / 12.460 /
  12.996). O custo real é de **55.612 triângulos**.
- As copas usam `commit_smooth` (malha indexada). `tools/measure_scenario_cost.gd`
  conta vértices/3 dos arrays de superfície e por isso **subconta** as copas: a
  base atual do gate (202 malhas, 38.523 tri) não reflete o custo real.
- Não há colisão nas árvores.
- A árvore de quintal sai de um rng próprio (semente 77113). A porta (`door_x` em
  ±(w/2−1,2)) e a garagem (55% dos lotes, ±(w/2−1,8), largura 2,7, rampa ±1,3 até
  a calçada) saem de outro rng e não ficam registradas. Por isso hoje é impossível
  evitar a porta.
- Lotes: nas ruas têm 11,3 m de frente (casa de 9,7 m), na avenida 14 m;
  `FRONT_YARD` 4 m, `HOUSE_DEPTH` 8 m.
- Canteiro central da avenida: calçada central |z| < 1,2, gramado de 1,2 a 3,0,
  ciclovia de 3,0 a 4,6, pista a partir de 4,6. As árvores ficam em z = ±2,1,
  alternadas, em |x| ∈ {12, 21, 30, 39, 47}; os postes do canteiro ficam em
  |x| ∈ {17, 26, 35, 44}.
- `tree_detail` (0/1) é aplicado em runtime por `set_tree_detail()`, que
  reconstrói só a vegetação. `ScenarioWorld._initial_tree_detail()` devolve 1.
- A atmosfera já expõe `wind` (0..1) por tipo de clima, mas só as nuvens o usam.
  `ScenarioWorld` já repassa estado da atmosfera aos materiais
  (`_on_wetness_changed`).

## Goals / Non-Goals

**Goals:**
- Um gerador de árvores procedural e determinístico (mesma semente, mesma árvore),
  com silhueta de galhos e cachos de folhas, que caiba no orçamento atual.
- Vento inteiramente na GPU (vertex shader), sem custo por frame na CPU além de
  um uniform.
- Posicionamento baseado em dados registrados (porta, garagem, mobiliário), não
  em sorteio cego.

**Non-Goals:**
- Árvores com física, quebra de galhos ou queda de folhas.
- LOD por distância, impostores ou billboards distantes (o cenário é pequeno; o
  preset de detalhe basta).
- Sombras de copa de alta qualidade ou oclusão de ambiente das folhas.
- Mudar a quantidade ou a distribuição dos parques; a mudança só reposiciona e
  filtra os candidatos existentes.
- Colisão das copas ou de galhos.

## Decisions

### D1. Gerador próprio em `tree_generator.gd`

Nova classe estática `TreeGenerator` (`scripts/scenario/tree_generator.gd`). Ela
recebe a `spec` da árvore (espécie, altura, raio da copa, clear, semente, giro,
fase) e o nível de detalhe, e devolve superfícies próprias (`TreeGenerator.Surf`,
com posição, normal, UV, UV2 e cor por vértice) em vez de usar `ScenarioMesh`,
que não grava cor por vértice. Ela emite:

**Árvores de copa** (verde, ipê-rosa e ipê-amarelo):
1. **Tufos**: os centros são sorteados primeiro, numa cúpula que é larga já
   embaixo, atinge a largura máxima a 32% da altura da copa e tem ombro cheio
   e topo achatado. Ficam na casca externa, com distância mínima de 1,35× o
   raio do tufo entre eles; esses são os vãos da copa. O número de tufos
   cresce com o raio da copa (18–36).
2. **Tronco**: curto. Bifurca a ~75% do clear (1,7 m ou mais) e é levemente
   inclinado, com raiz alargada.
3. **Galhos grossos**: 4–5 saem da bifurcação abertos em V. As espécies verde
   e o ipê-amarelo têm mais um líder curto que leva folha ao topo.
4. **Secundários e raminhos**: cada tufo pega o galho grosso mais próximo, e
   os tufos de um galho se repartem em até 3 secundários. Do secundário sai um
   raminho até cada tufo. Os tubos têm 6, 4 e 3 lados (4, 3 e 3 no preset
   baixo).
5. **Cachos**: cada tufo é um punhado de 3–7 cachos de três cartões cruzados
   (0,85–1,75 m) com textura RGBA recortada por alfa. Copas pequenas recebem
   menos cachos por tufo, para que os tufos não se fundam numa bola.

Essa ordem (tufos primeiro, galhos depois) veio da revisão com a foto do ipê
amarelo. A primeira versão espalhava cachos por um elipsoide cheio, com um
líder alto no meio, e lia como "bola padronizada num tronco alto".

**Palmeiras** (alta e baixa):
1. **Estipe**: tubo sem galhos. No jerivá é quase cilíndrico e levemente curvo.
   Na fênix (foto de referência do usuário) é fino (raio 0,16 m + 0,008 × h),
   curvo em "S" suave e alarga na cabeça das bases das folhas. A fênix usa
   uma textura própria de losangos (`TextureFactory.phoenix_trunk()`,
   UV2.y = 2 no shader da casca).
2. **Folhas (frondes)**: 20–22 no jerivá e 56–60 na fênix. Cada uma é uma tira
   em "V" raso ao longo de uma curva arqueada, com textura de folíolos
   recortados por alfa. O lado da tira é fixo pela direção da fronde, para que
   as frondes pendentes não virem fitas ao passar da vertical. Na fênix as
   frondes novas sobem quase retas e as velhas saem mais abaixo na coroa e
   pendem abaixo do topo do estipe. O estipe vai até h − (subida das frondes),
   então o topo das frondes coincide com a altura sorteada.

As normais dos cartões são misturadas (~70%) com a normal esférica a partir do
centro da copa, para que a iluminação leia como volume e não como placas.

*Alternativas*: esferas deformadas melhoradas (continuam lendo como bolhas);
modelos importados (.glb) (dependência de assets externos, sem variação por
semente); `MultiMesh` com poucos modelos-base (repetição visível e o vento por
árvore fica mais difícil). O gerador mantém a variedade e o controle de custo.

**Estimativa**: 700–1.300 tri por árvore no preset alto; o preset baixo usa
menos lados nos tubos, ~55% dos cachos e frondes com menos segmentos. Com ~40
árvores o total fica abaixo do teto de 61.173 (110% de 55.612).

### D2. Espécies e alturas

Cinco espécies, a partir das fotos de referência do usuário (só forma e cor):

| Espécie | Inspiração | Onde | Altura | Copa |
|---|---|---|---|---|
| `rounded` | oiti | canteiro, quintais e parques | 7–9 m (canteiro), 5–7 m (quintal), 8–12 m (parque) | verde, densa, cúpula larga (raio 0,54 h) |
| `pink_bloom` | ipê-rosa | quintais e parques | idem | vaso aberto, toda em flor rosa, galhos visíveis (raio 0,58 h) |
| `yellow_bloom` | ipê-amarelo | quintais e parques | idem | toda em flor amarela, galhos visíveis (raio 0,56 h) |
| `palm_tall` | jerivá | canteiro, praças e parques | 8,5–10 m (canteiro), 9–12 m | estipe fino, frondes arqueadas |
| `palm_short` | fênix | só parques | 5,5–6,5 m | estipe fino e curvo em losangos, coroa densa de frondes pendentes |

Nos quintais a copa nominal fica em no máximo 2,75 m. Entre a árvore e a
fachada só há ~2,4 m, então uma copa nominal maior seria sempre cortada abaixo
de 80% e o lote ficaria sem árvore.

No canteiro, jerivás e árvores verdes se alternam. A palmeira baixa só fica nos
parques, porque suas frondes descem abaixo de 2,4 m e não podem ficar sobre
calçada. Se o sorteio deixar menos de duas árvores de uma das floradas, o
construtor converte árvores verdes de quintal ou parque até chegar a duas.

A altura sorteada fica dentro de ±15% da faixa (é o que o spec verifica). O raio
do tronco e da copa escala com a altura. No canteiro, o raio da copa é limitado
para não passar da pista (ver D6).

### D3. Malhas e materiais

O número de malhas não muda: `Trees_Trunks` (casca e estipes) e
`Trees_Crowns_0..3` (três tons de verde e uma malha de flores). Os nomes são
mantidos de propósito, porque `validate_atmosphere` (itens 59–60b) e
`validate_scenario` (item 55) os procuram.

Para caber em 5 malhas com mais espécies, cada vértice leva em UV2:
- `x` = tom da flor (0 = tom do material, 1 = amarelo, 2 = rosa);
- `y` = textura (0 = cacho de folhas, 1 = fronde de palmeira; na casca,
  0 = casca fissurada, 1 = estipe anelado).

As frondes vão para as malhas verdes e as flores (rosa e amarela) para
`Trees_Crowns_3`.

As novas malhas são **não indexadas**, para que a métrica do gate passe a contar
o custo real das árvores (ver D8).

Materiais: dois `ShaderMaterial` novos, `shaders/tree_bark.gdshader` e
`shaders/tree_leaves.gdshader`, que incluem `shaders/tree_wind.gdshaderinc`. As
texturas `leaf_cluster`, `palm_frond`, `bark` e `palm_trunk` são geradas em
`TextureFactory` (as de folha em RGBA com recorte). O `ScenarioKit` cria os
materiais e aplica o tom de cada uma das quatro copas. As folhas usam
`cull_disabled` e um leve brilho de translucidez no verso.

*Alternativa*: `StandardMaterial3D` com `vertex` fixo (não permite o vento sem
shader próprio).

### D4. Vento no vertex shader

Cada vértice leva, em `COLOR`:
- `r`: peso de balanço (0 na base do tronco, cresce com a altura ao quadrado e
  com a distância ao eixo nos galhos);
- `g`: fase da árvore (derivada da semente, 0..1);
- `b`: peso de tremor (1 nas folhas, 0 na casca).

O shader soma um balanço lento (duas senoides de frequências não múltiplas,
~0,3 e ~0,47 Hz, na direção do vento) e, para as folhas, um tremor rápido de
pequena amplitude. A amplitude é `mix(breeze, storm, wind_eff)`, com
`breeze` = 3 cm e `storm` = 25 cm no topo de uma árvore de 9 m, escalados pela
altura.

O uniform global de vento é um `global_shader_parameter` `tree_wind` (ou, se o
projeto não usar globais, um uniform em cada um dos dois materiais), escrito
pelo `ScenarioWorld` a partir de um novo sinal ou getter da atmosfera
(`wind_changed` / `current_wind()`). O valor é suavizado (lerp de ~2 s) para
não dar trancos nas trocas de clima. `wind_eff = max(wind, 0)`, e a brisa mínima
já está embutida em `breeze`, então árvores nunca ficam paradas.

*Alternativas*: animar nós com `Tween`/`AnimationPlayer` (custo de CPU e quebra
o merge em 5 malhas); vento só nas folhas (o galho parado denuncia o truque).

### D5. Colisão de tronco

Para cada árvore, um `_add_collision_box` (mesmo utilitário das casas e dos
postes) com lado igual ao diâmetro do tronco na base (mín. 0,30 m) e altura de
2,5 m. As copas não colidem.

### D6. Posicionamento

**Registro do lote.** `_build_houses` passa a gravar, por lote, `door_x`, o
retângulo da garagem e da rampa, a face da fachada e a borda da calçada. É o
mesmo rng de hoje, então as casas não mudam.

**Quintal.** No máximo uma árvore por lote, a ~1,0–1,3 m da borda da calçada:
- com garagem: no vão entre o corredor da porta e o corredor da garagem e
  rampa, se o vão tiver espaço para o tronco + 1,0 m de cada lado; senão, o
  lote fica sem árvore;
- sem garagem: no lado oposto ao da porta;
- o raio da copa fica ≤ distância até a fachada − 0,45 m (`TREE_CROWN_MARGIN`);
- o fuste limpo é ≥ 2,4 m quando a copa passa sobre a calçada ou a rampa.

**Canteiro.** Mantém as posições |x| ∈ {12, 21, 30, 39, 47} e z = ±2,1, com
jerivás e árvores verdes alternados. O raio
da copa é ≤ 4,6 − 2,1 − 0,2 = 2,3 m (nunca alcança a pista). O fuste limpo é
≥ 2,4 m sobre a calçada central e a ciclovia.

**Parques e praças.** Os candidatos atuais passam pelos filtros comuns.

**Filtros comuns (todas as árvores):**
- distância ≥ 1,6 m de qualquer poste (`TREE_CLEARANCE_POST`, já existe);
- copa a ≥ 0,5 m da luminária dos postes e da cabeça e do braço dos semáforos
  (`TrafficSignalJunction.head_transforms` e `pole_top_y`), testado em 3D com
  as alturas reais;
- copa a ≥ `TREE_CROWN_MARGIN` dos prédios (`_overlaps_building`);
- distância entre troncos ≥ 0,7 × (soma dos raios das copas).

Quando uma árvore não passa, ela tenta encolher a copa (até −20%) e depois é
descartada. Não é deslocada, para não cair em lugar pior.

**Fase do vento.** Cada árvore escolhe, entre 16 fases, a mais distante das
fases das vizinhas já definidas (até 15 m). Um sorteio puro poderia deixar duas
vizinhas em sincronia.

### D7. Preset de detalhe

`tree_detail` = 0 usa a mesma semente e a mesma posição, com menos lados nos
tubos e ~55% dos cartões (os do miolo saem primeiro). `set_tree_detail()`
continua reconstruindo só a vegetação.

### D8. Gate de custo

O gate passa a medir as árvores de verdade, porque as malhas novas não são
indexadas. Como o número subirá (hoje as copas indexadas contam como poucas
dezenas de milhares de vértices), `BASE_PRIMS` precisa ser recalibrado. Regra:
o teto do spec (≤ 61.173 tri reais de árvores) é verificado em
`validate_scenario` somando `index_count/3` ou `vertex_count/3` conforme a
malha. Se o total do cenário no gate subir mais de 15% em relação à base atual,
**a implementação para e pergunta** antes de recalibrar.

### D9. Testes e evidências

- `validate_scenario`: os itens 47–55 são atualizados (espécies, alturas,
  posições) e entram itens novos para cada cenário do spec (porta e garagem
  livres, uma por quintal, pista livre, fuste limpo, distâncias, pesos de vento
  em `COLOR`, colisão por árvore, teto de triângulos, preset baixo).
- `validate_scenario_runtime`: o jogador anda contra um tronco do canteiro e é
  bloqueado.
- `validate_atmosphere`: os itens 59–60b devem seguir passando sem mudança; um
  item novo confere que trocar o clima muda o vento das árvores.
- `tools/capture_trees.gd`: capturas de rua, canteiro, quintal com porta,
  parque, praça, vista de cima, noite e dois quadros com vento para comparação.
  O resultado vai para `docs/capturas/arvores/`, com relatório
  `docs/RELATORIO-arvores.md`.

## Risks / Trade-offs

- [Cartões de folha lidos como placas de perto] → Normais esféricas misturadas,
  cartões cruzados em ângulos sorteados e textura com bordas recortadas. As
  capturas a 1,7 m de altura são o critério.
- [Overdraw das folhas com alfa] → `alpha_scissor` (sem blending, com
  profundidade) e cartões de tamanho limitado. Se o gate de FPS cair, o preset
  baixo corta cartões.
- [Mais árvores descartadas pelos filtros e ruas que ficam vazias] → O relatório
  lista quantas árvores ficaram por área. Se algum trecho ficar sem árvore, a
  implementação para e mostra antes de afrouxar a regra.
- [Copa de 2,3 m no canteiro parecer estreita para 7–9 m] → Espécie `rounded`
  com copa alongada na vertical (elipsoide), como as árvores de canteiro reais.
- [Recalibrar o gate esconder regressão] → O teto das árvores fica num teste
  separado, com número absoluto; a parada com pergunta vale acima de 15%.
- [Sombras das folhas com alfa custarem caro] → Sombra das folhas no modo
  padrão; se pesar, usar `shadow_to_opacity` ou desligar a sombra só do
  preset baixo.

## Migration Plan

Não há dados salvos que dependam das árvores. A troca é feita de uma vez no
builder. O rollback é reverter os arquivos. Os nomes das malhas não mudam, então
quem as procura por nome segue funcionando.

## Open Questions

- Valores finais de `breeze` e `storm`: ajustar olhando as capturas, dentro das
  faixas do spec.
