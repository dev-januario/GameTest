## Why

O cruzamento da rua com a avenida não tem nenhuma sinalização: as faixas de
pedestre e as outras marcações foram removidas antes porque estavam erradas
(change arquivada `fix-corner-gutter-band-and-remove-markings`). A referência
pedida mostra como o cruzamento deve ficar: faixa de pedestre zebrada branca em
cada braço do cruzamento e uma área de conflito amarela quadriculada no meio,
que marca onde o veículo não pode parar.

## What Changes

- **Faixas de pedestre zebradas** (brancas) nos quatro braços do cruzamento:
  - braços norte e sul (rua): uma faixa atravessando a pista inteira da rua;
  - braços leste e oeste (avenida): uma faixa em cada pista da avenida, de cada
    lado do canteiro.
- **Área de conflito amarela** no miolo do cruzamento: borda contínua e
  quadriculado em diagonal a 45°. A ciclovia atravessa o cruzamento por cima dela
  e continua inteira, então a área é dividida em três retângulos (as duas pistas
  da avenida e o vão central entre as ciclovias), cada um com a sua borda.
- A pintura fica só sobre o asfalto: não cobre sarjeta, boca de lobo, ciclovia
  nem canteiro.
- A pintura molha na chuva, como a da ciclovia.
- **BREAKING (spec)**: o requisito "Bike lane is the only painted road surface"
  passa a permitir, além da sinalização da ciclovia, as faixas de pedestre e a área
  de conflito. Continuam proibidos: eixo da avenida, divisórias de faixa, linhas
  e marcas de estacionamento e linhas de retenção.
- **Depende de `add-bike-lane-markings`**: usa as duas malhas e os dois materiais
  de tinta (branco e amarelo) que aquela change cria, e deve ser implementada e
  arquivada depois dela.

## Capabilities

### New Capabilities

Nenhuma.

### Modified Capabilities

- `street-markings`: o requisito de pintura permitida passa a incluir faixas de
  pedestre e área de conflito, e dois requisitos novos definem as faixas de
  pedestre zebradas e a área de conflito quadriculada.

## Impact

- `scripts/scenario/scenario_plan.gd`: posições e medidas das faixas de pedestre e
  da área de conflito.
- `scripts/scenario/scenario_builder.gd`: novo passo que emite a pintura do
  cruzamento nas malhas `M_paint_white` e `M_paint_yellow`.
- `tools/validate_scenario.gd`: checagens novas. `17` passa a aceitar a tinta
  nessas áreas, e as checagens que amostram o topo da pista no cruzamento passam a
  aceitar a tinta sobre o asfalto.
- Nova ferramenta de captura `tools/capture_intersection_markings.gd`, mais um
  relatório com capturas antes/depois.
- Sem mudança de colisão, de geometria da pista, de guias, de bocas de lobo nem de
  número de malhas (continua em 188 depois da change da ciclovia).
