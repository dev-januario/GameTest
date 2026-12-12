# Proposal

## Why

A infraestrutura viária foi corrigida em três mudanças anteriores (meio-fio com
volume, esquinas arredondadas, ralo integrado), mas o cenário ainda lê como
"peças montadas": o arco da esquina é extruído **por segmento**, e cada segmento
usa a normal radial do seu próprio ponto médio. Segmentos consecutivos têm
direções radiais diferentes, então as seções transversais não coincidem e abrem
cunhas em cada estação compartilhada — **26,2 mm na borda interna do topo do
meio-fio e 45,8 mm na borda externa do pano de sarjeta** (medido analiticamente
para `CORNER_RADIUS=1.2`, `CORNER_SEGMENTS=12`). Por baixo dessas cunhas está o
plano de gramado, que é exatamente a "grama aparecendo entre asfalto e calçada"
relatada. Somam-se a isso quatro superfícies de asfalto coplanares no miolo do
cruzamento, uma emenda coplanar calçada↔praça e uma rampa de garagem 10 mm acima
do topo da calçada.

Em paralelo, os materiais pétreos estão calibrados como areia: a textura de
asfalto tem 12,2 mm por texel com ±15% de ruído de luminância, e a normal map é
derivada da mesma luminância, então o grão é contado duas vezes (albedo + normal)
com `normal_scale` 0.55–0.85. O resultado é a superfície "granulada" descrita.

## What Changes

**Geometria — continuidade das superfícies**

- Extrusão do arco de esquina passa a usar **seções transversais compartilhadas**
  entre segmentos consecutivos (perfil avaliado no radial de cada estação, com os
  mesmos vértices reutilizados pelo segmento anterior e pelo seguinte), tornando
  a malha watertight. Vão entre segmentos = 0 por construção, não por tolerância.
- Corpo do meio-fio reto e do arco passam a vir da **mesma** rotina de perfil, de
  modo que a emenda reta↔arco herde o mesmo anel de seção.
- `_median_nose()` deixa de ser retângulo+2 triângulos e passa a ser gerado pelo
  mesmo arco de concordância, com perfil de meio-fio próprio.
- Praças, canteiro e rampas de acesso passam a usar o **perfil de meio-fio
  completo** (sarjeta + face + chanfro + topo) em vez de parede vertical pura.

**Geometria — eliminação de coplanares e degraus**

- Miolo do cruzamento passa a ter **uma única** laje de asfalto (fonte única),
  removendo os 4 quads sobrepostos em `y = ROAD_Y`.
- Rampas de garagem passam a assentar **no** topo da calçada (`CURB_H`), sem
  sobressair 10 mm nem duplicar a malha.
- Emenda calçada↔praça recebe o mesmo tratamento de borda usado no resto da
  cidade (uma superfície, sem par coplanar).
- Cunha morta da rampa de acessibilidade sob a laje de esquina é removida.

**Materiais**

- Granulação dos materiais pétreos reduzida na fonte: menos amplitude de ruído de
  alta frequência por texel, `normal_scale` recalibrado, juntas de placa mais
  discretas (de ~11 mm lidas como rachadura para junta fina de dilatação).
- Asfalto e concreto passam a ter variação de baixa frequência (desgaste sutil)
  em vez de grão dominante, preservando a paleta atual.

**Não muda**

- Movimentação, câmera, HUD, GPS, minimapa, iluminação, ciclo climático,
  dia/noite, vegetação, casas, colisão do jogador, larguras nominais de via e
  calçada, contagem de faixas, layout de lotes e política de espaçamento de ralos.

## Capabilities

### New Capabilities

- `urban-surface-continuity`: contrato de continuidade e acabamento das
  superfícies pavimentadas — meio-fio, sarjeta, calçada, praça, canteiro e
  concordância de esquina — exigindo malha watertight nas juntas, ausência de
  coplanares e de grama exposta, e perfil transversal único para todo meio-fio
  do cenário.

### Modified Capabilities

- `street-infrastructure`: a concordância de esquina deixa de ser especificada
  apenas por "arco tangente" e passa a exigir **seções transversais
  compartilhadas** (juntas sem vão mensurável), e o miolo do cruzamento passa a
  exigir laje única de asfalto sem sobreposição coplanar.

## Impact

**Código**

- `scripts/scenario/scenario_builder.gd` — `_curb_arc()`, `_curb_run()`,
  `_build_asphalt()`, `_build_sidewalks()` (rampa de acesso), `_median_nose()`,
  `_build_plazas()`, `_build_median()`, `_build_house()` (rampa de garagem).
- `scripts/scenario/scenario_plan.gd` — perfil do meio-fio, concordância e
  polígonos de esquina; possível novo helper de arco genérico (nariz do
  canteiro).
- `scripts/scenario/scenario_mesh.gd` — primitiva de extrusão por anéis de seção
  compartilhados.
- `scripts/gfx/texture_factory.gd` — geradores `_gen_asphalt`, `_gen_sidewalk`,
  `_gen_concrete` e `_NORMAL_STRENGTH`.
- `scripts/scenario/scenario_kit.gd` — `uv1_scale` e `normal_scale` dos materiais
  pétreos.

**Testes**

- `tools/validate_scenario.gd` — novas verificações de continuidade (vão de junta
  medido na malha), de ausência de coplanares e de ausência de grama exposta em
  toda a orla pavimentada (não só nas 4 esquinas).

**Sistemas preservados**: nenhuma mudança em `player/`, `core/`, atmosfera,
dia/noite, clima ou HUD.

**Desempenho**: a malha do arco passa a compartilhar vértices (mesma contagem de
quads, sem vértices duplicados por segmento); a remoção dos quads de asfalto
duplicados e da cunha morta da rampa **reduz** triângulos. Nenhum aumento
esperado de draw calls.
