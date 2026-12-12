## Why

A ciclovia da avenida é hoje só uma faixa vermelha lisa, sem nenhuma pintura de
sinalização. A referência pedida mostra a sinalização usual de ciclovia: linha
branca contínua em cada borda e linha amarela tracejada no centro, separando os
dois sentidos. Sem ela, a faixa lê como um piso colorido, e não como uma via
sinalizada.

## What Changes

- Cada uma das duas faixas da ciclovia (uma de cada lado do canteiro) ganha:
  - uma **linha de bordo branca contínua** junto a cada borda da tinta vermelha;
  - uma **linha central amarela tracejada** no eixo da faixa.
- A sinalização acompanha a ciclovia de ponta a ponta, inclusive na travessia da
  rua, como a tinta vermelha já faz.
- As linhas ficam no mesmo nível da tinta vermelha, sem superfície empilhada: a
  faixa vermelha é recortada onde passa cada linha.
- As linhas molham na chuva junto com a ciclovia.
- **BREAKING (spec)**: o requisito "Bike lane is the only painted road surface"
  hoje proíbe qualquer pintura branca ou amarela. Ele passa a permitir essas cores
  **somente dentro da faixa da ciclovia**, como sinalização dela. As marcações de
  pista removidas antes (eixo da avenida, divisórias, faixas de pedestre, linhas de
  retenção, vagas) continuam proibidas.
- O teto de malhas do `measure_scenario_cost.gd` sobe de 186 para 188 (uma malha
  por cor de tinta).

## Capabilities

### New Capabilities

Nenhuma.

### Modified Capabilities

- `street-markings`: o requisito "Bike lane is the only painted road surface" passa
  a aceitar a sinalização própria da ciclovia, e um novo requisito define essa
  sinalização (linhas de bordo brancas contínuas, linha central amarela tracejada,
  nivelada com a tinta vermelha, contínua pelo cruzamento e molhável na chuva).

## Impact

- `scripts/scenario/scenario_builder.gd`: `_build_bike_lanes()` recorta a faixa
  vermelha e emite as linhas em duas malhas novas.
- `scripts/scenario/scenario_plan.gd`: constantes e posições das linhas.
- `scripts/scenario/scenario_kit.gd`: dois materiais de tinta (branco e amarelo).
- `scripts/atmosphere/atmosphere_controller.gd`: os dois materiais entram em
  `WET_SURFACES`.
- `tools/validate_scenario.gd`: checagens novas da sinalização; `17` e `44ck`
  passam a aceitar as linhas da ciclovia.
- `tools/measure_scenario_cost.gd`: teto de malhas 188.
- Nova ferramenta de captura `tools/capture_bike_markings.gd` e relatório com
  capturas antes/depois.
- Sem mudança de largura, altura ou colisão da ciclovia, nem de nenhuma outra
  geometria.
