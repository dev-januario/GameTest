# Proposal

## Why

As esquinas e a ponta do canteiro da avenida ainda parecem "peças diferentes" do
resto da calçada: há grama aparecendo na frente do canteiro e na pista, lajes de
calçada faltando em esquinas, um nariz de canteiro em semicírculo de 3 m que não
combina com as esquinas da rua, e a ciclovia termina antes do cruzamento. As
capturas do usuário (5 imagens) e uma sonda headless confirmam três causas, todas
de geometria — não de material:

1. **Polígonos horizontais virados para baixo em metade dos quadrantes.**
   `ScenarioMesh._polygon_horizontal()` inverte a ordem dos triângulos quando o
   contorno de entrada é horário, mas `Geometry2D.triangulate_polygon` já devolve
   os triângulos numa orientação fixa, independente do sentido do contorno; a
   inversão extra deixa a face para baixo
   (invisível, por backface culling). Medido: a laje de esquina
   (`corner_slab_polygon`) sai virada para baixo em (+1,−1) e (−1,+1), e o
   recorte de asfalto (`corner_asphalt_polygon`) nos outros dois quadrantes. Daí
   a laje "incompleta" com grama por baixo (imagem 3) e o triângulo de grama na
   pista fora da guia (imagem 4). O topo do nariz do canteiro tem o mesmo defeito
   em um dos lados (imagem 1 mostra grama dentro do anel, imagem 2 mostra
   concreto).
2. **Faixa sem pavimento entre a rua e o canteiro.** A mudança anterior encolheu o
   asfalto do cruzamento para a tira `5,65 < |x| ≤ 6,0`, mas o canteiro, as
   ciclovias e o nariz começam em `|x| = 8,0`. A faixa `6,0 < |x| < 8,0`,
   `|z| ≤ 4,6` ficou sem nada — o plano de grama aparece ali (imagens 2 e 5).
3. **Ponta do canteiro desalinhada e com forma própria.** O canteiro termina 2 m
   atrás da linha da guia da rua (`|x| = 6,0`), onde terminam as calçadas da
   avenida; o nariz é um semicírculo de raio 3 m com pano de sarjeta pousado no
   chão, e a passarela central (retângulo de 2,4 m) atravessa até a ponta,
   saindo para fora da curva (imagens 1 e 2).

## What Changes

- **Faces horizontais sempre para cima.** `polygon_up`/`polygon_down` passam a
  decidir a ordem de cada triângulo pela normal real do triângulo emitido, não
  pelo sentido do contorno de entrada. Corrige de uma vez a laje e o recorte de
  asfalto das 4 esquinas e o topo do canteiro, em todos os quadrantes.
- **Ponta do canteiro alinhada à guia da rua.** O canteiro (corpo, meio-fio,
  passarela) passa a terminar na linha da guia da rua (`|x| = STREET_ASPHALT_HALF`),
  a mesma linha onde as calçadas da avenida encontram a rua.
- **Ponta do canteiro com a mesma concordância das esquinas.** O semicírculo de
  3 m é substituído por uma ponta reta com dois cantos arredondados de
  `CORNER_RADIUS` (1,2 m), extrudados com o mesmo perfil de meio-fio e as
  mesmas seções compartilhadas das esquinas da rua.
- **Grama e passarela contidas na ponta.** A grama do canteiro fica dentro do topo
  do meio-fio (contorno com cantos arredondados), a passarela termina rente ao
  topo da guia da ponta, e nenhuma superfície do canteiro passa da guia.
- **Ciclovia contínua.** As duas ciclovias passam a correr de `x = −50` a `x = +50`
  sem interrupção, atravessando o cruzamento sobre o asfalto da rua, ligando as
  duas metades da avenida.
- **Nenhum chão exposto no encontro rua × canteiro.** A tira entre a borda do
  asfalto da rua e a guia da ponta do canteiro é pavimentada (asfalto), e a
  validação passa a amostrar essa região.
- **Validação da orientação.** A suíte de cenário ganha uma checagem de que toda
  superfície horizontal de pavimento aponta para cima, além de amostrar grama na
  frente do canteiro — as checagens atuais usam a superfície "mais alta" sem olhar
  a face, por isso passaram com os defeitos acima.

## Capabilities

### New Capabilities

Nenhuma.

### Modified Capabilities

- `street-infrastructure`: novos requisitos para orientação das superfícies
  horizontais de pavimento (visíveis de cima em todo quadrante) e para a ponta do
  canteiro da avenida (alinhada à guia da rua, com a concordância das esquinas,
  grama/passarela contidas e sem chão exposto entre rua e canteiro).
- `street-markings`: a ciclovia deixa de ser interrompida no cruzamento e passa a
  ser contínua de ponta a ponta da avenida; o requisito que congelava a geometria
  da ciclovia é atualizado de acordo.

## Impact

**Código**

- `scripts/scenario/scenario_mesh.gd` — `_polygon_horizontal()` (orientação por
  triângulo).
- `scripts/scenario/scenario_builder.gd` — `_build_median()`, `_median_nose()`
  (substituído pela ponta com concordância), `_bike_strip()`/laço das ciclovias,
  `_build_asphalt()` (tira entre rua e canteiro), `_is_paved()`.
- `scripts/scenario/scenario_plan.gd` — novo helper do contorno da ponta do
  canteiro; `ground_y()` (canteiro começa na guia da rua).

**Testes**

- `tools/validate_scenario.gd` — nova checagem de orientação das faces
  horizontais; amostragem de grama na frente do canteiro; alinhamento da ponta;
  continuidade da ciclovia no cruzamento; checagens que assumem canteiro a partir
  de `STREET_HALF` revisadas.

**Dependência de planejamento**: a mudança `refine-urban-geometry-and-materials`
está concluída mas não arquivada; o delta dela (`urban-surface-continuity`) pede
pano de sarjeta na borda do canteiro, enquanto o código atual (e esta proposta)
usa a guia do canteiro sem sarjeta. Recomenda-se arquivá-la antes de aplicar esta
mudança e tratar o conflito como registrado em `design.md`.

**Não muda**: larguras de pista, calçada, canteiro e ciclovia; alturas
(`ROAD_Y`, `CURB_H`); raio e perfil das esquinas da rua; bocas de lobo; postes,
árvores, casas, jogador, câmera, HUD, iluminação e clima.
