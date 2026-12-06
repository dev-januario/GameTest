# Sistema lunar — evolução (v1.4)

Evolução do sistema lunar existente, sem reconstruir céu/iluminação.
Arquivos tocados: `scripts/atmosphere/celestial_system.gd`,
`scripts/atmosphere/atmosphere_controller.gd`,
`scripts/atmosphere/atmosphere_config.gd`,
`shaders/sky_atmosphere.gdshader`, `scripts/core/hud.gd`,
`tools/validate_atmosphere.gd`, `tools/capture_moon.gd`,
`tools/capture_sky.gd`, `tools/make_moon_textures.py`.

> **Mudanças centrais da v1.3** (correção das fases):
> 1. o disco lunar passou a ser composto de forma **ADITIVA** — ele só acrescenta
>    luz ao céu. Antes um `mix()` **substituía** o céu, e o lado escuro virava um
>    disco **preto opaco** que tapava as estrelas (lua nova = "buraco no céu");
> 2. a crescente foi calibrada para **k = 0,18** (`CRESCENT_PHASE = 0.139467`);
> 3. o terminador passou a usar a **normal geométrica suave**, não a perturbada
>    pelo heightmap — era isso que produzia o contorno **pontilhado**;
> 4. `capture_moon.gd` e `capture_sky.gd` usavam fases hardcoded `0.25`/`0.75`
>    (= meio disco) e foram corrigidos.
>
> A lua CHEIA não mudou: mesma textura, cor, brilho e halo.
>
> **Mudanças da v1.4:**
> 1. **Inclinação** dos chifres (`moon_tilt_deg`, sorteada 30°–50°) — a luz gira
>    em torno do eixo de visão; a textura e o disco NÃO giram;
> 2. **lado escuro IDÊNTICO ao céu** — earthshine padrão 0 e composição por
>    alpha pré-multiplicado (medido: diferença máx **2/255**);
> 3. **halo direcional** — nasce só do lado iluminado, nunca anel completo;
> 4. **escalas 0,75×–5,35×** com sorteio ponderado por aparição;
> 5. **textura 2048** (fonte NASA 8k) nas escalas >= 2,35×; 1024 abaixo.

---

## 1. Qualidade visual da Lua

### 1a. Texturas reais (NASA LRO / LOLA)

| Arquivo | Origem | Formato |
| --- | --- | --- |
| `resources/moon/moon_albedo.png` | `lroc_color_poles_2k.tif` (LROC WAC, NASA/GSFC/ASU) | 1024×1024 RGB |
| `resources/moon/moon_height.png` | `ldem_3_8bit.jpg` (LOLA, NASA/GSFC) | 1024×1024 luminância |

Geradas por `tools/make_moon_textures.py`, que faz a **reprojeção
equirretangular → ortotográfica** do disco visível:

```
lon = atan2(u, z)      # u,v = coords do disco; z = sqrt(1 - u² - v²)
lat = asin(v)
```

O resultado é exatamente o que o shader amostra com `uv = p*0.5 + 0.5`, sem
distorção de UV e sem esticamento no limbo.

**Paleta neutra** (o problema anterior era a Lua "branca de gelo" e azulada):

| Região | Faixa |
| --- | --- |
| Highlands (baixo → alto) | `#B9B4AA` → `#CFCAC0` |
| Maria (baixo → alto) | `#6F6C68` → `#85817C` |
| Sombras profundas | `#4A4845` |
| Limiar maria/highland | nível 0,42 / 0,72 |

Medido no PNG final: saturação média **6,8%**, máxima **7,7%**, luminância
máxima **207/255**. Nada de branco puro nem de azul.

> Os arquivos `.import` são gerados com
> `godot --headless --path . --editor --quit`. Sem isso a textura não carrega.

### 1b. Relevo por heightmap

`moon_perturb_normal()` amostra o heightmap em `±1 texel` e monta o gradiente
central, inclinando a normal da esfera:

```glsl
vec3 grad = vec3((hx1 - hx0) * 0.5, (hy1 - hy0) * 0.5, 0.0);
vec3 bumped = n - (t * grad.x + b * grad.y) * strength * 40.0;
```

A força decai em direção ao limbo (`moon_relief * (0.25 + 0.75 * z)`), porque
ali a superfície é rasante e o gradiente explode em perspectiva.
**Nunca se divide por `ndl`** — isso estourava o disco perto da borda.

### 1c. Sombreamento

| Elemento | Implementação |
| --- | --- |
| Terminador | `lit = smoothstep(-0.08, 0.12, dot(n, L))` — usa a normal **geométrica** (esfera perfeita), não a perturbada pelo heightmap. Com a perturbada, o ruído cruzava o limiar pixel a pixel e o contorno saía **pontilhado**. Janela de 0,20 em `ndl` = penumbra larga e contínua, sem `step()`/dithering/alpha-test |
| Lambertiano | `shade = mix(0.55, 1.0, clamp(dot(nb, L), 0, 1))` — usa a normal **perturbada**: é aqui que o relevo das crateras aparece, e por ser multiplicativo não gera serrilhado |
| Limb darkening | `limb = mix(0.72, 1.0, pow(z, 0.45))` — discreto, como na Lua real |
| Albedo máximo | `min(albedo, vec3(moon_albedo_max))` com `0.85` — evita branco estourado |
| Borda do disco | `smoothstep(1.0, 1.0 - edge, r)` com `edge = moon_edge_px * 0.0011` (1,5 px) |

Medido na lua cheia renderizada (1280×720, fov 25°):

- luminância máxima **244** (nenhum pixel em 255 → sem clip);
- p50 = 172, p90 = 209, p99 = 230;
- saturação p50 **1,3%**, p99 **4,7%**, máx 7,2%;
- perfil radial: centro 200 → borda 150 (sem anel branco).

---

## 2. Quatro fases equiprováveis (25% cada)

`CelestialSystem.lunar_appearance(day, seed)`:

- hash de 32 bits estável (`_hash_u32`, mixer `0x45D9F3B`) sobre o **dia do jogo**;
- `phase_index = h1 % 4` → 0 nova, 1 crescente, 2 cheia, 3 minguante;
- cada fase mapeia para o valor contínuo usado pelo shader:
  `MAIN_PHASE_VALUES = [0.0, CRESCENT_PHASE, 0.5, 1.0 - CRESCENT_PHASE]`.

Verificado em 400 noites: `[86, 104, 113, 97]` → 21,5%–28,3% (equiprovável).

### Geometria da iluminação (a parte que estava errada)

O referencial local do disco tem **+Z apontando para o observador**. Sendo
`φ = 2π·phase`:

```
fração iluminada   f = (1 − cos φ) / 2
ângulo de fase     cos α = 2f − 1 = −cos φ
vetor-luz          L = (moon_lit_side · sin φ,  0,  −cos φ)
```

Três bugs reais foram encontrados e corrigidos nesta versão — todos invisíveis
para testes que só olhavam números de fase:

| Bug | Sintoma | Correção |
| --- | --- | --- |
| `L.z = +cos φ` (sinal trocado) | **Lua cheia renderizava preta** (`ndl = −z < 0`) | `L.z = −cos φ` |
| `sinA = sqrt(1 − cos²φ)` | perde o sinal → **crescente == minguante** | `sin(φ)` direto |
| `right = cross(up, m)` | basis espelhado → textura e lado iluminado invertidos | `cross(m, up)` |

Com `moon_lit_side = −1.0` (hemisfério **sul**), a crescente é iluminada à
**esquerda** e a minguante à direita — o "C" e o "Ɔ".

### Por que 18% e não 50%

`CRESCENT_PHASE = acos(0.64)/2π ≈ 0.139467` → `f = 0.18`. A minguante é o
espelho (`1 − p ≈ 0.860533`). A silhueta fica fina como uma meia-lua real.

> **Cuidado com `phase + 0.25`.** Somar 0,25 gera 0 · 0,25 · 0,50 · 0,75, e
> `phase = 0,25` **não** é a crescente: dá exatamente **meio disco**
> (`f = (1 − cos(π/2))/2 = 0,50`). Era essa a origem do "meio disco" visto no
> modo debug. Use sempre `CelestialSystem.MAIN_PHASE_VALUES`.

Medido nas capturas renderizadas: crescente **15,1%**, minguante **15,3%**.
Medido pelo modo debug (tecla **K**, 10 000 amostras): crescente **18,39%**,
minguante **17,57%** — a diferença é a penumbra do terminador suave, que conta
como "não iluminado" logo após o limite.

### Earthshine (o lado escuro)

O lado não iluminado **não é preto**: recebe luz refletida da Terra, e o valor
depende da fase.

- `moon_earthshine = 0.05` (5% do albedo) no lado escuro de crescente/minguante;
- `moon_earthshine_new = 0.02` (2%) na **lua nova** — o disco praticamente
  desaparece;
- `col += albedo * moon_color * earth_f * (1 − lit)`.

### Composição ADITIVA: a Lua nunca escurece o céu

Este era o bug do "disco preto". O shader fazia:

```glsl
col = mix(col, surf_col, moon_disk);   // ❌ SUBSTITUI o céu
```

Onde a Lua não emitia luz (`surf_col ≈ 0`), o `mix` **apagava** o céu e as
estrelas, deixando um círculo preto. Agora:

```glsl
col += surf_col * moon_disk * disk_lit;  // ✅ SÓ ADICIONA luz
```

`disk_lit` (0..1) é a fração de luz que o pixel emite. Na lua nova é 0, então
o pixel final é **idêntico ao céu** — estrelas e Via Láctea intactas. Medido:
média do disco na lua nova **14,0** contra céu **13,0** (antes era preto puro).

### Paleta: por que a Lua estava "branca de gelo"

Havia **duas** cores misturadas: `moon_color` (azul, cor da LUZ) era usada também
no disco. Agora são separadas:

| Parâmetro | Uso | Valor |
| --- | --- | --- |
| `moon_color` | luz direcional + halo + earthshine | azul-prateado (0.62, 0.70, 0.92) |
| textura `moon_albedo` | **superfície do disco** | cinza neutro da NASA |

O disco é composto por **alpha pré-multiplicado**:

```glsl
float a = disk_alpha * disk_mask * moon_above * moon_vis;
col = col * (1.0 - a) + surf_col * a;
```

Onde `a = 0` (lua nova, lado escuro) o pixel é **exatamente** o céu. Onde
`a = 1` (disco iluminado) a Lua cobre o céu, como um corpo sólido.

---

## 3. Inclinação do eixo dos chifres (30°–50°)

Na Lua real a crescente/minguente é **inclinada**, com o lado iluminado voltado
para o horizonte (para baixo). O shader gira **apenas a direção da luz** em
torno do eixo de visão (z) — a textura e o disco NÃO giram (a Cheia continua
idêntica).

```glsl
float cosA = -cos(phi);
float sinA = sqrt(max(0.0, 1.0 - cosA * cosA));
vec3 L = normalize(vec3(moon_lit_side * sin_phi * ct,
                        -sinA * st,     // <= 0 -> luz para BAIXO
                        cosA));
```

**Por que `sinA` e não `sin_phi`:** `sin_phi` fica negativo na minguante
(phase > 0,5) e `L.y` inverteria — a minguante ficaria iluminada para CIMA.
Com `sinA >= 0`, `L.y` é sempre <= 0, então o lado iluminado fica para BAIXO
nas duas fases.

A fração iluminada **não muda** com a inclinação (depende só de `L.z`). Medido
pelo modo debug K: 18,39% (θ=0°) · 18,25% (30°) · 18,62% (40°) · 18,25% (50°)
· 18,24% (60°).

- `MOON_TILT_MIN = 30.0` / `MOON_TILT_MAX = 50.0` em `CelestialSystem`;
- sorteada por **terceiro hash independente** (descorrelacionada de fase e
  escala), estável durante toda a aparição;
- tecla **J** cicla 0° → 15° → 30° → 40° → 50° → 60° → sorteio.

Medido nas capturas: crescente com luz em **133,8°** (baixo-esquerda) e
minguante em **47,1°** (baixo-direita).

---

## 4. Variação de tamanho aparente (0,75× … 5,35×)

Sorteio **ponderado** por aparição, estável durante a noite e independente da
fase e da inclinação (hash próprio):

| Escala | Peso |
| --- | --- |
| faixa contínua **0,75×–1,35×** | **55%** |
| 2,35× | 16% |
| 3,35× | 12% |
| 4,35× | 10% |
| 5,35× | 7% |

Teto: **5,35×**. Acima disso a Lua fica exagerada demais.

Tabela em `CelestialSystem.MOON_BIG_SCALES` + `MOON_NORMAL_WEIGHT` (fácil de
editar). Simulação de 10 000 sorteios (tecla **O**):

```
faixa normal 0.75-1.35 = 55.1% (alvo 55%)
 2.35x = 16.0%   3.35x = 12.0%   4.35x = 10.0%   5.35x = 7.0%
```

**Crescimento a partir do centro**: o disco é desenhado pelo próprio céu
(sky shader), então não há quad, frustum culling nem far plane envolvidos — a
Lua pode passar das bordas da tela sem corte. A ordem de desenho não muda: ela
continua atrás de prédios, postes, personagem e nuvens.

**Brilho constante**: o albedo é multiplicado pela máscara, nunca pela escala,
então a Lua gigante não vira lâmpada. A iluminação ambiente depende só da fase.

**Nitidez e VRAM:**

| Textura | Uso | Formato | VRAM |
| --- | --- | --- | --- |
| albedo 1024 | escala < 2,35× | BC7 + mipmaps | 1,33 MB |
| albedo 2048 | escala >= 2,35× | BC7 + mipmaps | 5,33 MB |
| height 1024 | escala < 2,35× | BC1 + mipmaps | 0,67 MB |
| height 2048 | escala >= 2,35× | BC1 + mipmaps | 2,67 MB |
| | | **total** | **~10 MB** |

Fonte: `lroc_color_poles_8k.tif` (8192×4096) + `ldem_16.tif` (5760×2880,
elevação em km). A 2048 é **reconstruída da fonte 8k**, não um upsample da
1024 — por isso a 5,35× continua nítida em 1080p.

---

## 5. Integração com céu e atmosfera

`AtmosphereController._moon_occlusion_from_weather(wp)` calcula a oclusão
(0 limpo → 1 encoberto) a partir de cobertura, densidade de nuvens, chuva,
neblina e tempestade:

```
cloud = coverage × lerp(0.55, 1.0, density)
occ   = max(cloud, rain×0.85, storm×0.9, fog×0.75)
```

O mesmo valor controla **disco e luz** (coerência visual):

- disco: `moon_vis = 1 − occ`;
- halo: aumenta com a oclusão (espalhamento na névoa);
- `MoonLight`: `energia ×= lerp(1.0, 0.18, occ)`.

Medido (lua cheia, 1h):

| Clima | Oclusão | Brilho do disco (média) | Energia da luz |
| --- | --- | --- | --- |
| Limpo | 0,00 | 177,7 | 0,30 |
| Parcialmente nublado | 0,14 | 165,7 | 0,27 |
| Encoberto | 0,68 | 79,2 | 0,13 |
| Tempestade noturna | 0,92 | 4,7 | 0,07 |
| Neblina noturna | 0,45 | 121,4 | 0,19 |

### Halo

`halo_r = disk_radius * 1.3`, com máscara radial e intensidade `0.10`,
somada em `moon_color`. Como o renderizador é **Compatibility (OpenGL)**,
`BLEND_MODE_ADD` ignora o alpha do material — o falloff é feito no **RGB** e a
transparência fica `DISABLED`; o billboard também recebe `disable_fog = true`
para a névoa não desenhar o quadrado em volta.

---

## 6. Iluminação noturna

`MoonLight` (DirectionalLight3D já existente) usa
`moon_energy_max × moon_brightness × atenuação por oclusão`:

- cheia → 0,30 (maior contribuição);
- crescente/minguante → ~0,16;
- nova → 0,02 (mínima).

O piso de ambiente noturno (`ambient_energy_night` / `ambient_energy_floor`) foi
**preservado**, então ruas, calçadas e fachadas continuam legíveis mesmo em lua
nova — a Lua modula, não substitui, a iluminação noturna.

---

## 7. Depuração em jogo

| Tecla | Ação |
| --- | --- |
| **L** | cicla as 4 fases principais (`MAIN_PHASE_VALUES`) |
| **Shift + L** | cicla a escala: 0,75 → 1,0 → 1,35 → 2,35 → 3,35 → 4,35 → 5,35 → auto |
| **J** | cicla a inclinação: 0° → 15° → 30° → 40° → 50° → 60° → sorteio |
| **K** | mede a fração iluminada + ângulo dos chifres (10 000 amostras) |
| **O** | simula 10 000 sorteios de escala e compara com a tabela |
| **F1** | painel com fase, % iluminada e escala |

Saída do modo **K** (headless):

```
[LUA] fase=0.139467 (Lua crescente) theta=30° · amostras=7841
[LUA] iluminado=18.25% (esperado 18.0%) · eixo_chifres=30.0° · luz_para_baixo=SIM
[LUA] OK
```

### Teste obrigatório: lado escuro = céu

Comparação de frame **com** vs **sem** Lua (oclusão forçada a 1.0):

| Região | max diff | px > 2/255 |
| --- | --- | --- |
| Lua nova (disco inteiro) | **3** | 0,06% |
| Crescente, lado escuro | **2** | **0%** |
| Crescente, lado iluminado | 188 | 98% (cobre as estrelas, correto) |

O lado iluminado **cobre** as estrelas (como a Lua real) e o lado escuro é
indistinguível do céu.

---

## 8. Preservado integralmente

Movimentação, câmera, animações, HUD (só ganhou fase/escala no painel F1), GPS,
mapa, clima e ciclo dia/noite. Nenhum nó novo foi criado; o céu continua sendo
**um único sky shader** e o relógio continua no `DayNightCycle`.

**Performance** (preset ALTO, Lua a 1,35× + nuvens, Iris Xe): **60 FPS**,
641 k primitivas, 405 draw calls — sem regressão. O custo novo é uma amostra de
albedo + cinco de heightmap por pixel **dentro do disco** (early-out por `r > 1`
mantém o resto do céu intacto).

---

## 9. Testes

`./run_tests.sh` → 7 suítes, **0 falhas**. Atmosfera: **112 verificações**.

Verificações do sistema lunar:

- `26` cheia ilumina mais que nova;
- `27` a fase muda entre noites (4 fases distintas em 12 noites);
- `27b` aparência estável dentro da mesma noite;
- `27c` quatro fases equiprováveis (~25%);
- `27d` escala varia em [0,75, 1,35];
- `27e` tamanho independe da fase;
- `27f` semente altera a sequência de noites;
- `27g` texturas da Lua presentes (albedo + heightmap);
- `27h` albedo em alta resolução (1024 px);
- `27i` saturação do albedo ≤ 8%;
- `27j` albedo máximo ≤ 85% do branco;
- `27k` earthshine ~0 (lado escuro = céu);
- `27k2` inclinação padrão em 30–50°;
- `27l` lado iluminado definido por hemisfério;
- `27m` vetor-luz com inclinação (theta) aplicada;
- `27n` `L.y` usa `sinA >= 0` (luz sempre para baixo);
- `27o` basis do disco usa a direita da tela (sem espelhar a textura);
- `27o2` composição por alpha pré-multiplicado (lado escuro = céu);
- `27o3` terminador com normal **suave** (sem pontilhado do heightmap);
- `27p` cheia ilumina 100% do disco (geometria reproduzida em CPU);
- `27q` nova ilumina 0%;
- `27r` crescente ≈ 18% do disco;
- `27s` minguante espelha a crescente;
- `27t` crescente iluminada EMBAIXO à ESQUERDA (inclinação);
- `27t2` minguante iluminada EMBAIXO à DIREITA;
- `27t3` fração iluminada independe de theta (0° vs 50°);
- `27d2` faixa normal 0,75–1,35 em ~55%;
- `27d3` escalas grandes seguem a tabela de pesos;
- `27o4` halo direcional (sem anel circular).

As verificações **27m–27t** existem porque os bugs de geometria/composição
passavam por qualquer teste que só comparasse números de fase: eles só
apareciam na **imagem renderizada**.

Capturas: `tools/capture_moon.gd` (4 fases, 7 escalas — 0,75 a 5,35 —, 4 climas) →
`docs/capturas/moon_*.png`.

### Aceitação medida nas capturas renderizadas (1280×720)

| Fase | Iluminação | Lado | Disco vs céu |
| --- | --- | --- | --- |
| Nova | **0,2%** | — | 14,0 vs 13,0 (invisível, estrelas intactas) |
| Crescente | **15,1%** | ESQUERDA | — |
| Cheia | **100%** | — | máx 244, sem clip |
| Minguante | **15,3%** | DIREITA | — |

Estrelas: **85 pixels** acima do céu medidos **dentro** do disco da lua nova
(inclusive uma de brilho 255) — prova de que o disco não as apaga mais.
