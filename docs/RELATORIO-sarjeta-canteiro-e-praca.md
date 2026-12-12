# Relatório — sarjeta na guia do canteiro e na borda da praça

Change OpenSpec: `add-gutter-to-median-and-plaza-edges` (2026-12-12).

## Objetivo

Cumprir o requisito "Uniform curb profile on every raised edge" de
`openspec/specs/urban-surface-continuity/spec.md`: a guia do canteiro central e a
borda da praça voltada para a rua passam a ter o mesmo perfil das guias da rua,
com pano de sarjeta do lado da pista, face inclinada, chanfro e topo.

## O que mudou

| Onde | Antes | Depois |
|---|---|---|
| Guia do canteiro (laterais, cantos e ponta) | Sem pano de sarjeta | Perfil completo, com pano visível em todo o contorno |
| Ciclovia | Tinta de `\|z\| = 3,00` a `4,60` | Tinta de `\|z\| = 3,35` a `4,60`, com o pano ocupando de `3,00` a `3,35`. A borda interna ganha uma saia vertical de 6 mm |
| Frente da ponta do canteiro | Tira de asfalto `5,65 < \|x\| ≤ 6,00` mais recortes de raio `R` | Pano da ponta em `5,65–6,00` e recortes de asfalto em volta do raio externo do pano (`R + GW = 1,55`) |
| Asfalto da rua junto à praça | Até `\|z\| = 46,00` | Até `\|z\| = 45,65`, com o pano da praça de `45,65` a `46,00` |
| Guia da praça | De `x = −8` a `+8`, sem sarjeta, com tampas | De `x = −6` a `+6`, com sarjeta e meia-esquadria com as guias da rua |
| Calçada da rua junto à praça | Até `\|z\| = 46,0` | Até `\|z\| = 46,2`, onde começa a laje da praça |

A meia-esquadria funciona assim: as duas guias que se encontram no canto usam,
na estação comum, o outward diagonal `(sx, sz)`, que é a soma dos dois outwards.
Cada ponto do perfil cai na interseção das duas retas deslocadas, e as duas
guias geram a mesma seção, com vão zero (`44cn`: 0,0000 mm).

## Validação

| | Antes | Depois |
|---|---|---|
| `tools/validate_scenario.gd` | 144 checagens, 0 falhas | 150 checagens, 0 falhas |
| Malhas (draw nodes) | 186 | 186 |
| Triângulos | 35.875 | 36.495 (+620) |

Checagens novas ou alteradas em `tools/validate_scenario.gd`:

- `19b`: a tinta da ciclovia começa em `|z| = AVE_BIKE_INNER + GUTTER_W`.
- `44bg`: canteiro e praça passam a exigir o pano de sarjeta.
- `44cc`: antes da face da ponta vem o pano (concreto abaixo da pista) e, antes
  dele, o asfalto.
- `44ce`: a continuidade da guia do canteiro passa a incluir os pontos do pano.
- `44cl`: o pano do canteiro é visível de cima em todo o contorno (576
  amostras).
- `44cm`: o pano da praça é visível de cima ao longo da borda da rua (180
  amostras).
- `44cn`: o canto praça × rua fecha em meia-esquadria (seção compartilhada nos 4
  cantos).
- `44co`: o canto praça × rua não tem superfície coplanar nem chão exposto
  (10.168 amostras).
- `44cp`: o recorte de asfalto da ponta segue o raio externo do pano.

Antes da implementação, `19b`, `44bg`, `44cc`, `44ce`, `44cl`, `44cm`, `44cn` e
`44cp` falhavam no código antigo. `44co` já passava e fica como proteção contra
regressão.

Suíte completa (`./run_tests.sh`): as 7 suítes passaram, com 0 falhas:

| Suíte | Checagens |
|---|---|
| `validate_project` | sem falhas |
| `validate_movement` | 198 |
| `validate_scenario` | 150 |
| `validate_scenario_runtime` (inclui `21c`/`21d` da ponta do canteiro) | 32 |
| `validate_time` | 22 |
| `validate_atmosphere` | 198 |
| `validate_occlusion` (framebuffer real) | 3 |

## Capturas

Geradas por `tools/capture_median_end.gd` (que ganhou as vistas `praca_borda`,
`praca_canto`, `topo_praca_canto` e `topo_praca`), em `docs/capturas/sarjeta/`,
com o sufixo `_antes` ou `_depois`:

| Vista | O que observar |
|---|---|
| `ponta_leste`, `ponta_oeste` | Pano contornando a ponta e os cantos arredondados, com a ciclovia encostada no pano |
| `topo_ponta_leste`, `topo_ponta_oeste` | Pano contínuo nas laterais, nos cantos e na ponta; recortes de asfalto sem chão |
| `avenida_da_rua` | Ciclovia começando na borda do pano |
| `praca_borda`, `topo_praca` | Pano ao longo de toda a borda da praça |
| `praca_canto`, `topo_praca_canto` | Canto praça × rua em meia-esquadria, sem vão nem degrau |
| `esquina_pn`, `esquina_np`, `topo_esquina_*` | Esquinas da rua sem mudança (controle) |

## Fora do escopo

As sarjetas novas não têm boca de lobo nem película de escoamento da chuva. Na
chuva, a película da guia da rua passa alguns centímetros sobre a metade do
canto em meia-esquadria que pertence à praça, 4 mm acima do pano.
