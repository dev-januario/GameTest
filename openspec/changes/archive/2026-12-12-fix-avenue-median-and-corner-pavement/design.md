# Design

## Context

Ver `proposal.md` — Why, para as três causas medidas. Estado atual que molda a
solução:

- Toda a geometria do cenário sai de `ScenarioBuilder` em malhas NÃO indexadas
  (`ScenarioMesh`), uma por chave de material, mescladas no fim. As sondas e os
  testes assumem malha não indexada.
- `ScenarioMesh.commit()` calcula a normal como `(c-a).cross(b-a)`. Um quad
  voltado para cima (`quad_up`) tem `(b-a).cross(c-a).y < 0`. `quad_facing()` já
  escolhe a ordem dos vértices em tempo de execução a partir da normal desejada;
  `_polygon_horizontal()` não faz isso: decide pela área assinada do contorno de
  entrada e inverte quando o contorno é horário.
- Sonda headless (`polygon_up` sobre os polígonos reais, Godot 4.7.2):

  | Polígono | (+1,+1) | (+1,−1) | (−1,+1) | (−1,−1) |
  |---|---|---|---|---|
  | `corner_slab_polygon` | cima | **baixo** | **baixo** | cima |
  | `corner_asphalt_polygon` | **baixo** | cima | cima | **baixo** |
  | quadrado CCW / CW de referência | cima / **baixo** | | | |

  Ou seja, `Geometry2D.triangulate_polygon` devolve triângulos numa orientação
  fixa, e a inversão para contorno horário é que vira a face.
- Os testes `44am` e afins usam "superfície mais alta no ponto" sem olhar a face,
  por isso passam mesmo com a laje invisível.
- Cotas (todas em `ScenarioPlan`): guia da rua em `|x| = STREET_ASPHALT_HALF = 6,0`;
  asfalto da rua até `5,65`; tira de asfalto `5,65–6,0` em `|z| ≤ 4,6`; canteiro
  `|z| ≤ 3,0`; ciclovias `3,0 ≤ |z| ≤ 4,6`; canteiro, nariz e ciclovias começam
  hoje em `|x| = STREET_HALF = 8,0`; passarela `|z| ≤ 1,2`; topo da guia
  `CURB_W = 0,20`; raio das esquinas `CORNER_RADIUS = 1,2`.

## Goals / Non-Goals

**Goals:**

- Corrigir a orientação na primitiva, para que todo chamador (atual e futuro) de
  `polygon_up/down` fique certo em qualquer quadrante.
- Fazer a ponta do canteiro reusar a mesma geometria de concordância das
  esquinas da rua, em vez de ter forma própria.
- Fechar toda a área entre a rua e o canteiro sem expor o chão.
- Fazer a validação enxergar faces invertidas.

**Non-Goals:**

- Não mudar larguras, alturas, raio das esquinas nem o perfil do meio-fio.
- Não adicionar faixa de pedestre nem qualquer pintura branca/amarela.
- Não mexer nas esquinas da rua além da correção de orientação (a geometria
  delas já está certa; só estava invisível).
- Não introduzir malha indexada, CSG ou colisão trimesh nova para pavimento.

## Decisions

### D1. Orientação decidida por triângulo, na primitiva

**Decisão**: `_polygon_horizontal()` passa a calcular, para cada triângulo
emitido pela triangulação, a normal com a mesma convenção de `commit()` e a
trocar a ordem de `b` e `c` quando ela não aponta para o lado pedido (`+Y` em
`polygon_up`, `−Y` em `polygon_down`). A área assinada do contorno deixa de ser
usada para isso.

**Por que**: é a mesma estratégia que já resolveu o problema das faces verticais
(`quad_facing`). Fica independente do sentido do contorno e de detalhes da
triangulação do Godot.

**Alternativa descartada**: inverter o sentido de `corner_slab_polygon` e
`corner_asphalt_polygon` em `ScenarioPlan`. Conserta os dois chamadores de hoje
mas deixa a armadilha para o próximo polígono (o canteiro novo seria o terceiro).

**Alternativa descartada**: material com `cull_disabled`. Esconde o sintoma,
dobra o custo de fragmentos e quebra a iluminação de faces viradas.

### D2. Ponta do canteiro na linha da guia da rua

**Decisão**: o canteiro passa a começar em `|x| = STREET_ASPHALT_HALF` (6,0), com
a face da guia da ponta nessa linha (`s = 0` do perfil). Corpo, passarela e
grama vão de `6,0 + CURB_W` até o fim da avenida.

**Por que**: é a linha onde a calçada externa da avenida encontra a rua (a guia
da rua), então canteiro, ciclovias e calçadas passam a terminar no mesmo
alinhamento — que é o "não está alinhado" da imagem 5. Também elimina a faixa
`6,0–8,0` sem pavimento por construção, em vez de pavimentá-la com mais uma laje.

**Alternativa descartada**: manter o canteiro em `8,0` e asfaltar a faixa
`6,0–8,0`. Fecha o chão exposto, mas mantém o desalinhamento que o usuário
apontou.

### D3. Ponta reta com dois cantos de `CORNER_RADIUS`, mesma extrusão das esquinas

**Decisão**: o contorno da guia do canteiro em cada lado é um retângulo
`x ∈ [6,0 ; 50]`, `z ∈ [−3,0 ; 3,0]` cujos dois cantos do lado do cruzamento
são arredondados com raio `CORNER_RADIUS` (centros em `(±7,2 ; ±1,8)`). A guia é
extrudada com o perfil de `curb_profile()` e seções compartilhadas
(`_curb_section` + `swept_sections`): reta da ponta, os dois arcos e as duas
laterais formam uma única sequência contínua de estações. O `outward` aponta para
dentro do canteiro.

Um helper novo em `ScenarioPlan` gera o arco de concordância a partir de
(centro, raio, ângulo inicial, varredura), e `corner_return()` passa a usá-lo;
assim esquinas da rua e cantos do canteiro saem da mesma função.

**Por que**: o pedido é que as esquinas "fiquem iguais às outras". Raio e perfil
idênticos às esquinas da rua dão essa uniformidade. Com raio 1,2 e passarela de
meia-largura 1,2, a passarela (`|z| ≤ 1,2`) cai inteira no trecho reto da ponta
(`|z| ≤ 1,8`): termina rente à guia, sem recortar a curva.

**Alternativa descartada**: semicírculo menor ou ogiva. Continua sendo uma forma
que não existe em nenhum outro lugar do cenário, e cortaria a passarela.

### D4. Guia do canteiro sem pano de sarjeta (conflito registrado)

**Decisão**: a guia da ponta e dos cantos segue o que as laterais do canteiro já
fazem hoje: perfil completo de face + chanfro + topo, **sem** as faixas de
sarjeta (`s ≤ 0`, via `skip_bands`). O pavimento vizinho (tira de asfalto na
ponta, ciclovia nas laterais) chega até o pé da guia.

**Por que**: o pano de sarjeta nos cantos invadiria a faixa da ciclovia
(`|z| > 3,0`) e ficaria pousado sob ela; sem sarjeta, o encontro é uma linha só
em todo o perímetro do canteiro. É também o que está no código hoje nas
laterais.

**Conflito**: o delta `urban-surface-continuity` da mudança
`refine-urban-geometry-and-materials` (concluída, não arquivada) diz que a borda
do canteiro apresenta "gutter pan on the roadway side". O código daquela mudança
já não desenha essa sarjeta nas laterais. Esta mudança não altera aquele delta;
ao arquivar aquela mudança, o cenário "Median edge uses the full curb profile"
deve ser ajustado para "sem sarjeta onde o pavimento adjacente chega ao pé da
guia", ou esta decisão revista. Fica registrado para o usuário decidir no
arquivamento.

### D5. Superfícies internas do canteiro sem sobreposição

**Decisão**: a passarela vai a `CURB_H` (hoje `CURB_H + 0,01`), de `6,2` até o
fim, `|z| ≤ 1,2`. A grama vira duas faixas `1,2 ≤ |z| ≤ 2,8` cujo canto do lado
do cruzamento acompanha o arco interno do topo da guia (raio `1,0`, mesmo
centro). Nenhuma das três superfícies (topo da guia, passarela, grama) se
sobrepõe; todas usam `polygon_up` (já corrigido por D1) ou `quad_up`.

**Por que**: hoje a passarela fica 1 cm acima de uma laje de grama de largura
total, o que deixa uma borda escura visível e degrau na ponta contra o topo da
guia. Dividir as áreas remove a sobreposição e o degrau.

### D6. Pavimento entre a rua e o canteiro

**Decisão**: a tira de asfalto `5,65 < |x| ≤ 6,0`, `|z| ≤ 4,6` continua. Em cada
canto da ponta, um polígono de asfalto preenche o espaço entre o arco da guia e o
quadrado do canto (`6,0 ≤ |x| ≤ 7,2`, `1,8 ≤ |z| ≤ 3,0`, fora do arco), análogo a
`corner_asphalt_polygon`. Para `|z| ≥ 3,0` a ciclovia contínua (D7) cobre.

**Por que**: sem esses dois recortes, os cantos arredondados abririam dois
triângulos de chão exposto — o mesmo defeito da imagem 4, reintroduzido no
canteiro.

### D7. Ciclovia contínua de ponta a ponta

**Decisão**: cada ciclovia passa a ser uma faixa única `x ∈ [−50 ; 50]`,
`AVE_BIKE_INNER ≤ |z| ≤ AVE_BIKE_OUTER`, na cota atual (`ROAD_Y + 0,006`),
atravessando o cruzamento sobre o asfalto da rua.

**Por que**: "a ciclovia deveria se ligar ao restante da avenida". A cota
`+0,006` acima do asfalto já evita z-fighting; a faixa é a mesma pintura
permitida pelo requisito de marcações, apenas mais longa.

**Alternativa considerada**: estender só até a guia da rua (`|x| = 6,0`), sem
cruzar. Resolve o alinhamento mas não liga as duas metades; descartada pela fala
do usuário. É trocável sem mudar o resto do design caso ele prefira.

### D8. Colisão do canteiro igual à das esquinas

**Decisão**: a colisão do canteiro vira uma caixa do retângulo sem os dois
quadrados de canto, mais caixas finas por segmento de arco (mesma rotina das
esquinas da rua). A tira na frente do canteiro não recebe colisão própria (é
nível de pista, a caixa do chão já cobre).

**Por que**: uma caixa retangular até `6,0` criaria paredes invisíveis de 15 cm
nos dois recortes dos cantos.

### D9. Validação que enxerga a face

**Decisão**: em `validate_scenario.gd`:

- checagem nova: toda malha de pavimento (`asphalt*`, `sidewalk`, `curb`,
  `median*`, `bike`, `plaza`) não tem triângulo quase horizontal com normal para
  baixo no nível de topo;
- a amostragem "superfície do topo" ganha um modo que ignora triângulos virados
  para baixo, e `44am` e a nova checagem da frente do canteiro passam a usá-lo;
- amostragem da área `5,6 ≤ |x| ≤ 8,0`, `|z| ≤ 4,6` nos dois lados (sem grama);
- ponta do canteiro em `|x| = 6,0` e raio dos cantos igual a `CORNER_RADIUS`;
- ciclovia amostrada em `|x| ≤ 6,0` (cruzamento) resolvendo para `bike`.

**Por que**: sem o critério de face, a regressão volta sem que nenhum teste note.

## Risks / Trade-offs

- **Corrigir `_polygon_horizontal` muda todos os chamadores** → hoje são três
  (laje de esquina, recorte de asfalto, topo do nariz); a checagem de D9 cobre
  todos e a sonda de pilha (`44ba`) confirma que nada novo ficou coplanar.
- **Recortes virando visíveis podem revelar z-fighting que estava escondido** →
  o recorte de asfalto da esquina está em `ROAD_Y`, ao lado (não sobre) da laje
  da rua; rodar `44ba` nas 4 esquinas após D1, antes de mexer no canteiro.
- **Ciclovia sobre a tira de asfalto e sobre a laje da rua** → é a mesma relação
  (`+0,006`) já usada no resto da avenida; a sonda de coplanares confirma.
- **Postes e árvores do canteiro** começam em `|x| ≥ 12` e `17`; mover a ponta de
  8,0 para 6,0 não os afeta. `ground_y()` e `_is_paved()` precisam do novo limite
  para não plantar vegetação na ponta nova.
- **Raio 1,2 numa faixa de grama de 1,6 m** → o arco interno (raio 1,0) termina
  em `|z| = 1,8`, dentro da faixa de grama (`1,2–2,8`); sobra trecho reto de grama
  na ponta. Verificado pelas cotas acima.

## Migration Plan

Mudança interna de geração de malha; sem dados nem save.

1. D1 isolado: corrigir a primitiva e a checagem de face; rodar a suíte. As
   esquinas da rua devem ficar completas nos 4 quadrantes só com isso.
2. D2–D6 e D8: ponta nova do canteiro, recortes de asfalto e colisão.
3. D7: ciclovia contínua.
4. Capturas antes/depois nos pontos das 5 imagens do usuário.

**Rollback**: cada passo é um commit independente; o passo 1 sozinho já corrige
as imagens 3 e 4.

## Open Questions

Nenhuma que altere specs, abordagem ou tarefas. O conflito de D4 é decidido no
arquivamento de `refine-urban-geometry-and-materials`.
