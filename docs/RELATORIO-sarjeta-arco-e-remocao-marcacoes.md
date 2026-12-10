# Relatório — sarjeta do arco completa e remoção das marcações

> Correção de dois pontos de acompanhamento após o trabalho de esquinas
> arredondadas. Medições feitas com sondas read-only (pilha de superfícies por
> ponto XZ) sobre a cena em execução.

## Sintomas relatados

1. **A faixa da sarjeta na esquina "para pela metade".** A calçada está
   arredondada, mas a faixa de sarjeta só aparecia na metade mais próxima da
   guia reta; a metade do arco ficava faltando.
2. **Todas as faixas das ruas erradas.** Remover todas as marcações pintadas
   (linhas, divisórias, vagas, retenção, zebras). A **ciclovia** é a única certa
   e deve ser mantida.

## Causa raiz (medida)

### Ponto 1 — sarjeta enterrada (duas causas somadas)

a) **Caixa de asfalto do cruzamento.** `_build_asphalt()` desenhava um quad
   cobrindo `x[-8,8] × z[-16.1,16.1]` em `y = ROAD_Y = 0.020`, por cima do pano
   de sarjeta do arco (`curb`, `y ≈ 0.002–0.006`).

b) **Triangulação em leque do fillet.** `ScenarioMesh.polygon_up` triangulava o
   polígono em leque a partir do vértice 0. O polígono do fillet de asfalto é
   **côncavo** (o arco "entra" para dentro), então o leque gerava um triângulo
   `(e1, e2, canto)` que cobria pontos **fora** do polígono — inclusive a faixa
   de sarjeta. Prova:

   | verificação | resultado |
   | --- | --- |
   | `is_point_in_polygon((6.01,14.11), fillet)` | **false** |
   | triângulo do leque `(5.65,14.8)(5.65,13.25)(7.2,13.25)` cobre o ponto | **true** |

   Ou seja: o asfalto "vazava" sobre a sarjeta mesmo fora da caixa do cruzamento.

### Ponto 2 — marcações

`_build_markings()` gerava `M_mark_white` e `M_mark_yellow`. A ciclovia é uma
malha separada (`M_bike`, em `_build_median()` → `_bike_strip()`), independente
das marcações.

## Correção

### 1) Sarjeta do arco completa

- **Caixa do cruzamento encolhida** para `x[-8,8] × z[±AVE_BIKE_OUTER]`
  (`z[-4.6,4.6]`): cobre só o gargalo do canteiro/ciclovia (interrompidos no
  cruzamento), sem tocar a sarjeta do arco.
- **Triangulação corrigida** em `ScenarioMesh.polygon_up/down`: passou a usar
  `Geometry2D.triangulate_polygon` (ear-clipping), que aceita polígonos côncavos.
  O fallback em leque só é usado se a triangulação falhar.

Resultado (sonda):

| ponto | antes | depois |
| --- | --- | --- |
| `(6.01,14.11)` | `asphalt 0.0200` ×2, `curb 0.0063` | **`curb 0.0063`** |
| `(6.5,13.8)` | `asphalt 0.0200` ×2, `curb …` | **`curb 0.0126`, `curb 0.0020`** |

O arco inteiro (9 amostras × 4 cantos) agora tem `curb` no topo — **0/36
enterrados**. E continua **0 grama** exposta nas 4 esquinas.

### 2) Marcações removidas, ciclovia mantida

- Removidos: `_build_markings()` + chamada; helpers `_strip_z`, `_strip_x`,
  `_dashes_z`, `_dashes_x`, `_add_zebra_across_x`, `_add_zebra_across_z`;
  materiais `marking_white`/`marking_yellow` e `_marking_mat` no kit; constantes
  `CROSSWALK_*`; chaves `mark_white`/`mark_yellow` das listas de superfície.
- Mantidos intactos: `M_bike` (`kit.bike_lane`), `_bike_strip()`, larguras.

## Medições após a correção

- **Sarjeta no arco:** `0/36` enterrados (44au).
- **Grama nas 4 esquinas:** `0/3100` (44am).
- **Marcações:** `0` malhas brancas/amarelas (teste 17).
- **Ciclovia:** presente, cobre `x[-50,50] × z[-4.6,4.6]` em `ROAD_Y+0.006`
  (teste 18–19).

## Desempenho

| | draws | prims |
| --- | --- | --- |
| antes (spawn) | 248 | 215 204 |
| depois (spawn) | 246 | 214 888 |

2 draw calls a menos (as duas malhas de marcação) e −316 primitivas. Sem
regressão; ganho marginal.

## Testes

`./run_tests.sh`: **7/7 suítes passaram**, zero `[FAIL]`.

- Novos/atualizados em `tools/validate_scenario.gd`:
  - `44au` — sarjeta visível no arco inteiro.
  - `17` — nenhuma marcação branca/amarela presente.
  - `18` — ciclovia presente (única pintura de pista).
  - `19` — ciclovia cobre a faixa correta.
- `tools/validate_atmosphere.gd`: item `40` passou a verificar a ausência do
  material de marcação e a presença do material da ciclovia (o antigo teste de
  retrorrefletividade da tinta ficou obsoleto).
- Itens 44a–44at (perfil, larguras, colisão, sarjeta, esgoto, esquinas) seguem
  verdes.

## Constantes

- Caixa do cruzamento: `z = ±AVE_BIKE_OUTER` (±4.6 m).
- Fillet/laje: triangulação por `Geometry2D.triangulate_polygon`.

## Evidências visuais

Em `docs/capturas/infra2_*.png`:

- `infra2_corner_ne_persp.png` / `infra2_corner_ne_top.png` — sarjeta no arco
  inteiro.
- `infra2_avenue_bike.png` — avenida sem faixas, com a ciclovia vermelha.
