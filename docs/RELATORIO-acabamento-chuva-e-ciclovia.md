# Relatório — borda da ciclovia e acabamento da guia molhada

Change OpenSpec: `fix-bike-lane-edge-and-wet-curb-details` (2026-12-12).

## Objetivo

Corrigir três defeitos de acabamento encontrados ao conferir a chuva, a noite e a
câmera rasante depois da change `add-gutter-to-median-and-plaza-edges`:

1. Linha verde na borda **externa** da ciclovia (`|z| = 4,60`), visível da altura
   da câmera do jogador.
2. Película de água da guia da rua passando ~0,3 m sobre a metade do canto em
   meia-esquadria que pertence à praça.
3. Reflexo em blocos nos arcos molhados das guias: um segmento inteiro acendia
   de cada vez, porque as normais eram planas por triângulo.

## O que mudou

| Onde | Antes | Depois |
|---|---|---|
| Ciclovia, borda externa (`\|z\| = 4,60`) | Tinta 6 mm acima da pista sem parede; a fresta deixava ver a grama de fundo | Saia vertical de 6 mm, igual à da borda interna |
| Película da guia da rua junto à praça | Terminava num corte reto, passando sobre o pano da praça | Termina na diagonal da meia-esquadria (`build_gutter_flow()` usa o mesmo outward de esquadria da malha da guia) |
| Arcos das guias (esquinas da rua e cantos do canteiro) | Normal plana por triângulo | Normal de sombreamento por estação: segmentos vizinhos dividem a normal ao longo da curva, e as arestas do perfil (sarjeta, face, chanfro, topo) continuam vivas |

Para as normais suaves, `ScenarioMesh` ganhou um buffer `_nrm` paralelo às
posições, com `Vector3.ZERO` como sentinela de "normal plana", e o método
`quad_smooth()`. Só `commit()` usa esse buffer; toda malha que não chama
`quad_smooth()` sai com as mesmas normais de antes. `_curb_section()` devolve
`band_normals` (uma por faixa do perfil), e `swept_sections()` as usa quando
presentes. Na meia-esquadria a normal usa o outward da própria guia, para a
quina não arredondar.

## Validação

| | Antes | Depois |
|---|---|---|
| `tools/validate_scenario.gd` | 150 checagens, 0 falhas (154 com as novas: 3 falhas) | 154 checagens, 0 falhas |
| Malhas (draw nodes) | 186 | 186 |
| Triângulos | 36.495 | 36.499 (+4, os 2 quads da saia externa) |

Checagens novas em `tools/validate_scenario.gd` (`_test_wet_edge_details()`):

- `44cq`: as 4 bordas da ciclovia (`|z| = 3,35` e `4,60`) fecham até a pista
  com uma parede vertical. Antes: 2/4.
- `44cr`: as películas da guia da rua junto à praça não passam da diagonal da
  meia-esquadria e terminam nela. Antes: 8 vértices além, 0 na diagonal.
- `44cs`: nos pontos internos dos arcos, cada ponto do perfil tem no máximo 2
  normais distintas (uma por faixa). Antes: até 4.
- `44ct`: as arestas do perfil continuam vivas nos arcos (proteção contra
  suavizar demais). Já passava.

Suíte completa (`./run_tests.sh`): as 7 suítes passaram, com 0 falhas:

| Suíte | Checagens |
|---|---|
| `validate_project` | sem falhas |
| `validate_movement` | 198 |
| `validate_scenario` | 154 |
| `validate_scenario_runtime` | 32 |
| `validate_time` | 22 |
| `validate_atmosphere` | 198 |
| `validate_occlusion` (framebuffer real) | 3 |

## Capturas

Geradas por `tools/capture_wet_edges.gd` (novo), em `docs/capturas/acabamento/`,
com o sufixo `_antes` ou `_depois`:

| Vista | O que observar |
|---|---|
| `ciclovia_ext_h030`, `_h100`, `_h142` | Borda externa da ciclovia vista da pista, com a câmera a 0,30, 1,00 e 1,42 m: sem linha verde |
| `chuva_praca_canto`, `chuva_praca_canto_topo` | Película da guia da rua terminando na diagonal do canto com a praça |
| `noite_chuva_esquina` | Reflexo dos postes correndo contínuo pelo arco da esquina |
| `noite_chuva_canteiro`, `chuva_canteiro` | Canto arredondado da ponta do canteiro molhado, sem segmento aceso isolado |

Contagem de pixels verdes logo abaixo da tinta da ciclovia (54 colunas
amostradas por imagem):

| Vista | Antes | Depois |
|---|---|---|
| `ciclovia_ext_h030` | 50 | 0 |
| `ciclovia_ext_h100` | 47 | 0 |
| `ciclovia_ext_h142` | 36 | 0 |

## Fora do escopo

- As sarjetas do canteiro e da praça continuam sem película de escoamento na
  chuva.
- `commit_tiled`, `commit_in_rect` e `commit_smooth` ignoram as normais
  explícitas. Hoje só a malha da guia (`commit()`) usa `quad_smooth()`.
