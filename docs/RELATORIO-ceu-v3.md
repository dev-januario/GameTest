# Relatório — Correção do céu v3 (nuvens, neblina e Sol)

**Escopo:** corrigir os 5 defeitos do céu reportados (D1–D5) **sem reconstruir** o
sistema. Nuvens e Sol foram evoluídos; Lua, iluminação noturna, sombras, clima,
ciclo dia/noite, câmera, personagem, HUD e GPS ficaram intactos.

**Método:** cada defeito teve a causa confirmada no código **antes** de mexer, e
cada correção foi validada por medição de pixel no engine — não por inspeção
visual. Duas ferramentas de calibração novas foram escritas porque as antigas
mediam a coisa errada.

---

## Resumo dos 5 defeitos

| # | Defeito | Causa raiz confirmada | Correção |
| --- | --- | --- | --- |
| D1 | Listras diagonais no céu | Camada alta (cirros) com anisotropia **~3:1** (`x*0.55` vs `y*1.6`) em alta frequência + threshold duro | `CIRRUS_ENABLED = false` |
| D2 | Nuvens "papel rasgado" | Textura com **ruído de valor** (derivada descontínua) **e** erosão aplicada no **miolo** | Textura Perlin+Worley; erosão × `(1−shape)` |
| D3 | Vãos azuis angulosos no Nublado | Patamares do ruído de valor; limiar caindo no meio de um patamar | Perlin (gradiente) elimina patamares |
| D4 | Neblina incoerente | **`render_mode disable_fog`**: a fog do `Environment` nunca atinge o céu, por construção. E a cor da fog vinha de `amb` (azul de dia) | Uniforms `fog_color`/`fog_sky_mix`; cor neutra |
| D5 | Sol como mancha difusa | `hdr = 7.0` saturava o disco inteiro (limb darkening invisível) + halo com `exp(-sd*3.4)` e `pow(dot,6)*0.42` | `hdr = 2.6`; limb 1.0→0.15; `exp(-sd*7.5)`; `pow(dot,16)*0.18` |

---

## Etapa A — Nuvens

### Textura nova (`tools/make_cloud_noise_v3.py`)

| Canal | Conteúdo | Papel |
| --- | --- | --- |
| R | **Perlin** 4 oitavas | massas (campo suave, sem patamar) |
| G | **Worley invertido** (`1−F1`) | formas **arredondadas** |
| B | Perlin alta frequência | detalhe fino (só corrói borda) |

512², RGB8 + mipmaps = **1.00 MB** de VRAM. Costura medida: 0.018 / 0.024 / 0.043 —
dentro da distribuição normal de diferenças adjacentes (não é emenda).

### Campo e erosão

```
shape = Perlin(R) + (Worley(G) − Perlin(R)) · 0.35
d     = shape·0.75 + detalhe(B)·0.25 − (1−detalhe)·0.22·det·(1−shape)
                     ↑ erosão SÓ na borda: no miolo (shape→1) vale zero
density = smoothstep(0, 1, clamp((d − thr)/0.25, 0, 1))
```

### Cobertura: LUT calibrada em duas etapas

A LUT antiga respondia "que limiar cobre X% do **campo**". O jogador vê a fração
de **céu na tela**, e as duas não coincidem (a projeção planar comprime muito
mais campo por pixel no horizonte; o fade apaga uma faixa inteira).

1. **Quantil do campo** — 400 mil amostras da textura com as mesmas escalas e
   fórmula do shader.
2. **Correção de tela** — `tools/calibrate_cloud_coverage.gd` varre
   `cloud_coverage` no engine e mede a fração de céu que deixa de ser azul. A
   curva medida foi invertida e composta com a etapa 1.

Verificado no engine: **0.30→0.300, 0.48→0.481, 0.55→0.551, 1.00→1.000**.

### Presets (spec)

| Clima | Antes | Agora | Faixa do spec |
| --- | --- | --- | --- |
| Céu limpo | 0.00 | **0.04** | 0–0.10 |
| Parcialmente nublado | 0.20 | **0.48** | 0.40–0.55 |
| Nublado | 0.78 | **0.97** | 0.95–1.0 |
| Chuva | 0.84 | **1.00** | 1.0 |
| Neblina | 0.22 | 0.30 | — |

### Granulação do Nublado

O sombreamento comparava dois campos **dominados pelo canal de detalhe** — ruído
puro de alta frequência. Passou a usar só a **forma**. Granulação medida:
**4.5 → 1.4 e-3** (3.2× menor).

### Relevo na camada cheia

Em cobertura alta, `c_low` satura em 1 e o céu inteiro ficava com o mesmo valor
(cinza chapado). Adicionado `thickness` (espessura além do limiar) que modula o
tom: p5 #7C8189 / p50 #8F939A / p95 #A4A7AC.

---

## Etapa B — Neblina

### O problema estrutural

O sky shader declara `render_mode disable_fog`. Isso significa que a fog do
`Environment` **nunca** toca o céu — não é ajuste de parâmetro, é
impossibilidade. Com Neblina ativa, o cenário ficava enevoado e o céu continuava
azul saturado com nuvens contrastadas: dois mundos diferentes.

### Correção

- 3 uniforms: `fog_color`, `fog_sky_mix`, `fog_cloud_flatten`.
- Mistura **no fim** de `sky()` — cobre céu, nuvens, Sol e Lua (o Sol vira
  clarão difuso, como no mundo real).
- Peso cresce para o horizonte (`mix(1.18, 0.75, up)`) → apaga a emenda com os
  prédios.
- O controlador publica a **mesma** `fog_col` que pinta o cenário: fonte única.
- `FOG_REFERENCE = 0.050` normaliza o peso, para ele não depender do valor de
  `fog` escolhido no preset.
- Alvo claro da fog agora é quase neutro `(0.86, 0.88, 0.90)` — neblina real é
  cinza-esbranquiçada, não azul.

### Medições (`tools/measure_fog_coherence.gd`)

| Métrica | Céu limpo | Neblina (antes) | Neblina (agora) |
| --- | --- | --- | --- |
| Saturação do zênite | 0.263 | **0.263** (idêntica!) | **0.039** |
| Salto de cor prédio↔céu | 0.417 | — | **0.163** |
| Desvio da luma (nuvens) | 0.087 | — | **0.059** |
| `fog_sky_mix` | 0.00 | 0.00 | **0.80** (spec 0.70–0.85) |

A emenda residual de 0.163 vem do albedo próprio dos prédios — a cor do céu no
horizonte já é idêntica à da fog.

---

## Etapa C — Sol

### Causa medida do "disco chapado"

Com `hdr = 7.0` e `limb_dark` de 1.0→0.72, a borda do disco valia
`7.0 × 0.72 = 5.04` antes do tonemap — que com `white = 6.0` ainda mapeia para
**branco puro**. Medido: luma **0.9992 do centro até a borda**. O limb darkening
existia no código e era invisível na tela.

### Causa medida do "halo que lava o céu"

| Termo | Config antiga | Excesso de luma a 30° |
| --- | --- | --- |
| `aura_outer = exp(-sd*k)` | k = 3.4 | ~0.09 |
| `sky_glow = pow(dot,N)·w` | N=6, w=0.42 | ~0.11 |
| **Total** | | **+0.198** |

### Correção

- `hdr = mix(2.60, 1.90, ...)` — acima do threshold de bloom (1.25), sem saturar.
- `limb_dark = mix(1.0, 0.15, pow(r_norm, 1.4))` — gradiente por todo o disco.
- Pesos da aura `2.60/0.38 → 0.60/0.20`; `aura_outer = exp(-sd*7.5)`.
- `sky_glow = pow(dot, 16.0) × 0.18`.

### Medições (perfil radial)

| Raio | Antes (luma) | Agora (luma) | Excesso agora |
| --- | --- | --- | --- |
| 0° (núcleo) | 0.9992 | 0.9992 | +0.695 |
| 1° | 0.9990 | 0.8198 | +0.515 |
| 2° | 0.9872 | 0.7368 | +0.435 |
| 8° | 0.8268 | 0.5388 | +0.233 |
| 30° | 0.5300 | 0.3753 | **+0.060** (era +0.198) |
| 45° | 0.3698 | 0.3037 | −0.001 |

Núcleo 0.999 → borda 0.78: **gradiente real**, disco reconhecível.

### Paleta do céu limpo

Spec: zênite ~#3A78D0, horizonte ~#B5D0EC.

A primeira tentativa (curva de cinzas) **falhou**: previa #3B79CF e o engine
entregava #528ABB. Motivo: o `color_grade.gdshader` faz **split toning** — o
ganho de cada canal depende da **matiz**, não só do valor. Uma rampa de cinzas
não revela isso.

Solução: solver de **malha fechada** (`tools/solve_sky_palette.gd`) que itera
`candidato *= alvo/medido`. Convergiu em 7 iterações.

```
day_zenith  = Color(0.214, 0.487, 1.240)   → medido #4783D3  (dE 0.070)
day_horizon = Color(0.726, 0.998, 1.580)
```

O azul acima de 1.0 é intencional: ACES comprime a faixa clara, então saturação
na tela exige pedir mais que branco no shader.

---

## Desempenho

| Preset | ms/frame | FPS |
| --- | --- | --- |
| Econômico | 2.52 | 397 |
| **Equilibrado** | **5.01** | **200** |
| Alto | 4.44 | 225 |

Nuvens custam **+0.5 a +1.1 ms**. Sem queda no perfil Equilibrado (60 FPS
preservado com folga). Textura: 1.00 MB de VRAM.

---

## Testes

**192 verificações** na suíte atmosférica, **0 falhas**. Todas as 7 suítes
passando (`./run_tests.sh`).

Novos checks de regressão:

- `68g/68h` — LUT: nó de cobertura 1.0 abaixo de todo o campo (Nublado sem vãos)
- `69b–69e` — coberturas nas faixas do spec
- `72/72b–72h` — arquitetura v3: cirros desligada, sem anisotropia, erosão de borda
- `74–74h` — neblina: uniforms, mistura, lobo do horizonte, faixa 0.70–0.85
- `75–75e` — Sol: HDR contido, limb profundo, aura contida, lobo estreito

---

## Ferramentas novas

| Arquivo | Para quê |
| --- | --- |
| `tools/make_cloud_noise_v3.py` | Gera textura Perlin+Worley e **deriva a LUT** |
| `tools/calibrate_cloud_coverage.gd` | Calibra cobertura **na tela** (varre `cloud_coverage`) |
| `tools/measure_fog_coherence.gd` | 3 métricas objetivas de neblina |
| `tools/measure_sky_palette.gd` | Cor do céu em elevações exatas |
| `tools/solve_sky_palette.gd` | Solver de malha fechada da paleta |
| `tools/capture_sky_fix.gd` | Capturas 09:16 nos 4 climas (entrega) |

---

## Armadilhas aprendidas

1. **Métrica de cobertura errada satura a curva.** `b−r > 0.12` conta a **base**
   da nuvem (#8D9BB0, b−r = 0.137) como céu aberto → a curva saturava em 0.92 no
   Nublado. Usar `> 0.20` **e** normalizar pela linha de base (21% do recorte não
   é azul nem com céu limpo, por causa da vinheta).
2. **`set_cloud_override()` obrigatório em ferramentas.** `_apply_sky()`
   reescreve `cloud_coverage` a cada frame; setar o uniform direto é inócuo.
3. **`set_process(false)` + `make_current()` em qualquer calibração.** O
   controlador reescreve os uniforms e o `camera_director` rouba a câmera. Sem
   as duas coisas a medição sai quase constante (0.543→0.569) e a curva é lixo.
4. **Curva de cinzas não calibra cor.** Com split toning no color grade, o ganho
   por canal depende da matiz. Só malha fechada funciona.
5. **Sombreamento não pode usar o canal de detalhe.** A diferença de dois campos
   dominados por alta frequência é ruído — vira granulação.

---

## Preservado (verificado com captura)

Lua (fases, textura NASA, halo direcional), iluminação e sombras noturnas, estados
e transições de clima, ciclo dia/noite, câmera, personagem, HUD, GPS, fog do
cenário. `tools/capture_sky.gd` confirma noite estrelada e lua crescente
inalteradas.

---

## Capturas

- `docs/capturas/ceu-v3/antes/` — estado anterior (09:16, 4 climas × 2 vistas)
- `docs/capturas/ceu-v3/etapaA/` — nuvens corrigidas
- `docs/capturas/ceu-v3/etapaB/` — neblina coerente
- `docs/capturas/ceu-v3/etapaC/` — Sol + paleta final (+ perfis radiais)

---

# Bateria de validação (48 capturas)

`tools/validate_sky_battery.gd` → 5 horários × 4 climas × 2 vistas + giro 360°.

## Correção necessária na própria bateria

A bateria mantinha o **HUD visível**. A primeira análise reportou "listras em
TODOS os 40 frames" e cobertura de céu limpo em 0.59 — era o painel de debug
entrando no recorte, não o céu. Adicionado `HUD.visible = false` na captura.

## Critério de LISTRAS: três métricas erradas antes da certa

Este foi o ponto mais custoso da bateria. Vale registrar porque o erro é sutil
e sedutor:

| Tentativa | Métrica | Por que falhou |
|---|---|---|
| a | `gx/gy` sem piso | Falso positivo em céu **liso**: `h018.5_rain_sun` tinha `gx = 0.0004` (menos de 1 nível de 255, imperceptível) e razão 0.41 porque o divisor era minúsculo |
| b | `gx/gy` só para cima | Falso positivo com razão 1.67 em `h012.0_partly_cloudy_sun` — inspeção 1:1 mostrou nuvem normal. Razão entre duas médias pequenas é ruído |
| c | Autocorrelação, valor absoluto | Falso positivo em **todos** os 40 frames: lag 3 de qualquer campo suave já vale 0.97 |
| **d** | **Saliência local da autocorrelação** | **Correta** |

A métrica correta mede o quanto um lag sobe **acima da tendência dos vizinhos**.
Repetição produz "degraus"; nuvem decai de forma monótona.

**Validação contra caso sintético** (o que faltava nas tentativas a–c):

| Entrada | Saliência |
|---|---|
| Listra periódica de 9 px | 0.229 |
| Listra periódica de 5 px | 0.682 |
| Campo suave (sem listra) | 0.0003 |
| **Pior frame real (40)** | **0.0028** |

Três ordens de grandeza de separação. Limiar adotado: 0.05.

## Resultado

| Critério | Resultado |
|---|---|
| Listras (saliência) | **0.0028** contra limite 0.05 — nenhuma |
| Costura no giro 360° | **1.61** de isolamento contra limite 5.0 — nenhuma |
| Estiramento no horizonte | gx/gy entre 0.90 e 1.23 em todas as 6 faixas — isotrópico |
| Cobertura céu limpo (dia) | **0.983** de azul |
| Cobertura Parcial | **0.457** (spec 0.45–0.60) |
| Cobertura Nublado | **0.003** de azul (spec ≤0.10) |
| Cobertura Chuva | **0.000** de azul |
| Contraste das nuvens | 0.107 / 0.036 / 0.022 — todas com variação |
| Saturação da neblina | 0.363 no limpo (bem acima da neblina) |

**48 capturas, todos os critérios de aceitação do spec aprovados.**

Ferramenta nova: `tools/analyze_sky_battery_v3.py`.
Capturas: `docs/capturas/ceu-v3/bateria/`.
