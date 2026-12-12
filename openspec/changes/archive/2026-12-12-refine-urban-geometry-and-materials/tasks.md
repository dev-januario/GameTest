# Tasks

## 1. Primitiva de fita com seções compartilhadas

- [x] 1.1 Adicionar em `ScenarioMesh` uma primitiva que recebe uma lista de
  estações (cada uma com os pontos do perfil já em espaço de mundo) e emite um
  quad entre estações consecutivas, usando `quad_facing` com a normal do perfil
  recebida por estação. Verificar com um arranjo de 3 estações colineares que a
  malha resultante tem 2 quads e nenhum vértice duplicado entre eles (inspeção
  de `commit()` contando vértices).

- [x] 1.2 Adicionar teste unitário em `tools/validate_scenario.gd` que monta um
  arco sintético de 12 segmentos com a nova primitiva e exige que os vértices de
  perfil da estação compartilhada sejam idênticos entre o segmento anterior e o
  seguinte (distância 0, tolerância 1e-6). Verificar rodando
  `godot --headless --path . --script tools/validate_scenario.gd` e conferindo o
  novo item OK.

## 2. Concordância de esquina watertight

- [x] 2.1 Reescrever `_curb_arc()` para calcular o perfil uma vez por estação
  (radial `(station - center).normalized()`) e emitir a fita pela primitiva da
  tarefa 1.1, mantendo as juntas de dilatação e as tampas só nas duas
  extremidades. Verificar com `tools/probe_curb_stack.gd` em 4 pontos por
  esquina entre estações (não só nas estações): 0 amostras de grama.

- [x] 2.2 Garantir que a última seção do meio-fio reto (`_curb_run`) e a primeira
  seção do arco coincidam na tangência. Verificar por sonda nos 4 pontos de
  tangência das 4 esquinas: nenhuma amostra resolve para `ground`/`terrain`.

- [x] 2.3 Adicionar verificação permanente em `tools/validate_scenario.gd` que
  mede o vão máximo entre seções consecutivas ao longo de cada arco e exige
  ≤ 0,5 mm nas 4 esquinas. Verificar que o item falha se o `_curb_arc` antigo for
  reintroduzido (mutation test).

- [x] 2.4 Adicionar verificação permanente de grama exposta ao longo do arco
  **entre** estações (densidade maior que o teste 44am atual), exigindo 0
  amostras nas 4 esquinas. Verificar rodando a suíte e conferindo o item OK.

- [x] 2.5 Registrar em `docs/` um relatório curto com a medição antes/depois do
  vão do arco (26,2 mm / 45,8 mm → valor medido) e as capturas das 4 esquinas
  geradas por `tools/capture_corners_drain.gd`.

## 3. Perfil de meio-fio unificado

- [x] 3.1 Fazer `_curb_run` e o arco compartilharem a mesma avaliação de perfil
  (uma função que devolve os pontos do perfil numa estação dado `along` e
  `outward`), sem alterar a saída geométrica dos trechos retos. Verificar que as
  verificações 44a–44l existentes continuam passando.

- [x] 3.2 Aplicar o perfil completo ao canteiro central (`_build_median`), no
  lugar de `_curb_face_axis`, e medir a largura de grama restante por seção.
  Verificar com a sonda em `median_z3_x26`/`median_z0_x26`: perfil presente,
  grama restante > 0, nenhuma superfície coplanar nova.

- [x] 3.3 Aplicar o perfil completo às praças de encerramento (`_build_plazas`),
  no lugar de `_curb_face`. Verificar com a sonda em `plaza_z45_9`/`plaza_z46`:
  perfil presente, nenhuma parede vertical pura remanescente.

- [x] 3.4 Reconstruir o nariz do canteiro (`_median_nose`) como arco de
  concordância com o mesmo perfil, eliminando o retângulo + 2 triângulos.
  Verificar por sonda na ponta do canteiro: nenhuma amostra de grama, nenhuma
  aresta viva de 90°.

- [x] 3.5 Adicionar verificação permanente que enumera as seções transversais de
  cada borda elevada (rua, avenida, canteiro, praça) e exige presença de pano de
  sarjeta, face inclinada e chanfro em todas. Verificar rodando a suíte.

## 4. Eliminação de coplanares e degraus

- [x] 4.1 Corrigir o miolo do cruzamento para uma única laje de asfalto, sem
  sobreposição com as lajes da rua e da avenida. Verificar com a sonda em
  `cross_0_0` e mais 8 pontos do miolo: exatamente 1 superfície de asfalto em
  `ROAD_Y` por ponto.

- [x] 4.2 Corrigir a rampa de garagem (`_build_house`) para assentar no topo da
  calçada, sem sobressair e sem duplicar a malha. Verificar com a sonda em
  `street_x8_z20` e 4 pontos vizinhos: uma única `path`, altura ≤ `CURB_H`.

- [x] 4.3 Resolver a emenda coplanar calçada↔praça (`street_z46_x7`). Verificar
  com a sonda: uma única superfície pavimentada no topo em cada ponto da emenda.

- [x] 4.4 Remover a cunha morta gerada por `_access_ramp` sob a laje de esquina.
  Verificar com a sonda em `corner_7_15`: uma única superfície de calçada no
  topo, sem a segunda em 0.1250.

- [x] 4.5 Adicionar verificação permanente que varre uma grade sobre toda a área
  pavimentada e exige no máximo 1 superfície pavimentada por ponto (tolerância
  de altura 0,5 mm). Verificar que o item falha com a geometria antiga
  (mutation test) e passa com a nova.

- [x] 4.6 Adicionar verificação permanente de que nenhuma superfície pavimentada
  fica acima do topo da calçada na borda do lote (gate do degrau de 10 mm).
  Verificar rodando a suíte.

## 5. Materiais pétreos

- [x] 5.1 Reduzir a amplitude do ruído de alta frequência em `_gen_asphalt` e
  `_gen_sidewalk` e `_gen_concrete` em `texture_factory.gd`, preservando a
  variação de baixa frequência (desgaste). Verificar medindo o desvio-padrão de
  luminância por texel de cada textura gerada e comparando com o valor anterior.

- [x] 5.2 Reduzir `_NORMAL_STRENGTH` dos três materiais pétreos e ajustar
  `uv1_scale` em `scenario_kit.gd` para que o texel cubra menos superfície.
  Verificar capturando asfalto, calçada e face de meio-fio em ângulo rasante e
  comparando com o baseline pelo piso de ruído (mean 0.76 / p99 3).

- [x] 5.3 Afinar a junta entre placas de calçada (menos texels, escurecimento
  menor) mantendo o contraste suficiente para a placa ser legível. Verificar por
  captura em close-up: junta com largura consistente, sem aparência de rachadura.

- [x] 5.4 Adicionar verificação permanente que mede a variação de luminância por
  texel das três texturas pétreas e exige valor abaixo do limite calibrado.
  Verificar que o item falha com os parâmetros antigos (mutation test).

- [x] 5.5 Registrar em `docs/` um relatório de materiais com as capturas
  antes/depois e os números de desvio-padrão por texel.

## 6. Validação visual e de desempenho

- [x] 6.1 Gerar capturas de validação nos ângulos exigidos: vista superior,
  diagonal, ao nível do personagem, aproximada das esquinas e dos cruzamentos,
  cobrindo as 4 esquinas e trechos retos de rua e avenida. Verificar que cada
  captura foi produzida e revisada visualmente, sem grama entre calçada e rua,
  sem falha de concreto, sem curva fragmentada, sem borda serrilhada.

- [x] 6.2 Medir desempenho antes/depois (draws, prims, FPS no spawn e no
  cruzamento) e confirmar ausência de regressão. Verificar comparando com o
  baseline 246 draws / 214888 prims.

- [x] 6.3 Rodar a suíte completa `./run_tests.sh` e confirmar 0 falhas em todas
  as 7 suítes. Verificar pela saída "SUCESSO: todos os testes passaram".

- [x] 6.4 Confirmar preservação dos sistemas funcionais: movimentação, câmera,
  HUD, GPS, minimapa, iluminação, ciclo climático e dia/noite sem alteração.
  Verificar pelas suítes 1, 2, 5, 6 e 7 verdes e por `git diff --stat` restrito a
  `scripts/scenario/`, `scripts/gfx/`, `tools/` e `docs/`.

## Workflow follow-up

- Arquivar a mudança depois que a revisão do projeto for satisfeita.
- Sincronizar os specs principais e verificar o resultado arquivado.
