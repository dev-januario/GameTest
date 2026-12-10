# Relatório — remoção de semáforos e placas (mantidos os postes)

> Remoção de todo o mobiliário de trânsito (semáforos e placas verticais) do
> cenário experimental, mantendo apenas os postes de iluminação pública.

## Pedido

Remover todos os semáforos e placas; deixar apenas os postes.

## O que foi removido

- **Semáforos** (`_build_signals()`): mastro, braço sobre a pista, caixa do
  semáforo, lentes vermelho/âmbar/verde e caixas de colisão. 4 semáforos.
- **Placas** (`_build_signs()`): PARE, orientação, pedestre e velocidade 30 —
  chapas, postes e colisão. 8 placas.
- **Código morto associado:**
  - `ScenarioPlan.signal_specs()` e `sign_specs()`.
  - Materiais do kit: `signal_body`, `signal_red/amber/green`,
    `sign_pole/red/white/blue/green/yellow` e o `pole` (usado só pelo semáforo).
  - Primitivas de malha `disc()`, `plate()`, `triangle_sign()` (usadas só por
    semáforos/placas).
  - Contadores `signals`/`signs` em `stats`; trecho do resumo da HUD.
  - Loops de semáforo/placa em `_near_urban_furniture()` (limpeza de árvores).
  - `VISIBILITY_RANGE_KEYS` (todas as chaves eram `sign_*`) e o bloco de LOD por
    Visibility Range que só se aplicava a elas.

## O que foi preservado (intacto)

- **Postes de iluminação** (`_build_lamps()`, `lamp_specs()`, materiais
  `lamp_pole`/`lamp_lens`, `LAMP_NO_CAST_SHADOW`, iluminação em
  `scenario_lights.gd`). Contagem: **32 postes**.
- Estradas, calçadas, meio-fios, sarjetas, bocas de lobo, ciclovia, casas, lotes.

## Decisões

- **Remoção na origem** (não ocultar): evita geometria/material/estatística
  mortos.
- **`_emissive()` mantido**: ainda usado por `lamp_led`/`lamp_lens`.
- **Item de teste 66 removido**: o LOD por Visibility Range existia **só** para as
  placas; sem elas, a feature deixa de existir. Registrado no teste como
  comentário.

## Testes

`./run_tests.sh`: **7/7 suítes passaram**, zero `[FAIL]`.

- `tools/validate_scenario.gd` (itens 20–23 substituídos):
  - `20` — sem contadores de semáforo/placa.
  - `21` — nenhum semáforo presente (0).
  - `22` — nenhuma placa presente (0).
  - `23` — postes de iluminação preservados.
  - `23b` — contagem de postes bate com a especificação (32).
- Demais itens (44a–44au, esgoto, esquinas, marcações, etc.) seguem verdes.

## Desempenho

| | draws | prims |
| --- | --- | --- |
| antes (spawn) | 246 | 214 888 |
| depois (spawn) | 216 | 213 130 |

**−30 draw calls** e −1.758 primitivas (remoção das malhas de semáforo/placa). Sem
regressão; ganho de desempenho.

## Evidências visuais

Em `docs/capturas/furniture2_*.png`:

- `furniture2_cross.png` — cruzamento sem semáforos e sem placas.
- `furniture2_avenue.png` — avenida com os postes de iluminação preservados.
