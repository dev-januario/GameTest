"""Gera a textura TILEÁVEL das nuvens (resources/cloud_noise.png) — v3.

Por que mudou em relação à v2
-----------------------------
A v2 usava ruído de VALOR (`tileable_noise`) nos três canais. Ruído de valor
tem derivada descontínua na fronteira das células e, quando o limiar de
cobertura é aplicado, as bordas saem em ESCADA — e em cobertura alta sobram
vãos angulosos (losangos) porque o campo tem "degraus" de baixa frequência.

A v3 usa o que o spec pede:
  • R — **Perlin** (ruído de GRADIENTE) com 4 oitavas: campo suave, sem
    patamar, com bordas naturalmente curvas.
  • G — **Worley invertido** (`1 - F1`): dá as formas ARREDONDADAS (os
    "cúmulos"), que é o que faltava para as nuvens não parecerem retalhos.
  • B — Perlin de 4 oitavas em frequência ~3x: detalhe fino para corroer
    apenas as BORDAS.

Todos os canais são periódicos (a grade de gradientes e a grade de células dão
a volta), então a textura repete sem costura em X e Y — obrigatório porque a
projeção planar do shader cresce sem limite.

Além da textura, este script DERIVA a tabela de limiares (`CLOUD_THR`) usada
pelo shader para converter cobertura em limiar. A derivação é feita medindo a
distribuição real do campo (a MESMA fórmula do shader) sobre a textura, e não
por teoria: `thr(cov)` é o quantil `1 - cov` dessa distribuição, o que faz
"cobertura 0.5" significar de fato metade do céu coberto.

Uso:
    python3 tools/make_cloud_noise.py
"""
import os

import numpy as np
from PIL import Image

SIZE = 512
F = np.float32

# ---------------------------------------------------------------------------
# Ruído de GRADIENTE (Perlin) periódico.
# ---------------------------------------------------------------------------


def _perlin(size, period, seed):
    """Perlin 2D TILEÁVEL: a grade de gradientes tem `period` células."""
    rng = np.random.default_rng(seed)
    ang = rng.random((period, period)).astype(F) * F(2.0 * np.pi)
    gx = np.cos(ang)
    gy = np.sin(ang)

    xs = np.arange(size, dtype=F) / F(size) * F(period)
    ys = np.arange(size, dtype=F) / F(size) * F(period)
    ix = np.floor(xs).astype(np.int64)
    iy = np.floor(ys).astype(np.int64)
    fx = (xs - ix)[None, :]
    fy = (ys - iy)[:, None]

    ix0 = (ix % period)[None, :]
    iy0 = (iy % period)[:, None]
    ix1 = ((ix + 1) % period)[None, :]
    iy1 = ((iy + 1) % period)[:, None]

    def dot(g_x, g_y, dx, dy):
        return g_x * dx + g_y * dy

    n00 = dot(gx[iy0, ix0], gy[iy0, ix0], fx, fy)
    n10 = dot(gx[iy0, ix1], gy[iy0, ix1], fx - F(1.0), fy)
    n01 = dot(gx[iy1, ix0], gy[iy1, ix0], fx, fy - F(1.0))
    n11 = dot(gx[iy1, ix1], gy[iy1, ix1], fx - F(1.0), fy - F(1.0))

    u = fx * fx * fx * (fx * (fx * F(6.0) - F(15.0)) + F(10.0))
    v = fy * fy * fy * (fy * (fy * F(6.0) - F(15.0)) + F(10.0))

    top = n00 + (n10 - n00) * u
    bot = n01 + (n11 - n01) * u
    return (top + (bot - top) * v) * F(1.41421356)


def perlin_fbm(size, base_period, octaves, seed, gain=0.5):
    """Soma de Perlin; cada oitava dobra a frequência mantendo a tileagem."""
    out = np.zeros((size, size), dtype=F)
    amp = F(1.0)
    total = F(0.0)
    period = base_period
    for i in range(octaves):
        out += amp * _perlin(size, period, seed + i * 71)
        total += amp
        amp *= F(gain)
        period *= 2
    return out / total


# ---------------------------------------------------------------------------
# Worley (cellular) periódico — usado INVERTIDO (1 - F1).
# ---------------------------------------------------------------------------


def worley_f1(size, period, seed):
    """Distância ao ponto-semente mais próximo, com a grade dando a volta."""
    rng = np.random.default_rng(seed)
    # Um ponto-semente por célula, no interior da célula (jitter 0.8).
    px = (rng.random((period, period)).astype(F) * F(0.8) + F(0.1))
    py = (rng.random((period, period)).astype(F) * F(0.8) + F(0.1))

    xs = np.arange(size, dtype=F) / F(size) * F(period)
    ys = np.arange(size, dtype=F) / F(size) * F(period)
    ix = np.floor(xs).astype(np.int64)
    iy = np.floor(ys).astype(np.int64)
    fx = (xs - ix)[None, :]
    fy = (ys - iy)[:, None]

    best = np.full((size, size), F(1e9), dtype=F)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx = ((ix + ox) % period)[None, :]
            cy = ((iy + oy) % period)[:, None]
            # Posição do ponto-semente no referencial do pixel atual.
            sx = px[cy, cx] + F(ox)
            sy = py[cy, cx] + F(oy)
            dx = sx - fx
            dy = sy - fy
            d2 = dx * dx + dy * dy
            best = np.minimum(best, d2)
    return np.sqrt(best)


# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------


def stretch(x, lo_pct=2.0, hi_pct=98.0):
    """Reescala para 0..1 usando percentis (evita outlier achatando o campo)."""
    lo, hi = np.percentile(x, lo_pct), np.percentile(x, hi_pct)
    return np.clip((x - F(lo)) / F(max(float(hi - lo), 1e-6)), 0.0, 1.0)


def _sample_bilinear(img, u, v):
    """Amostra a textura (assumindo tile) em coords contínuas u, v."""
    size = img.shape[0]
    x = (u % 1.0) * size
    y = (v % 1.0) * size
    x0 = np.floor(x).astype(np.int64) % size
    y0 = np.floor(y).astype(np.int64) % size
    x1 = (x0 + 1) % size
    y1 = (y0 + 1) % size
    tx = (x - np.floor(x)).astype(F)
    ty = (y - np.floor(y)).astype(F)
    a = img[y0, x0]
    b = img[y0, x1]
    c = img[y1, x0]
    d = img[y1, x1]
    top = a + (b - a) * tx
    bot = c + (d - c) * tx
    return top + (bot - top) * ty


# Parâmetros do shader que afetam a distribuição do campo. Mantidos aqui como
# ÚNICA fonte: se o shader mudar, mude aqui e regenere a tabela.
SHAPE_SCALE = 0.55      # escala de amostragem do R (massas)
WORLEY_SCALE = 0.95     # escala de amostragem do G (formas arredondadas)
DETAIL_SCALE = 2.40     # escala de amostragem do B (detalhe fino)
WORLEY_MIX = 0.35       # peso do Worley na forma final
DETAIL_MIX = 0.25       # peso do detalhe em `d`
EROSION_MAX = 0.22      # erosão de borda com cloud_detail = 1


def field_values(r, g, b, n=400000, seed=7):
    """Distribuição do campo `d` exatamente como o shader o calcula."""
    rng = np.random.default_rng(seed)
    # Coordenadas de projeção plana: cobrimos muitos tiles para não enviesar.
    p = rng.random((n, 2)).astype(F) * F(64.0)
    base = _sample_bilinear(r, p[:, 0] * SHAPE_SCALE, p[:, 1] * SHAPE_SCALE)
    worl = _sample_bilinear(g, p[:, 0] * WORLEY_SCALE, p[:, 1] * WORLEY_SCALE)
    det = _sample_bilinear(b, p[:, 0] * DETAIL_SCALE + F(0.37),
                           p[:, 1] * DETAIL_SCALE + F(0.71))
    shape = base + (worl - base) * F(WORLEY_MIX)
    d = shape * F(1.0 - DETAIL_MIX) + det * F(DETAIL_MIX)
    # Erosão SÓ nas bordas: multiplicada por (1 - shape) — nunca no miolo.
    d = d - (F(1.0) - det) * F(EROSION_MAX) * (F(1.0) - shape)
    return d


def derive_thr(d):
    """LUT de 21 nós: thr(cov) = quantil (1 - cov) da distribuição de `d`."""
    nodes = []
    for i in range(21):
        cov = i / 20.0
        q = float(np.quantile(d, 1.0 - cov))
        nodes.append(q)
    # Monotônica decrescente por construção (quantil de 1-cov decresce).
    return nodes


# ---------------------------------------------------------------------------
# Correção de TELA (segunda etapa da calibração)
# ---------------------------------------------------------------------------
#
# A tabela de quantis acima responde "que limiar cobre X% do CAMPO". Mas o que o
# jogador vê é a fração de CÉU NA TELA, e as duas não coincidem: a projeção
# planar não é uniforme no quadro (o horizonte comprime muito mais campo por
# pixel do que o zênite), e o fade de horizonte apaga uma faixa inteira.
#
# Medido no engine por `tools/calibrate_cloud_coverage.gd` (vista a 90° do Sol,
# metade superior do quadro, métrica "deixou de ser azul de céu", normalizada
# pela linha de base de 0.215 do céu sem nuvem nenhuma):
#
#   cov de campo -> fração de nuvem na tela
#     0.02 -> 0.004      0.40 -> 0.236      0.70 -> 0.519
#     0.05 -> 0.019      0.45 -> 0.278      0.80 -> 0.645
#     0.08 -> 0.031      0.50 -> 0.320      0.90 -> 0.792
#     0.12 -> 0.049      0.55 -> 0.363      1.00 -> 1.000
#     0.16 -> 0.070      0.60 -> 0.410
#     0.20 -> 0.093
#     0.30 -> 0.160
#
# Compondo as duas etapas, `cloud_coverage` passa a significar diretamente
# "fração do céu coberta", que é o que os presets de clima querem dizer.
SCREEN_CAL_FIELD = [0.02, 0.05, 0.08, 0.12, 0.16, 0.20, 0.30, 0.40, 0.45,
                    0.50, 0.55, 0.60, 0.70, 0.80, 0.90, 1.00]
SCREEN_CAL_SCREEN = [0.004, 0.019, 0.031, 0.049, 0.070, 0.093, 0.160, 0.236,
                     0.278, 0.320, 0.363, 0.410, 0.519, 0.645, 0.792, 1.000]


def compose_screen_calibration(nodes):
    """Reescreve a LUT para que a cobertura signifique fração de céu na tela."""
    field_nodes = np.linspace(0.0, 1.0, 21)
    out = []
    for i in range(21):
        want = i / 20.0                       # cobertura desejada NA TELA
        # Fração de tela → fração de campo (inversa da curva medida).
        need_field = float(np.interp(want, SCREEN_CAL_SCREEN, SCREEN_CAL_FIELD))
        # Fração de campo → limiar (a tabela de quantis).
        thr = float(np.interp(need_field, field_nodes, nodes))
        out.append(thr)
    return out


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_path = os.path.join(root, "resources", "cloud_noise.png")

    print("R: Perlin 4 oitavas (massas)...")
    r = perlin_fbm(SIZE, 4, 4, seed=11)
    print("G: Worley invertido (formas arredondadas)...")
    w = worley_f1(SIZE, 6, seed=23)
    g = F(1.0) - w / max(float(w.max()), 1e-6)
    print("B: Perlin 4 oitavas em alta frequência (detalhe)...")
    b = perlin_fbm(SIZE, 12, 4, seed=29)

    r = stretch(r)
    g = stretch(g)
    b = stretch(b)

    for name, arr in (("R", r), ("G", g), ("B", b)):
        print(f"  {name}: media={arr.mean():.3f} desvio={arr.std():.3f} "
              f"p2={np.percentile(arr, 2):.3f} p98={np.percentile(arr, 98):.3f}")

    rgb = np.stack([r, g, b], axis=-1)
    img = Image.fromarray((rgb * 255.0 + 0.5).astype(np.uint8), mode="RGB")
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, optimize=True)

    # --- Derivação da tabela de limiares ---------------------------------
    d = field_values(r, g, b)
    print(f"\ncampo d: media={d.mean():.3f} desvio={d.std():.3f} "
          f"p1={np.percentile(d, 1):.3f} p99={np.percentile(d, 99):.3f}")
    nodes = derive_thr(d)
    print("CLOUD_THR bruta (quantil do campo, 21 nos):")
    for i in range(0, 21, 4):
        chunk = ", ".join(f"{v:.6f}" for v in nodes[i:i + 4])
        print(f"    {chunk},")

    final = compose_screen_calibration(nodes)
    print("\nCLOUD_THR FINAL (cobertura = fracao de ceu NA TELA):")
    for i in range(0, 21, 4):
        chunk = ", ".join(f"{v:.6f}" for v in final[i:i + 4])
        print(f"    {chunk},")

    # Verificação: cobertura pedida → fração de céu na tela (as duas etapas).
    print("\nverificacao (cobertura -> fracao de ceu na tela):")
    field_nodes = np.linspace(0.0, 1.0, 21)
    for cov in (0.04, 0.10, 0.30, 0.48, 0.55, 0.80, 0.97, 1.00):
        thr = float(np.interp(cov, field_nodes, final))
        field_frac = float((d > thr).mean())
        screen_frac = float(np.interp(field_frac, SCREEN_CAL_FIELD,
                                      SCREEN_CAL_SCREEN))
        print(f"  cov={cov:.2f} thr={thr:.4f} campo={field_frac:.3f} "
              f"tela={screen_frac:.3f}")

    size_kb = os.path.getsize(out_path) / 1024.0
    print(f"\nsalvo: {out_path}  ({SIZE}x{SIZE}, {size_kb:.0f} KB)")
    print("memoria em VRAM (RGB8 + mipmaps ~1.33x): "
          f"{SIZE*SIZE*3*1.333/1024/1024:.2f} MB")

    def seam_err(a):
        return float(np.abs(a[:, 0] - a[:, -1]).mean()
                     + np.abs(a[0, :] - a[-1, :]).mean())

    print(f"erro de costura (0 = perfeito): R={seam_err(r):.4f} "
          f"G={seam_err(g):.4f} B={seam_err(b):.4f}")


if __name__ == "__main__":
    main()