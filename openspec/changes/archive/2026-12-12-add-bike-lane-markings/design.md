## Context

A ciclovia é desenhada em `_build_bike_lanes()` como um único quad de topo por
lado do canteiro (`M_bike`, material `kit.bike_lane`), de `|z| = 3,35`
(`bike_paint_inner()`) a `|z| = 4,60` (`AVE_BIKE_OUTER`), em
`y = ROAD_Y + 0,006`, de `x = −50` a `+50`, mais duas saias verticais de 6 mm
nas bordas. A tinta vermelha útil tem **1,25 m** de largura.

Restrições do projeto que moldam a solução:

- **Sem superfície coplanar empilhada** ("Single surface ownership", checagens de
  sobreposição em `validate_scenario.gd`).
- **Teto de draws** em `measure_scenario_cost.gd`: hoje ≤ 186 malhas. Triângulos
  podem crescer até 10% sobre a base de 34.153 (hoje em 36.499, +6,9%).
- **Chuva**: `AtmosphereController` molha só os materiais listados em
  `WET_SURFACES`, lendo-os do `ScenarioKit` pelo nome.
- Os materiais `_tex()` usam UV **triplanar em coordenadas de mundo**: quads
  vizinhos com o mesmo material casam a textura sem costura.
- `17` exige zero malhas com `mark_white`/`mark_yellow` no nome. `44ck` amostra o
  eixo nominal da faixa (`|z| = 3,8`) e exige a chave `bike`.

## Goals / Non-Goals

**Goals:**

- Linha de bordo branca contínua em cada borda e linha central amarela tracejada,
  nas duas faixas, de ponta a ponta.
- Pintura nivelada com o vermelho, sem z-fighting nem fresta.
- Tinta molhando na chuva junto com a ciclovia.

**Non-Goals:**

- Mudar a largura, a altura ou a colisão da ciclovia.
- Sinalização de cruzamento rodocicloviário (quadrados brancos, "PARE",
  pictograma de bicicleta, setas de sentido).
- Desgaste ou falhas na pintura.

## Decisions

### D1. Medidas da sinalização

Valores por faixa, em `|z|` (tinta vermelha de 3,35 a 4,60; eixo em 3,975):

| Elemento | `\|z\|` | Largura |
|---|---|---|
| Margem vermelha interna | 3,35 – 3,40 | 0,05 |
| Linha de bordo interna (branca, contínua) | 3,40 – 3,50 | 0,10 |
| Linha central (amarela, tracejada) | 3,925 – 4,025 | 0,10 |
| Linha de bordo externa (branca, contínua) | 4,45 – 4,55 | 0,10 |
| Margem vermelha externa | 4,55 – 4,60 | 0,05 |

Tracejado: traço de **1,0 m** e espaço de **1,0 m**, com um traço centrado em
`x = 0`. Ficam traços inteiros de `x = −49,5` a `+49,5`, 50 por faixa, simétricos
em relação ao centro do cruzamento.

Por quê: linhas de 10 cm e tracejado 1:1 são as medidas usuais de sinalização de
ciclovia, e casam com a foto de referência (linha branca com uma margem fina de
vermelho para fora). A linha central fica no eixo da **tinta**, não no eixo nominal
da faixa (3,8), porque é o vermelho que o jogador vê; centrada em 3,8, a linha
ficaria visivelmente deslocada para o canteiro.

Alternativa considerada: traço de 2 m e espaço de 2 m. Na faixa estreita (1,25 m)
os traços longos dominavam a vista rasante e liam como linha contínua.

### D2. Recortar o vermelho em vez de pintar por cima

A faixa vermelha deixa de ser um quad só e vira bandas longitudinais: as duas
margens, os dois trechos entre as linhas de bordo e a linha central, e, na banda
central, os **espaços** entre os traços. Branco e amarelo ocupam o que sobra. Tudo
fica em `y = ROAD_Y + 0,006`, e cada ponto da faixa tem exatamente uma superfície.

Alternativas:

- *Linhas 1–2 mm acima do vermelho*: o mais simples, mas cria superfície empilhada
  (contra a regra do projeto) e sofre z-fighting a 50 m com a precisão de
  profundidade da câmera.
- *Shader da ciclovia pintando as linhas por posição de mundo*: zero triângulos e
  zero draws, mas troca o `StandardMaterial3D` da ciclovia por um
  `ShaderMaterial`. A chuva (`AtmosphereController`) só sabe molhar
  `StandardMaterial3D`, então seria preciso reescrever esse caminho.

As saias verticais de 6 mm continuam nas bordas da tinta (`|z| = 3,35` e `4,60`)
e continuam em `M_bike`, porque as margens são vermelhas.

### D3. Duas malhas novas, uma por cor

As linhas saem em `M_paint_white` e `M_paint_yellow`, com materiais novos
`kit.road_paint_white` e `kit.road_paint_yellow`, ambos via `_tex()` com a textura
de concreto da ciclovia (`uv1_scale` 0,30) para ler como tinta sobre o mesmo piso:

- branco `Color(0.86, 0.86, 0.84)`, roughness 0,90;
- amarelo `Color(0.88, 0.68, 0.10)`, roughness 0,90.

Os nomes evitam `mark_white`/`mark_yellow`, que a checagem `17` reserva para as
marcações de pista proibidas. São genéricos de propósito: a mesma tinta serve à
faixa de pedestres e à área de conflito do cruzamento (change
`add-crosswalks-and-box-junction`), sem malha nova.

O teto de `measure_scenario_cost.gd` sobe de 186 para **188** com o motivo no
comentário. Triângulos estimados: +420 (2 faixas × (50 traços + 50 espaços + 6
bandas contínuas) quads − os 2 quads antigos), indo para ~36.919, +8,1% sobre a
base, dentro dos 10%.

Alternativa considerada: uma malha só com cor por vértice, sem draw novo. Exigiria
um canal de cor em `ScenarioMesh` (hoje só posição, UV e normal) e
`vertex_color_use_as_albedo` com `albedo_color` branco, o que muda como a chuva
escurece o material. Duas malhas a mais em 186 são custo desprezível, e o código
fica no padrão do resto do cenário.

### D4. Chuva

`road_paint_white` e `road_paint_yellow` entram em `WET_SURFACES`. Assim escurecem e
ganham brilho junto com `bike_lane`, pelo mesmo caminho dos outros pisos.

### D5. Validação

Em `tools/validate_scenario.gd`:

- `17` passa a contar malhas de marcação de pista **fora** da ciclovia: continua
  exigindo zero `mark_white`/`mark_yellow`, e exige que todo vértice de
  `M_paint_*` esteja em `3,35 ≤ |z| ≤ 4,60`.
- `44ck` aceita como tinta de ciclovia as chaves `bike`, `paint_white` e
  `paint_yellow`.
- Novas checagens (sufixo `44cu`…):
  - linha branca contínua: amostras a cada 0,25 m em `|z| = 3,45` e `4,50`, de
    ponta a ponta, todas `paint_white`;
  - tracejado: amostras a cada 0,10 m em `|z| = 3,975`, alternando amarelo e
    vermelho em trechos de 1,0 m, com um traço centrado em `x = 0`;
  - banda nivelada: amostras em grade na faixa, uma superfície de topo por ponto
    (sem par coplanar), na altura da tinta, sem asfalto nem chão;
  - materiais de linha presentes em `WET_SURFACES` (ou checagem equivalente em
    `validate_atmosphere.gd`).
- `19`, `19b` e `44cq` (largura, início da tinta e bordas fechadas de `M_bike`)
  ficam como estão e precisam continuar passando.

## Risks / Trade-offs

- [Faixa estreita: com linhas de bordo e linha central, cada sentido fica com
  ~0,43 m de vermelho livre] → É o padrão da foto aplicado à largura existente. Se
  ficar apertado na captura, a correção é alargar a ciclovia, que é outra change
  (mexe na avenida e no canteiro).
- [Cintilação das linhas de 10 cm ao longe, em ângulo rasante] → A textura tem
  mipmap e filtro anisotrópico. Conferir nas capturas a 1,42 m; se cintilar, a
  largura pode subir para 0,12 m sem mudar a spec.
- [`Purpose` da spec `street-markings` ainda diz "no white or yellow paint"] → Um
  delta não altera o `Purpose`. Ajustar o texto à mão no arquivamento.
- [Teto de draws sobe] → +2 em 186 (1%), explícito no comentário do gate.

## Migration Plan

Sem migração de dados. Reverter é voltar `_build_bike_lanes()` ao quad único e
tirar os dois materiais. A colisão não muda, então nada muda na física.
