## Why

A avenida não tem sinalização nas pistas: só a ciclovia, as faixas de pedestre e a
área de conflito são pintadas. O desenho de referência mostra a sinalização padrão
de avenida, que são três coisas:

- uma faixa de estacionamento junto à calçada;
- uma linha branca tracejada entre as duas faixas de circulação, que andam no
  mesmo sentido;
- antes do cruzamento, a linha vira contínua e termina numa linha de retenção.

Do outro lado do cruzamento, de onde os carros saem, não há o que sinalizar para
parar, então a linha já começa tracejada logo depois da faixa de pedestre.

A rua já usa uma classe de via (`add-avenue-street-class-markings`). A avenida
passa a ter a sua própria classe, para que toda avenida futura receba o mesmo
padrão.

## What Changes

- **Classe "avenida"**: cada lado do cruzamento ao longo da avenida passa a ser um
  braço com a classe avenida. Os dois braços atuais recebem o mesmo padrão,
  girado 180° pelo centro.
- **Mão de direção pela direita também na avenida**: em cada braço, a pista que
  chega ao cruzamento é a que fica à direita de quem anda em direção a ele. Hoje
  isso dá:
  - pista `z > 0`: anda para `+x`;
  - pista `z < 0`: anda para `−x`.
- **Na pista que chega ao cruzamento**, seguindo o desenho:
  - **linha de retenção branca** atravessando a pista inteira (da ciclovia até a
    sarjeta), antes da faixa de pedestre;
  - **linha branca entre as duas faixas de circulação**, contínua no trecho perto
    da retenção e tracejada no resto;
  - **vaga de estacionamento** contornada de branco junto à calçada, terminando
    antes da retenção.
- **Na pista que sai do cruzamento**:
  - linha branca entre as faixas **já tracejada** logo depois da faixa de pedestre;
  - vaga de estacionamento contornada, começando a 5 m do alinhamento da rua.
- A tinta fica só sobre o asfalto, não encosta na ciclovia nem na sarjeta, e molha
  na chuva.
- **Sem mudança** na ciclovia, nas faixas de pedestre, na área de conflito e na
  rua.
- **BREAKING (spec)**: a avenida deixa de ser "sem marcação". O requisito de
  pintura permitida passa a aceitar a sinalização da classe de cada braço, de rua
  ou de avenida. A spec `street-classes` passa a classificar também os braços da
  avenida.

## Capabilities

### New Capabilities

Nenhuma.

### Modified Capabilities

- `street-classes`: os braços da avenida passam a declarar a classe avenida, e a
  regra de mão de direção passa a valer em todo braço, de rua ou de avenida.
- `street-markings`: a pintura permitida passa a incluir a sinalização da classe
  avenida. Requisitos novos definem a linha entre faixas, a retenção e as vagas da
  avenida.

## Impact

- `scripts/scenario/street_class.gd`: nova classe `AVENUE`, com as medidas e as
  peças da avenida.
- `scripts/scenario/scenario_plan.gd`: novos braços da avenida
  (`avenue_arms()`).
- `scripts/scenario/scenario_builder.gd`: o passo de pintura das classes passa a
  percorrer também os braços da avenida.
- `tools/validate_scenario.gd`:
  - a checagem `17` passa a aceitar a tinta nas pistas da avenida;
  - checagens novas `47a`–`47i`;
  - as checagens que amostram o asfalto da avenida são revisadas caso a caso.
- Nova ferramenta de captura `tools/capture_avenue_markings.gd`, mais um relatório
  com capturas antes/depois.
- Sem malhas novas (continua em 188), sem mudança de colisão nem de largura de
  pista. Os triângulos aumentam cerca de 100 e ficam dentro do teto do
  `measure_scenario_cost`, com pouca folga (ver design).
