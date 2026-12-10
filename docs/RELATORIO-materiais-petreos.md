# Relatório — materiais pétreos: granulação e escala de textura

Change OpenSpec: `refine-urban-geometry-and-materials` (tarefas 5.1–5.5).

## Sintoma relatado

"Asfalto, concreto e calçada parecem feitos de areia." Superfícies com
granulação excessiva, ruído visual e padrão artificial.

## Causa medida

Duas causas somadas:

1. **Grão por texel alto na fonte.** O ruído de alta frequência de cada gerador
   tinha amplitude grande e o **grão era contado duas vezes**: uma na
   luminância do albedo e outra na normal map, que é derivada da MESMA
   luminância (`TextureFactory.normal_for`).
2. **Texel grande no mundo.** Com o `uv1_scale` antigo, um texel cobria 12,2 mm
   no asfalto. Grão de ±15% de luminância a 12 mm é literalmente areia visível.

## Métrica adotada

`grad_sd` = desvio-padrão do gradiente entre texels vizinhos, e `grad_p99` = o
percentil 99 desse gradiente. É o salto texel-a-texel que produz a leitura de
"arenoso"; variação suave de baixa frequência (desgaste) pode ter desvio-padrão
alto e ainda assim ler como superfície compacta.

## Resultado

| textura | grad_sd antes | depois | Δ | grad_p99 antes | depois | Δ |
|---|---|---|---|---|---|---|
| asfalto | 0,0758 | **0,0251** | −67% | 0,2980 | **0,0941** | −68% |
| calçada | 0,0385 | **0,0134** | −65% | 0,2549 | **0,0824** | −68% |
| concreto | 0,0445 | **0,0190** | −57% | 0,2510 | **0,1373** | −45% |

Escala do texel no mundo:

| textura | mm/texel antes | depois |
|---|---|---|
| asfalto | 12,21 | **4,88** |
| calçada | 5,74 | **3,26** |
| concreto | 7,10 | **5,43** |

## O que mudou

**`scripts/gfx/texture_factory.gd`**

- `_gen_asphalt`: mancha de desgaste passou a ser a leitura dominante
  (amplitude 0,13 em torno do centro); grão por texel caiu de ±0,15 para ±0,05;
  pedriscos ficaram mais raros (0,986→0,995) e mais fracos (+0,30→+0,10).
- `_gen_sidewalk`: variação de tom por placa reduzida; **junta deixou de parecer
  rachadura** — de 2 texels a 0,66 de luminância (~11 mm de linha escura) para
  1 texel a 0,86 com uma transição a 0,95 no texel seguinte (~6 mm de sulco).
  Poros mais raros e de contraste baixo.
- `_gen_concrete`: fbm de 0,30 para 0,14; poros de 0,74 para 0,88 de fator e
  muito mais raros; fissura capilar mais rara e mais rasa.
- `_NORMAL_STRENGTH`: asfalto 0,55→**0,20**, calçada 0,85→**0,32**, concreto
  0,70→**0,28**. O relevo agora complementa a textura em vez de repetir o grão.

**`scripts/scenario/scenario_kit.gd`**

- `uv1_scale`: asfalto 0,16→**0,40**, calçada 0,34→**0,60**, concreto
  0,55→**0,72**. Texel menor no mundo faz a variação de desgaste aparecer em
  escala de pavimento.

## Verificação permanente

`validate_scenario.gd` item **44bh** mede `grad_sd` e `grad_p99` das três
texturas e exige que fiquem abaixo do limite calibrado.

| textura | limite sd | limite p99 | medido sd | medido p99 |
|---|---|---|---|---|
| asfalto | 0,040 | 0,130 | 0,0251 | 0,0941 |
| calçada | 0,025 | 0,120 | 0,0134 | 0,0824 |
| concreto | 0,030 | 0,180 | 0,0190 | 0,1373 |

**Mutation test**: restaurando a amplitude antiga do asfalto, o item falha com
`sd=0,0711 p99=0,2706`. O teste detecta a regressão.

## Suíte

`validate_scenario.gd`: **132 verificações, 0 falhas** (baseline era 119).

## Capturas

`tools/capture_materials.gd` gera vistas rasantes de asfalto, calçada, face do
meio-fio e canteiro para inspeção visual.