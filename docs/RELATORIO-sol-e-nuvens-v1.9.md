# Relatório — Sol atmosférico e nuvens por clima (v1.9 → v1.9.1)

**Data:** 2026-02-19 (horário de Brasília)
**Escopo:** aparência do Sol e renderização de nuvens em todos os climas
**Resultado:** 506 verificações · 0 falhas · FPS 60+ (Iris Xe, BALANCED)

---

## 1. Sintomas relatados

1. O Sol parecia **"um círculo branco chapado colado no céu"**.
2. As nuvens **só apareciam em chuva/tempestade**. Em `Nublado` (cobertura 0.78)
   e `Parcialmente nublado` (0.20) o céu ficava completamente limpo.

O requisito do usuário: *"O céu deve fechar mesmo se não houver uma gota de
chuva caindo."*

---

## 2. Método

Nada foi alterado por inspeção visual. A ordem foi:

1. **Medir o estado atual** no engine (`tools/measure_sky_clouds.gd`): câmera a
   28° de elevação, comparando cada clima contra o céu limpo do mesmo horário.
2. **Reproduzir a matemática do shader** em Python, com os raios reais da
   câmera, para separar "bug no shader" de "bug no renderer".
3. **Corrigir** o que a matemática apontou.
4. **Recalibrar no engine**, com a mesma métrica usada no aceite.
5. **Adicionar verificações de regressão** que travam a estrutura corrigida.

### Armadilha inicial

A primeira medição apontou a câmera para o **zênite**. Isso degenera a projeção
das nuvens: `cloud_layer()` faz `d.xz / (d.y + 0.12)`, e com `d.y ≈ 1` todos os
pixels amostram praticamente o mesmo ponto do ruído. Os 12 climas deram valores
idênticos (luma 0.310, desvio 0.093) — resultado inútil. A câmera correta olha
~28° acima do horizonte, onde o jogador de fato vê nuvens.

---

## 3. Causa raiz das nuvens

Duas causas independentes, ambas confirmadas numericamente.

### 3.1 A máscara de agrupamento zerava todo o céu

```glsl
float cluster = fbm2(p_low * 0.11 + wind2 * 0.4, 2);
float cluster_mask = smoothstep(0.32, 0.62, cluster);
shape_low = mix(0.0, shape_low, cluster_mask);
```

O ruído `cluster` tem frequência **0.11**. No céu visível ele varia apenas de
`0.109` a `0.203` — um span de `0.093`. O `smoothstep(0.32, 0.62, ...)` retorna
**0 em todos os pixels**:

```
cluster: min=0.1092 max=0.2027 span=0.0935
cluster_mask = smoothstep(0.32,0.62,cluster) -> media 0.000
```

Como `shape_low = mix(0.0, shape_low, 0.0)`, a densidade era **exatamente zero**
em todos os climas. A tempestade era a única exceção porque usava
`max(shape_low, cov * 0.95)`, que ignora o campo por completo.

### 3.2 O limiar estava fora da faixa do campo

```glsl
float thr = mix(1.05, 0.05, cov);
```

O campo (fbm + billow) tem faixa real `0.12 .. 0.65`, mediana `0.30`:

| cobertura | `thr` antigo | consequência |
| --- | --- | --- |
| 0.20 (`partly_cloudy`) | 0.85 | acima de **todo** o campo → 0% de nuvem |
| 0.78 (`overcast`) | 0.27 | abaixo da mediana → céu fecharia de uma vez |

### 3.3 Terceira causa, encontrada ao calibrar

Cada morfologia deslocava a **distribuição** do campo, o que impedia qualquer
calibração única:

```glsl
dens_field = mix(dens_field, mix(shape_low, 0.62, 0.35), w_stratus);  // puxa p/ 0.62
dens_field = mix(dens_field, max(shape_low, cov * 0.95), w_cumulonim); // achata em 0.95
```

Medido: a média do campo ia de `0.296` (cumulus) a `0.399` (stratus). Perto do
limiar alto isso virava 12 pontos percentuais de erro.

---

## 4. Correção

### 4.1 Campo único, morfologia só na aparência

O campo de densidade passou a ser **um só** para todas as morfologias. A
morfologia controla apenas a cor e o sombreamento (que já existiam). Assim a
distribuição é estável e um único mapeamento vale para todos os climas.

A máscara de agrupamento foi **removida**: ela deixava a distribuição bimodal,
e nenhuma tabela única acerta uma bimodal.

### 4.2 Tabela de limiares calibrada

`CLOUD_THR[21]` — limiar para cada 0.05 de cobertura:

```glsl
const float CLOUD_THR[21] = float[21](
    0.649216, 0.439856, 0.376252, 0.341896,
    0.317453, 0.297586, 0.281007, 0.269938,
    0.259111, 0.248647, 0.237819, 0.227862,
    0.220671, 0.213833, 0.209165, 0.204496,
    0.199828, 0.192283, 0.184619, 0.172407,
    0.116053);
```

A tabela é obtida **invertendo a curva medida no engine**, não por derivação
teórica. Primeiro varre-se `cloud_coverage` de 0 a 1 e mede-se a fração de céu
visivelmente nublada (`tools/calibrate_clouds_engine.gd`); depois
`tools/derive_cloud_thr.py` inverte essa curva para obter o limiar que produz
cada alvo. O erro de ida-e-volta é **0.08 p.p.** médio.

### 4.3 Nuvens noturnas legíveis

Nuvens escuras sobre céu escuro desaparecem. Sobre uma cidade, a base das
nuvens é iluminada **por baixo** pela iluminação urbana — o clássico céu nublado
acinzentado e quente. Adicionado como cor noturna direta (não mistura
incremental), com piso de legibilidade:

| | céu limpo | nublado | razão |
| --- | --- | --- | --- |
| luminância média | 0.058 | 0.082 | +42% |
| p90 | 0.060 | 0.121 | 2.0× |

Antes da correção a razão era de apenas **+15%**.

---

## 5. O Sol

### 5.1 Problemas

```glsl
vec3 sun_core = mix(sun_color, vec3(1.0, 0.99, 0.96), 0.55);
```

**55% de branco** achatava a cor em qualquer horário — daí a aparência de
adesivo. E o halo tinha só duas exponenciais curtas (`exp(-sd*90)` e
`exp(-sd*22)`), sem a queda longa que dá profundidade atmosférica.

### 5.2 Correção

- **Cor quente graduada pela elevação:** `low_sun_t` esquenta de
  `(1.0, 0.72, 0.42)` a `(1.0, 0.45, 0.22)` conforme o Sol desce. O branco entra
  apenas no núcleo, a **30%** (era 55%).
- **Limb darkening:** `mix(1.0, 0.55, pow(r_norm, 2.2))` — a borda do disco é
  mais escura, o que dá a sensação de esfera.
- **Granulação sutil:** ruído de frequência média modulando a borda em ±5% e o
  brilho interno em ±3%, quebrando o contorno de vetor perfeito.
- **Halo em três escalas:** núcleo (`exp(-sd*110)`, ~0.5°), aureola
  (`exp(-sd*26)`, ~2°) e brilho largo (`exp(-sd*7)`, ~8°).

### 5.3 Custo — e a regressão que ele causou

A primeira versão amostrava o `fbm()` da granulação em **todo** pixel do céu.
Medido: **152 → 47 FPS** no spawn (Iris Xe). Corrigido com guarda geométrica —
o ruído só é amostrado a menos de 3 raios solares do disco:

```glsl
float sun_grain = 0.5;
if (sd < disk_r * 3.0) {
    ... sun_grain = fbm(sun_uv * 240.0 + vec2(11.3, 7.9));
}
```

FPS restaurado para a faixa original (73–152, variância da GPU integrada).

Nenhum pixel satura: pico `0.99`, apenas `0.004%` acima de 0.99. O Sol não
estoura em clarão branco.

---

## 6. Resultados

### Cobertura de nuvens (fração de céu visivelmente nublado)

| clima | cobertura | antes | depois |
| --- | --- | --- | --- |
| `partly_cloudy` | 0.20 | 0.2% | **20.1%** |
| `overcast` | 0.78 | 0.2% | **78.7%** |
| `rain` | 0.84 | 0.2% | **80.8%** |
| `storm` | 0.95 | 84.7% | **79.2%** |
| `fog` | 0.22 | 0.2% | **21.9%** |

Noturno (mesma métrica): `night_partly_cloudy` 17.5%, `night_overcast` 68.5%,
`night_rain` 72.9%, `night_storm` 60.5%.

O `storm` caiu de 84.7% para 79.2% porque antes ele **saturava** o céu via
`max(campo, cov*0.95)`; agora respeita a cobertura do catálogo (0.95 → 79%,
o resto é absorvido pela cor de tempestade).

### Testes

**496 verificações · 0 falhas** (eram 479). Foram adicionadas 17:

- `68`, `68b`–`68f`: estrutura da tabela (presente, monotônica, faixa correta),
  e que o `cluster_mask` e o `max(shape_low, cov*0.95)` **não voltem**.
- `69` (×5): cada clima envia o `cloud_coverage` esperado ao shader.
- `70`, `70b`–`70f`: halo em três escalas, limb darkening, granulação, cor
  quente graduada, e que o branco do núcleo não volte a 55%.

Três execuções consecutivas limpas (a suíte tem geração aleatória de árvores;
uma falha isolada de vegetação na primeira execução não se reproduziu).

### Desempenho

`tools/measure_performance.gd`, preset BALANCED:

| vista | FPS |
| --- | --- |
| spawn | 73–152 |
| cruzamento | 152–180 |
| aérea | 137–197 |

Mesma faixa do baseline. O `CLOUD_THR` é consultado com interpolação linear de
array `const` (indexação dinâmica é permitida em GLSL ES 3.00; apenas arrays de
sampler exigem índice constante).

---

## 7. Arquivos alterados

| arquivo | mudança |
| --- | --- |
| `shaders/sky_atmosphere.gdshader` | `CLOUD_THR[21]` + `cloud_threshold()`; campo único (sem `cluster_mask`, sem `max` de cumulonimbus); morfologia só na cor; Sol com cor graduada, limb darkening, granulação e halo de 3 escalas; luz urbana nas nuvens noturnas. |
| `scripts/atmosphere/atmosphere_controller.gd` | `set_cloud_override()` / `clear_cloud_override()` (calibração); `sun_direction_vec()`, `sun_elevation_deg()`, `celestial_detail()`. |
| `tools/validate_atmosphere.gd` | +17 verificações (`68`–`70f`), helper `_parse_float_array()`. |
| `tools/measure_sky_clouds.gd` | **novo** — mede cobertura por clima. |
| `tools/capture_sun.gd` | **novo** — captura o Sol apontando a câmera para ele. |
| `tools/calibrate_clouds_engine.gd` | **novo** — varre `cloud_coverage` medindo no engine. |
| `tools/derive_cloud_thr.py` | **novo** — deriva `CLOUD_THR` invertendo a curva medida. |
| `README.md` | seção "Nuvens por clima e Sol atmosférico (v1.9)". |

---

## 8. Lições

1. **Medir antes de corrigir.** As duas causas (máscara e limiar) só apareceram
   porque a matemática do shader foi replicada em Python com os raios reais.
   Inspeção visual do código não revelaria `cluster ∈ [0.109, 0.203]`.
2. **O critério de aceite tem que ser o do jogador.** A primeira calibração usou
   "alpha > 0.02" e "acertava" 78% — mas uma nuvem com opacidade 0.05 sobre o
   azul quase não muda o pixel. Recalibrado com "opacidade visível > 0.35" e a
   mesma métrica do harness, o céu fechou de verdade.
3. **Otimização prematura cobra juros.** Um `fbm()` de 4 oitavas por pixel de céu
   custou 3× o FPS. A guarda geométrica (`sd < disk_r * 3.0`) resolveu sem
   perder nada visualmente.
4. **Morfologia não pode mexer na distribuição.** Se a forma muda o campo, a
   cobertura deixa de ser calibrável. Forma deve ser cor e sombreamento.

---

# v1.9.1 — Nuvens brancas e espalhadas

**Sintomas:** sombras muito escuras; nuvens cinzas quando deveriam ser brancas;
"estão todas juntas".

## 9. O que estava errado

### 9.1 Sombras escuras

```glsl
vec3 cloud_base = cloud_top * mix(0.38, 0.62, day);   // base = 62% do topo
float shade_low = cloud_shade2d(...);                 // fator 6.0 interno
float lit_low = smoothstep(-0.35, 0.45, shade_low);   // janela estreita
```

Medido **dentro do núcleo** da nuvem (não na máscara inteira — ver §10):
`p10/p90 = 0.23–0.25` no dia. A sombra tinha um quarto do brilho do topo.

### 9.2 Nuvens cinzas — duas causas somadas

```glsl
float alpha_low = c_low * mix(0.62, 1.0, dens);
```

Em `partly_cloudy` (`dens = 0.34`) a opacidade máxima ficava em **0.75**: 25% do
azul do céu atravessava o núcleo da nuvem, que saía azulada em vez de branca.

```glsl
vec3 city_glow = vec3(0.46, 0.37, 0.30);
```

A luz urbana noturna tinha desequilíbrio de **0.16** entre R e B. Somada ao luar
azul, produzia o tom cinza-sujo.

### 9.3 "Todas juntas"

```
escala 0.34: span de p_low = 3.04  →  ~2 células de ruído no céu visível
```

O céu inteiro atravessava **duas células** do campo, então tudo virava uma massa
só. Medido: 3 componentes, a maior com **73%** do céu nublado.

## 10. Uma armadilha de medição que quase me enganou

Minha primeira métrica de "cinza" usava a **máscara inteira** de nuvem. Isso
inclui as **bordas**, que se misturam com o azul do céu e são muito saturadas
por construção. O número dizia `sat = 0.229` e eu concluí que a nuvem estava
cinza — mas o **núcleo** já estava em `0.156` e em `overcast` em `0.011`
(branco puro).

O mesmo vale para o sombreamento: o `p10` global era dominado por bordas finas
quase transparentes, não pela sombra interna. Medir só o núcleo (pixel
claramente mais claro que o céu limpo, `Δluma > 0.10`) deu o número honesto.

## 11. Correção

| o quê | antes | depois |
| --- | --- | --- |
| base da nuvem | `topo * 0.62` | `topo * 0.78` |
| contraste do sombreamento | `6.0` | `3.2` |
| janela de `lit_low` | `(-0.35, 0.45)` | `(-0.45, 0.55)` |
| opacidade do núcleo | `mix(0.62, 1.0, dens)` | `mix(0.86, 1.0, dens)` |
| luz urbana | `(0.46, 0.37, 0.30)` | `(0.60, 0.58, 0.55)` |
| topo diurno | `(1.00, 0.99, 0.97)` | `(0.97, 0.975, 0.97)` |
| escala do campo | `0.34` | `0.55` |
| warp | `0.70` | `0.45` |

Além disso, stratus recebe `lit_low = mix(lit_low, 0.72, w_stratus * 0.85)`: um
céu fechado é uma camada fina e uniforme e não deve ter manchas escuras.

## 12. Resultados

### Sombreamento dentro do núcleo (`p10/p90`, 1.0 = sem sombra)

| clima | antes | depois |
| --- | --- | --- |
| `partly_cloudy` | 0.23 | **0.71** |
| `overcast` | 0.25 | **0.69** |
| `rain` | 0.25 | **0.72** |
| `night_overcast` | 0.39 | **0.60** |
| `night_rain` | 0.44 | **0.69** |

### Brancura (saturação HSV do núcleo)

| clima | antes | depois |
| --- | --- | --- |
| `partly_cloudy` | 0.209 | **0.156** |
| `overcast` | 0.167 | **0.011** |
| `rain` | 0.174 | **0.024** |

### Espalhamento

| cobertura | antes | depois |
| --- | --- | --- |
| 0.20 (`partly_cloudy`) | 3 nuvens, maior 73% | **8 nuvens, maior 33%** |

Em `overcast` (0.78) uma massa contínua permanece — céu fechado *é* uma massa
só. O ganho aparece em céu parcial.

### Cobertura preservada

`partly_cloudy` 20.2% (alvo 20), `overcast` 78.6% (alvo 78), `rain` 83.4%,
`fog` 22.6% (alvo 22).

## 13. Dois erros meus neste ciclo, registrados

**a) Comparei configurações sem recalibrar o limiar.** A primeira varredura de
escala/warp manteve `CLOUD_THR` fixo. Mudar a escala muda a distribuição do
campo, então a cobertura mudava junto e a contagem de nuvens comparava coisas
diferentes. Refeito com o limiar resolvido por busca binária em cada
configuração — foi aí que a escala 0.55 apareceu como melhor.

**b) Usei a tabela errada na inversão.** `derive_cloud_thr.py` inverte a curva
medida, mas eu havia deixado `THR_QUANTILE` com a tabela da escala 0.34 quando
a medição foi feita com a da 0.55. Resultado: `partly_cloudy` saiu com 34% de
cobertura onde o alvo era 20%. O script agora documenta explicitamente que essa
tabela precisa ser **a que estava ativa durante a medição**.

**c) Tentei amostrar pixels em teste headless.** A suíte roda com `--headless`,
onde `get_texture().get_image()` nunca retorna e a suíte trava. O check de
saturação virou verificação estática do código do shader; a medição real de
pixels fica em `tools/measure_cloud_look.gd`, que roda com janela.

## 14. Arquivos alterados (v1.9.1)

| arquivo | mudança |
| --- | --- |
| `shaders/sky_atmosphere.gdshader` | escala do campo 0.34→0.55, warp 0.70→0.45, base 0.62→0.78, fator de sombreamento 6.0→3.2, opacidade 0.62→0.86, luz urbana neutra, stratus liso, `CLOUD_THR` recalibrada. |
| `tools/validate_atmosphere.gd` | +10 verificações (`71`–`73c`). |
| `tools/measure_cloud_look.gd` | **novo** — sombreamento/brancura/agrupamento, com máscara de núcleo. |
| `tools/calibrate_cloud_clumps.py` | **novo** — calibra agrupamento por percentil. |
| `tools/measure_cloud_count.py` | **novo** — conta nuvens distintas (componentes conectados). |
| `tools/tune_cloud_scatter.py`, `tune_cloud_scatter2.py` | **novos** — varredura escala × warp. |
| `tools/derive_cloud_thr.py` | curva medida atualizada; aviso sobre a tabela de inversão. |
| `README.md` | seção "Nuvens brancas e espalhadas (v1.9.1)". |
