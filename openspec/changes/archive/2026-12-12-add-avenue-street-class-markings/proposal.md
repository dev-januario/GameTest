## Why

A rua residencial que chega à avenida não tem nenhuma sinalização além da faixa de
pedestre: não há linha central, linha de retenção nem marcação de estacionamento.
A referência pedida (foto de uma rua brasileira e um desenho de cima) mostra como
toda rua ligada a uma avenida deve ficar. Esse padrão vai se repetir em cada rua
nova ligada a uma avenida, então ele precisa virar uma **classe de rua** guardada
no código, e não um desenho solto desta rua. Ruas ligadas a outras ruas terão outra
classe, que fica para depois.

O padrão também fixa a **mão de direção**: como no Brasil, os veículos andam pela
direita. Quem vai para a avenida usa a faixa à direita da linha amarela no sentido
da avenida, e quem sai da avenida usa a outra.

## What Changes

- **Classe de rua "ligada à avenida"**: o cenário passa a descrever cada braço de
  rua com a sua classe, definida pelo que a ponta dele encontra. A classe guarda o
  padrão de faixas e de sinalização, e é aplicada aos dois braços da rua atual. A
  classe "ligada a outra rua" não é criada agora.
- **Mão de direção pela direita**: regra única do cenário. Em cada braço, a faixa de
  aproximação (quem vai para a avenida) é a que fica à direita de quem anda em
  direção à avenida.
- **Sinalização da classe ligada à avenida**, em cada braço da rua, seguindo o
  desenho:
  - **linha central amarela**: contínua no trecho que chega à avenida, a partir da
    linha de retenção, e tracejada no resto da rua;
  - **linha de retenção branca**, só na faixa de aproximação, antes da faixa de
    pedestre, da linha amarela até a borda do asfalto;
  - **vaga de estacionamento** dos dois lados: um retângulo branco contornando a
    faixa de estacionamento ao longo da guia, começando depois da linha de
    retenção e terminando antes da praça.
- A tinta fica só sobre o asfalto, na mesma altura da pintura já existente, e molha
  na chuva.
- A avenida **não muda**: continua sem linha central, sem divisórias e sem
  marcação de estacionamento.
- **BREAKING (spec)**: o requisito "Bike lane is the only painted road surface"
  passa a permitir, além da ciclovia, das faixas de pedestre e da área de
  conflito, a sinalização definida pela classe de cada rua. Continuam proibidos
  na avenida: linha central, divisórias de faixa, linhas e marcas de
  estacionamento e linhas de retenção.

## Capabilities

### New Capabilities

- `street-classes`: classificação das ruas pelo que a ponta delas encontra, o padrão
  de faixas de cada classe e a regra de mão de direção pela direita.

### Modified Capabilities

- `street-markings`: o requisito de pintura permitida passa a incluir a sinalização
  das classes de rua. Requisitos novos definem a linha central, a linha de
  retenção e as vagas da rua ligada à avenida.

## Impact

- Novo `scripts/scenario/street_class.gd`: a classe "ligada à avenida", com as
  medidas das faixas, a regra de mão de direção e a posição de cada marcação.
- `scripts/scenario/scenario_plan.gd`: os braços da rua atual, cada um com a sua
  classe e o seu sentido.
- `scripts/scenario/scenario_builder.gd`: novo passo que emite a sinalização dos
  braços nas malhas de tinta que já existem (`M_paint_white`, `M_paint_yellow`).
- `tools/validate_scenario.gd`: a checagem `17` passa a aceitar a tinta nas áreas
  da classe, e há checagens novas para a linha central, a retenção, as vagas e a
  mão de direção.
- Nova ferramenta de captura `tools/capture_street_markings.gd`, mais um relatório
  com capturas antes/depois.
- Sem mudança de colisão, de largura de pista, de guias, de bocas de lobo, de
  faixas de pedestre, da avenida nem do número de malhas (continua em 188).
