# Relatório — Nuvens e Sol realistas (v2)

**Escopo:** nuvens e Sol do céu procedural. Sistema existente EVOLUÍDO, não
reconstruído.
**Resultado:** 514 verificações · 0 falhas · 106–115 FPS (Iris Xe, Equilibrado)

---

## 1. Diagnóstico — a causa real de cada problema

O céu é desenhado por **um único sky shader** (`shaders/sky_atmosphere.gdshader`,
`shader_type sky`). Não há textura de domo, plano nem partículas: tudo é
procedural dentro do shader, e o Godot desenha o céu no fundo da cena (antes de
qualquer geometria), o que já garante que o Sol fica atrás de prédios, postes e
personagem.

A cobertura de nuvens chega assim:
`WeatherTypes` (catálogo) → `WeatherSystem` (interpola entre estados) →
`AtmosphereController._apply_sky()` → `uniform cloud_coverage` no shader.

### Problema 1 — "manchas largas e borradas, sem borda"

**Causa:** o campo de nuvens era `fbm2` + `billow2` **procedurais por pixel**,
com 3–4 oitavas. Um fbm de 3–4 oitavas **não tem borda definida** — ele é ruído
suave por construção. Não era um bug de parâmetro: era a natureza do ruído.
Subir as oitavas até aparecer borda custaria muito mais caro no renderer
Compatibility (que é o alvo do projeto).

**Resolução:** o UV já era projeção planar (`d.xz / (d.y + 0.12) · h`), que está
correta e não tem polo no zênite nem estiramento no horizonte — isso foi
**preservado**. O que mudou foi a fonte do ruído: uma **textura pré-computada
tileável** de 512² com 3 canais (forma / detalhe / fiapos), mipmaps e filtro
trilinear. O detalhe de alta frequência passa a sair de graça.

### Problema 2 — "Sol chapado, pequeno, sem brilho ao redor"

**Causa medida:** `disk_energy = 0.92 + 0.12·detail` dava pico de **1.04**,
enquanto o `glow_hdr_threshold` do Environment é **1.25**. O Sol **nunca
cruzava o limiar do bloom** — então não havia brilho nenhum ao redor. Além
disso, o halo largo tinha peso **0.055** (inexistente na prática).

Agravante descoberto na medição: a **Lua tem 6.88° de diâmetro** e o Sol tinha
**2.0°**. O Sol era **3.4× menor que a Lua** na tela — daí a sensação de "lua
cheia pequena".

### Problema 3 — "Sol e nuvens não interagem"

**Causa:** não existia nenhuma ligação. O shader desenhava o Sol e as nuvens de
forma independente; nada atenuava o disco atrás de nuvem.

---

## 2. O que foi feito

### Nuvens

- **Textura** `resources/cloud_noise.png`: 512², RGB, **tileável** (erro de
  costura 0.0000 / 0.0030 / 0.0047), gerada por `tools/make_cloud_noise.py`.
  R = forma (fbm 3 oitavas), G = detalhe (fbm 4 oitavas, ~3× a frequência),
  B = fiapos (ridged). **1.0 MB em VRAM** com mipmaps.
- **Duas camadas** com paralaxe real: baixa em altura 1.0 e a alta em **2.6×**
  a altura, com **0.34×** a velocidade.
- **Luz falsa**: 1 amostra (Equilibrado) ou 2 (Alto) deslocadas na direção do
  Sol. `lit = 0.5 + (dens_here − dens_sun) · 5.0`.
- **Borda prateada** perto do Sol: `pow(dot(dir, sunDir), 8) · (1−c)·c·4`.
- **Fade de horizonte** em `smoothstep(0.015, 0.115, up)` — evita a parede
  esticada no fundo do quadro.
- `CLOUD_THR` **recalibrada** para o campo novo (era fbm, agora textura):
  erro médio **0.10 p.p.** (ver §5).

### Sol

- Disco de **2° de diâmetro** (`SUN_RADIUS = 0.01745` rad), borda suavizada em
  10% do raio.
- **HDR real**: `hdr = mix(7.0, 3.2, ...)`, acima do threshold 1.25 do bloom.
- **Aura em duas camadas**: interna `exp(-sd·26)` (raio ~6× o núcleo) e externa
  `exp(-sd·3.4)` (~30° de cauda).
- **Céu clareia ao redor**: `pow(dot, 6.0) · 0.42` — termo adicional, não
  substitui o gradiente.
- **Cor por elevação**: branco-amarelado no zênite → `#FFB066` abaixo de 20° →
  `#FF7A33` no horizonte.
- **Oclusão por nuvens**: `disk_vis = pow(1−occ, 3.5)`; a aura usa
  `mix(0.30, 1.0, 1−occ)` para a luz difusa persistir.
- Aura com **perturbação** pela textura de nuvens, para não ler como alvo de
  tiro (círculo perfeito).

### Integração

- Estrelas já eram moduladas por cobertura (`clear = 1 − coverage`), então são
  cobertas pelas nuvens proporcionalmente — preservado.
- Lua intacta: mesmo disco, mesmas fases, mesma escala, mesmo halo.
- Oclusão do Sol reaproveita **a mesma função** da Lua
  (`_cloud_occlusion_from_weather`), que foi extraída para não duplicar lógica.

---

## 3. Presets (reaproveitando o sistema existente)

| Preset | Camadas | Amostras de luz | Custo medido |
| --- | --- | --- | --- |
| Econômico | 1 | 0 | **3.0–3.2 ms** |
| Equilibrado | 2 | 1 | **4.4–5.1 ms** |
| Alto | 2 | 2 | **5.3–5.4 ms** |

Custo isolado das nuvens (mesma cena, só as camadas mudam), 2 execuções:

| Config | Δ sobre "sem nuvem" |
| --- | --- |
| 1 camada, 0 luz | +0.7 ms |
| 2 camadas, 0 luz | +1.5 ms |
| 2 camadas, 1 luz | +1.6 ms |
| 2 camadas, 2 luz | +1.7 ms |

**Memória das texturas novas:** 1.0 MB (512×512 RGB8 + mipmaps ≈ 1.33×).

> Nota de método: a primeira medição deu exatamente 16.67 ms em todos os
> presets — era **vsync**, não custo. Refeito com `VSYNC_DISABLED`, os números
> acima aparecem.

---

## 4. Validação

### Modo debug do céu (F3)

Força clima/horário/cobertura/vento e liga/desliga camadas:

| Tecla | Ação |
| --- | --- |
| `F3` | liga/desliga o modo |
| `[` `]` | horário −0.5 h / +0.5 h |
| `,` `.` | cobertura −0.05 / +0.05 |
| `;` `'` | vento −0.25 / +0.25 |
| `/` | alterna camadas 2 → 1 → 0 |
| `\` | alterna amostras de luz 0 → 1 → 2 |
| `0` | limpa os overrides |

O painel F1 mostra o estado. Tudo escreve via `AtmosphereController` — nada
desenha no shader diretamente.

### Capturas

`tools/validate_sky_battery.gd` gera **48 capturas**: 5 horários (06:30, 09:00,
12:00, 17:30, 18:30) × 4 climas × 2 direções (no Sol e a 90°), mais um giro 360°
em passos de 45°.

### Costura e estiramento (medidos)

`tools/analyze_sky_seams.py`:

- **Costura:** isolamento do maior pico = **2.15** (limite 5.0). O pico varia de
  coluna entre frames, ou seja, é borda de nuvem, não emenda.
- **Estiramento** por faixa de elevação: `gx/gy` entre **0.84 e 1.14** — nuvens
  isotrópicas, sem faixas horizontais.

> Duas armadilhas de medição aqui: a primeira versão acusou costura em TODOS os
> frames, sempre na **mesma coluna** — era a borda do painel de título do HUD.
> A segunda tentativa ainda acusava, porque o painel de debug também entrava.
> Só depois de recortar a região estritamente de céu (y 15–50%) o número ficou
> honesto. **Pico na mesma coluna em todos os frames = artefato fixo, não céu.**

### Oclusão Sol ↔ nuvens (medida)

`tools/measure_sun_cloud_interaction.gd`, câmera no Sol:

| clima | oclusão | luma do disco | luma a 8° |
| --- | --- | --- | --- |
| clear | 0.00 | 0.999 | 0.850 |
| partly_cloudy | 0.14 | 0.880 | 0.794 |
| overcast | 0.68 | 0.609 | 0.536 |
| rain | 0.76 | 0.578 | 0.501 |
| storm | 0.91 | 0.488 | 0.426 |

O disco cai monotonicamente com a oclusão; a aura cai mais devagar (luz difusa
persiste), que é o comportamento físico correto.

### Perfil radial do Sol (medido)

`tools/measure_sun_profile.gd`, anéis concêntricos:

| raio | antes | depois |
| --- | --- | --- |
| 1° | 0.886 | **0.999** |
| 2° | 0.792 | **0.992** |
| 4° | 0.664 | **0.933** |
| 8° | 0.573 | **0.831** |
| 12° | 0.525 | **0.777** |
| 25° | 0.418 | **0.621** |

Antes o Sol perdia só 0.11 entre o disco e 1° — praticamente sem aura. Agora
perde 0.02 e sustenta o brilho até 25°.

---

## 5. Calibração da cobertura

Trocar fbm por textura muda a distribuição do campo, então `CLOUD_THR`
(a tabela que converte cobertura em limiar) precisou ser refeita.

`tools/calibrate_cloud_texture_thr.py` replica o campo do shader em Python
usando **a mesma textura do jogo** — a replicação é exata, sem divergência de
implementação. O limiar é resolvido por **busca binária na métrica final**
(fração de céu com opacidade visível > 0.35), não por quantil teórico, porque a
janela do `smoothstep` desloca a fração.

| clima | alvo | medido |
| --- | --- | --- |
| clear | 0% | 0.0% |
| partly_cloudy | 20% | 19.8% |
| overcast | 78% | 78.1% |
| rain | 84% | 84.1% |
| storm | 95% | 95.1% |
| fog | 22% | 21.8% |

**Erro médio: 0.10 p.p.**

---

## 6. Erros meus neste ciclo (registrados)

1. **Textura não importada.** A primeira execução renderizou o céu inteiro
   branco: `load()` falhou ("No loader found") e o sampler não vinculado retorna
   branco no GLSL, fazendo `dens_low = 1.0` em todo pixel. Só apareceu porque
   medi a cobertura e vi 88% em `partly_cloudy` (alvo 20%). Precisou rodar o
   editor para gerar o `.import` e habilitar mipmaps.

2. **`detect_3d/compress_to=1`** sobrescrevia as configurações de import.
   Corrigido para `0`.

3. **Detector de costura medindo o HUD.** Acusou costura em todos os frames na
   mesma coluna; era a borda do painel de título. Ver §4.

4. **Medição de GPU com vsync.** Todos os presets deram 16.67 ms. Refeito com
   vsync desligado.

5. **Comparação "céu vs cor chapada" inválida.** `BG_COLOR` continua exigindo o
   passe de céu, então a diferença media ruído. Substituída por desligar as
   camadas.

6. **Oclusão do disco suave demais.** Com `pow(vis, 1.6)`, oclusão 0.68 deixava
   um disco forte visível através de céu fechado. Corrigido para `pow(vis, 3.5)`
   após medir o perfil radial no `overcast`.

---

## 7. Arquivos alterados

| arquivo | mudança |
| --- | --- |
| `shaders/sky_atmosphere.gdshader` | bloco de nuvens reescrito (textura, 2 camadas, luz falsa, borda prateada, fade de horizonte); Sol reescrito (HDR, aura 2 camadas, cor por elevação, oclusão, wobble); `CLOUD_THR` recalibrada; `billow2` removido. |
| `scripts/atmosphere/atmosphere_controller.gd` | carrega `cloud_noise`; `cloud_wind`; `set_cloud_quality`; `set_wind_override`; `_cloud_occlusion_from_weather` extraída (compartilhada Sol/Lua); `sun_occlusion()`. |
| `scripts/core/graphics_settings.gd` | `cloud_layers` e `cloud_light_samples` nos 3 presets. |
| `scripts/atmosphere/sky_debug.gd` | **novo** — modo debug do céu (F3). |
| `scripts/scenario/scenario_world.gd` | registra `sky_debug`. |
| `scripts/core/hud.gd` | F3 + linhas do painel. |
| `resources/cloud_noise.png` | **novo** — textura 512², 3 canais, tileável. |
| `tools/make_cloud_noise.py` | **novo** — gera a textura. |
| `tools/calibrate_cloud_texture_thr.py` | **novo** — recalibra `CLOUD_THR`. |
| `tools/measure_sun_profile.gd` | **novo** — perfil radial do Sol. |
| `tools/measure_sun_cloud_interaction.gd` | **novo** — oclusão por clima. |
| `tools/measure_sky_cost.gd` | **novo** — custo em ms por preset. |
| `tools/validate_sky_battery.gd` | **novo** — 48 capturas de validação. |
| `tools/analyze_sky_seams.py` | **novo** — costura e estiramento. |
| `tools/verify_cloud_texture.gd` | **novo** — integridade da textura. |
| `tools/validate_atmosphere.gd` | checks 71–73 reescritos para a arquitetura v2. |

---

## 8. Constantes ajustáveis

**Nuvens** (no shader):

- `p_low = cloud_layer(...) * 0.42` — escala (nuvens maiores/menores)
- `uv_det = p_low * 3.2` — frequência do detalhe
- `mix(0.10, 0.26, det)` — peso da erosão de borda
- `soft = mix(0.10, 0.055, w_cumulus)` — dureza da borda
- `step_sun = mix(0.085, 0.045, cov)` — deslocamento da luz falsa
- cores: `top_day`, `base_day`, `top_over`, `base_over`, `top_rain`, `base_rain`
- `CLOUD_WIND_BASE` (GDScript) — velocidade da deriva

**Sol** (no shader):

- `SUN_RADIUS = 0.01745` — 2° de diâmetro
- `hdr = mix(7.0, 3.2, ...)` — intensidade HDR
- `exp(-sd * 26.0)` / `exp(-sd * 3.4)` — quedas da aura interna/externa
- `aura_inner * 2.6 + aura_outer * 0.55` — pesos da aura
- `pow(sun_vis, 3.5)` — dureza da oclusão do disco
- `pow(dot, 6.0) * 0.42` — clareamento do céu ao redor

---

## 9. Como testar

```bash
# 1. Suíte completa
./run_tests.sh

# 2. No jogo: F3 liga o debug do céu; F1 mostra o painel
#    [ ] hora · , . cobertura · ; ' vento · / camadas · \ luz · 0 limpa

# 3. Bateria de capturas (48 imagens)
godot --path . --script tools/validate_sky_battery.gd -- --out=/tmp/skybat

# 4. Costura e estiramento
python3 tools/analyze_sky_seams.py /tmp/skybat

# 5. Oclusão Sol <-> nuvens
godot --path . --script tools/measure_sun_cloud_interaction.gd

# 6. Perfil radial do Sol
godot --path . --script tools/measure_sun_profile.gd

# 7. Custo em ms por preset (vsync desligado no script)
godot --path . --script tools/measure_sky_cost.gd

# 8. Regerar a textura / recalibrar cobertura
python3 tools/make_cloud_noise.py
python3 tools/calibrate_cloud_texture_thr.py
```
