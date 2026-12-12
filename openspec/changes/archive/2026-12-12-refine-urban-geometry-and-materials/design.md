# Design

## Context

Ver `proposal.md` — Why, para a motivação e as medições que a sustentam.

Estado atual que molda a solução:

- Toda a infraestrutura viária é emitida por `ScenarioBuilder` em malhas
  NÃO indexadas (`ScenarioMesh`), com uma malha por chave de material
  (`sidewalk`, `curb`, `asphalt`, `median`, `plaza`, `path`...), mescladas no
  final (`_commit_meshes`/`_commit_sectored`). Não existe malha por objeto.
- O perfil transversal do meio-fio é a fonte única em
  `ScenarioPlan.curb_profile()` (6 pontos: sarjeta, pé, face, chanfro, topo).
  `_curb_run()` o extrui ao longo de um trecho reto; `_curb_arc()` o extrui ao
  longo do arco, mas **por segmento**, recalculando `outward` no ponto médio de
  cada segmento.
- `ScenarioMesh.quad_facing()` já resolve o problema histórico de winding
  invertido escolhendo a ordem em runtime pela normal desejada. Qualquer
  primitiva nova deve usá-la.
- `ScenarioMesh.polygon_up()` usa `Geometry2D.triangulate_polygon` (ear
  clipping) porque os polígonos de esquina são côncavos.
- Renderer é `gl_compatibility` (OpenGL) na máquina alvo; custo por vértice é
  baixo, mas draw calls e trocas de material não são gratuitos.
- Baseline: 119 verificações de cenário passando, 246 draws / 214888 prims.

## Goals / Non-Goals

**Goals:**

- Tornar a malha varrida (meio-fio + sarjeta) **watertight por construção**:
  seções transversais compartilhadas, sem depender de tolerância numérica.
- Unificar a origem geométrica de todo meio-fio elevado (rua, avenida, canteiro,
  praça, nariz do canteiro) num único caminho de código.
- Eliminar sobreposições coplanares e degraus medidos (cruzamento, emenda
  calçada↔praça, rampa de garagem, cunha morta da rampa de acesso).
- Recalibrar materiais pétreos para acabamento compacto, sem grão dominante.
- Manter contagem de draws e prims igual ou menor.

**Non-Goals:**

- Não refatorar `ScenarioBuilder` inteiro nem introduzir sistema de malhas novo
  (ex.: CSG, `ArrayMesh` indexado, `MultiMesh` para pavimento).
- Não alterar alturas nominais (`ROAD_Y`, `CURB_H`, `GROUND_Y`) nem larguras.
- Não mexer em casas, vegetação, iluminação, atmosfera, jogador, HUD.
- Não adicionar LOD ou oclusão nova para o pavimento.
- Não reescrever a política de ralos.

## Decisions

### D1. Extrusão por anéis de seção compartilhados, em vez de por segmento

**Decisão**: introduzir em `ScenarioMesh` uma primitiva de fita que recebe uma
lista de **estações**, onde cada estação é um par de pontos (início e fim do
perfil já em espaço de mundo) e emite um quad entre estações consecutivas. O
chamador calcula o perfil **uma vez por estação**, usando o radial da própria
estação.

**Por que não manter `_curb_arc` por segmento**: é a causa raiz medida. Cada
segmento tem seu próprio `outward` (radial do ponto médio), então o perfil de
um segmento não coincide com o do vizinho — daí as cunhas de 26,2 mm (topo) e
45,8 mm (sarjeta). Corrigir por tolerância (sobrepor segmentos) apenas trocaria
fresta por z-fighting.

**Por que não aumentar `CORNER_SEGMENTS`**: o vão é proporcional ao ângulo entre
segmentos; dobrar segmentos reduz o vão pela metade mas não o elimina, e
aumenta triângulos. Continuidade deve vir da topologia, não da resolução.

**Alternativa descartada**: gerar o arco como um polígono único e extrudar por
`Geometry2D` + paredes laterais. Funciona para o pano de sarjeta (superfície
horizontal), mas o perfil tem face inclinada e chanfro — não é um único plano,
e as normais por segmento do perfil se perderiam.

**Alternativa descartada**: malha indexada com vértices compartilhados. Daria o
mesmo resultado geométrico, mas exigiria mudar `commit()` e todas as sondas que
assumem malha não indexada (documentado em memória do repo). O ganho seria só
de memória, não visual.

### D2. Radial avaliado na estação, não no ponto médio do segmento

**Decisão**: para o arco, o `outward` de uma estação é
`(station - center).normalized()`.

**Por que**: o arco é circular por definição, então o radial exato na estação é
a normal correta do perfil ali. Com perfis compartilhados nas estações, a fita
resultante é uma aproximação linear da superfície curva — mesma ordem de erro
que a própria poligonalização do arco, e sem descontinuidade entre segmentos.

**Consequência aceita**: o perfil dentro de um segmento interpola linearmente
entre duas estações; a face do meio-fio fica levemente "facetada" em raio
grande. Isso é o mesmo compromisso já aceito pelo arco ser uma poligonal de 12
segmentos, e é invisível a 1,2 m de raio.

### D3. Um único caminho de código para todo meio-fio elevado

**Decisão**: canteiro, praça e nariz do canteiro passam a usar a mesma rotina de
perfil do meio-fio de rua (sarjeta + face + chanfro + topo), com o `outward`
apontando para fora do sólido.

**Por que**: hoje `_build_median()` e `_build_plazas()` chamam
`_curb_face_axis`/`_curb_face`, que emitem uma **parede vertical pura** — sem
sarjeta, sem chanfro. O resultado é que o acabamento da cidade não é uniforme:
a guia da rua tem perfil, o canteiro tem parede. Isso viola diretamente o
requisito "Uniform curb profile on every raised edge".

**Alternativa descartada**: manter `_curb_face` e só "melhorar" a parede. Não
resolve a assimetria de acabamento, que é o defeito visível.

**Nota**: a largura do topo do meio-fio do canteiro precisa continuar cabendo
dentro do canteiro (o canteiro tem 6 m; a calçada central 2,4 m). O perfil é
aplicado na borda, então o topo "come" 0,20 m de cada lado — o que já acontece
na rua. Verificar que a faixa de grama restante não fica negativa.

### D4. Fonte única para o miolo do cruzamento

**Decisão**: a laje de asfalto do cruzamento passa a ser recortada de modo que
não sobreponha as lajes da rua e da avenida, ou as lajes retas passam a ceder o
trecho do cruzamento. Uma das duas, escolhida por menor número de triângulos.

**Por que**: hoje existem 4 quads em `y = ROAD_Y` exato cobrindo o miolo (rua,
avenida norte, avenida sul e a caixa do cruzamento). É z-fighting puro, medido
pela sonda (`cross_0_0` → 4 camadas de `asphalt` em 0.0200).

**Critério de escolha**: a opção que não altera nenhuma largura nominal e que
mantém o fillet de esquina intacto (ele é polígono separado e já está correto).

### D5. Rampas de garagem assentadas no topo da calçada

**Decisão**: a rampa de garagem é emitida de modo que sua borda de rua fique
**na** cota `CURB_H`, e não 10 mm acima, e que exista **uma** rampa, não duas
superfícies coplanares.

**Por que**: a sonda mostra `path` duas vezes em 0.1600 sobre `sidewalk` em
0.1500. A rampa sobe do nível da casa até `-pad_h + 0.16` no espaço local da
casa, o que a coloca acima do topo da calçada. O degrau de 10 mm é visível
como um limiar e as duas cópias brigam por profundidade.

### D6. Granulação reduzida na fonte, não por `normal_scale` apenas

**Decisão**: reduzir a amplitude do ruído de alta frequência nos geradores
(`_gen_asphalt`, `_gen_sidewalk`, `_gen_concrete`) e reduzir
`_NORMAL_STRENGTH` dos três, **e** ajustar `uv1_scale` para que o texel cubra
menos superfície.

**Por que**: hoje o grão é contado duas vezes — uma na luminância (albedo) e
outra na normal derivada da mesma luminância. Reduzir só `normal_scale` deixa o
albedo granuloso; reduzir só o albedo deixa a normal "áspera". E o texel é
grande: 12,2 mm no asfalto, com ±15% de variação de luminância por texel — isso
é literalmente o tamanho de um grão de areia visível.

**Alternativa descartada**: trocar por texturas fotorrealistas. O projeto é
100% procedural e não tem pipeline de assets; adicionar dependência de arte
externa está fora do escopo.

**Alternativa descartada**: desligar a normal map. Perderia a rugosidade
moderada que dá o aspecto de concreto; o requisito pede "rugosidade moderada",
não ausência de relevo.

### D7. Juntas de placa mais finas, com perfil de sulco

**Decisão**: reduzir a largura da junta em texels e suavizar o escurecimento,
mantendo o contraste suficiente para a placa ser legível como placa.

**Por que**: 2 px a 5,7 mm/texel = ~11 mm de junta com `lum *= 0.66` lê como
rachadura. Uma junta real de calçada tem 3–5 mm e é um sulco, não uma mancha
escura.

## Risks / Trade-offs

- **Perfis compartilhados podem gerar normais invertidas em quadrantes
  negativos** → usar `quad_facing` com a normal radial calculada por estação
  (nunca ordem de vértices "no olho"); validar nos 4 quadrantes, não só no NE.
- **Unificar o meio-fio do canteiro pode reduzir a faixa de grama a nada** →
  medir a largura de grama restante por seção e ajustar `AVE_WALK_W` só se
  necessário; se precisar mexer, é sinal de que o perfil do canteiro deve usar
  `CURB_W` menor, e isso entra como decisão explícita.
- **Reduzir granulação demais achata a superfície** ("plástico") → manter
  variação de baixa frequência (desgaste) e validar por captura A/B, não só por
  número.
- **Alterar a fonte única do asfalto do cruzamento pode abrir fresta no
  gargalo do canteiro** → a sonda `cross_0_0`/`median_z0_x26` e as capturas
  top-down são o gate antes de considerar concluído.
- **Sondas assumem malha não indexada** → qualquer primitiva nova continua
  emitindo triângulos soltos; não introduzir `ARRAY_INDEX`.
- **`_curb_arc` não registra `_gutter_runs`** (teste 44ac exige exatamente 8) →
  preservar esse comportamento ao reescrever a rotina.

## Migration Plan

Mudança interna de geração de malha, sem migração de dados nem de save.

1. Introduzir a primitiva de fita por estações (aditiva, sem mudar chamadores).
2. Migrar `_curb_arc` para ela e validar continuidade com sonda antes de mexer
   em qualquer outro consumidor.
3. Migrar `_curb_run` para a mesma primitiva (mesma saída esperada; o teste de
   largura de calçada é o gate).
4. Aplicar o perfil unificado a canteiro/praça/nariz.
5. Corrigir coplanares (cruzamento, praça, rampa de garagem) uma variante por
   vez, rodando a sonda de pilha a cada passo.
6. Recalibrar materiais e validar por captura A/B com piso de ruído conhecido
   (mean 0.76 / p99 3 documentado).

**Rollback**: cada passo é independente e commitável; reverter o commit do passo
restaura o comportamento anterior sem afetar os demais.

## Open Questions

Nenhuma pendente que altere specs, abordagem ou decomposição de tarefas.
