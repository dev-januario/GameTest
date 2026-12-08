"""Gera a textura de ruído TILEÁVEL das nuvens (resources/cloud_noise.png).

Por que uma textura e não ruído procedural por pixel
----------------------------------------------------
O shader antigo calculava `fbm2` (4 oitavas × 4 hashes) mais `billow2` mais
erosão, três vezes por pixel de céu — e o resultado ainda era uma mancha
borrada, porque um fbm de 3-4 oitavas não tem bordas definidas: ele é,
literalmente, ruído suave. Subir as oitavas para ter borda custaria muito
mais caro por pixel no renderer Compatibility.

Uma textura pré-computada resolve os dois lados: pagamos o custo UMA vez (aqui,
em Python) e no shader fica só `texture()` com mipmaps e filtro trilinear —
barato e com detalhe de alta frequência de graça.

Canais
------
R — FORMA base: fbm de 3 oitavas, frequência baixa. Define as massas.
G — DETALHE: fbm de 4 oitavas, ~3x a frequência do R. Quebra as bordas e dá
    a "escama" interna. Amostrado com scroll em OUTRA direção no shader, para
    a nuvem evoluir sem loop visível.
B — FIAPOS: ridged noise (1 - |2n-1|) de alta frequência, alongado. Vira o
    cirro e a borda prateada perto do Sol.

Tileável
--------
O ruído de valor usa indexação com wrap (`i % period`), então a textura repete
sem costura em ambos os eixos. Isso é obrigatório: a projeção planar do shader
amostra coordenadas que crescem sem limite, e qualquer descontinuidade na
borda viraria uma linha visível no céu.

Uso:
    python3 tools/make_cloud_noise.py
"""
import os

import numpy as np
from PIL import Image

SIZE = 512
F = np.float32


def _hash2(ix, iy, seed):
    """Hash determinístico por célula da grade (sem estado global)."""
    # Aritmética em uint64 com máscara explícita: os produtos estouram 64 bits
    # se feitos em Python int puro, e int64 do numpy não aceita a constante.
    m = np.uint64(0xFFFFFFFFFFFFFFFF)
    a = (ix.astype(np.uint64) * np.uint64(374761393)) & m
    b = (iy.astype(np.uint64) * np.uint64(668265263)) & m
    h = (a + b + np.uint64((seed * 1442695040888963407) & 0xFFFFFFFFFFFFFFFF)) & m
    h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & m
    h = h ^ (h >> np.uint64(16))
    return ((h & np.uint64(0xFFFFFF)).astype(np.float64) / 16777215.0).astype(F)


def _smooth(t):
    """Quintic — derivadas contínuas, sem facetas visíveis."""
    return t * t * t * (t * (t * F(6.0) - F(15.0)) + F(10.0))


def tileable_noise(size, period, seed):
    """Ruído de valor TILEÁVEL: a grade tem `period` células e dá a volta."""
    xs = np.arange(size, dtype=F) / F(size) * F(period)
    ys = np.arange(size, dtype=F) / F(size) * F(period)
    ix = np.floor(xs).astype(np.int64)
    iy = np.floor(ys).astype(np.int64)
    fx = _smooth(xs - ix)
    fy = _smooth(ys - iy)

    ix0 = ix % period
    iy0 = iy % period
    ix1 = (ix + 1) % period
    iy1 = (iy + 1) % period

    # Broadcasting para a grade 2D.
    a = _hash2(ix0[None, :], iy0[:, None], seed)
    b = _hash2(ix1[None, :], iy0[:, None], seed)
    c = _hash2(ix0[None, :], iy1[:, None], seed)
    d = _hash2(ix1[None, :], iy1[:, None], seed)

    top = a + (b - a) * fx[None, :]
    bot = c + (d - c) * fx[None, :]
    return top + (bot - top) * fy[:, None]


def fbm(size, base_period, octaves, seed, gain=0.5):
    """Soma de oitavas; cada oitava dobra a frequência e mantém a tileagem."""
    out = np.zeros((size, size), dtype=F)
    amp = F(1.0)
    total = F(0.0)
    period = base_period
    for i in range(octaves):
        out += amp * tileable_noise(size, period, seed + i * 71)
        total += amp
        amp *= F(gain)
        period *= 2
    return out / total


def ridged(size, base_period, octaves, seed):
    """Ruído ridged: cristas finas (fiapos de cirro)."""
    out = np.zeros((size, size), dtype=F)
    amp = F(1.0)
    total = F(0.0)
    period = base_period
    for i in range(octaves):
        n = tileable_noise(size, period, seed + i * 131)
        out += amp * (F(1.0) - np.abs(n * F(2.0) - F(1.0)))
        total += amp
        amp *= F(0.5)
        period *= 2
    return out / total


def normalize(x):
    lo, hi = float(x.min()), float(x.max())
    if hi - lo < 1e-6:
        return np.zeros_like(x)
    return (x - F(lo)) / F(hi - lo)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_path = os.path.join(root, "resources", "cloud_noise.png")

    print("gerando forma base (R)...")
    r = fbm(SIZE, 4, 3, seed=11)
    print("gerando detalhe (G)...")
    g = fbm(SIZE, 12, 4, seed=29)
    print("gerando fiapos (B)...")
    b = ridged(SIZE, 16, 3, seed=47)

    r = normalize(r)
    g = normalize(g)
    b = normalize(b)

    # Contraste: as nuvens precisam de gradiente utilizável em toda a faixa.
    # Sem isso o campo fica concentrado no meio e o limiar de cobertura
    # praticamente não muda nada (foi o bug da v1.9: distribuição estreita).
    for name, arr in (("R", r), ("G", g), ("B", b)):
        p2, p98 = np.percentile(arr, 2), np.percentile(arr, 98)
        arr = np.clip((arr - p2) / max(p98 - p2, 1e-6), 0.0, 1.0)
        print(f"  {name}: p2={p2:.3f} p98={p98:.3f} "
              f"media={arr.mean():.3f} desvio={arr.std():.3f}")

    p2, p98 = np.percentile(r, 2), np.percentile(r, 98)
    r = np.clip((r - p2) / max(p98 - p2, 1e-6), 0.0, 1.0)
    p2, p98 = np.percentile(g, 2), np.percentile(g, 98)
    g = np.clip((g - p2) / max(p98 - p2, 1e-6), 0.0, 1.0)
    p2, p98 = np.percentile(b, 2), np.percentile(b, 98)
    b = np.clip((b - p2) / max(p98 - p2, 1e-6), 0.0, 1.0)

    rgb = np.stack([r, g, b], axis=-1)
    img = Image.fromarray((rgb * 255.0 + 0.5).astype(np.uint8), mode="RGB")
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, optimize=True)

    size_kb = os.path.getsize(out_path) / 1024.0
    print(f"\nsalvo: {out_path}  ({SIZE}x{SIZE}, {size_kb:.0f} KB)")

    # Verificação de tileagem: a coluna 0 deve continuar a coluna -1.
    def seam_err(a):
        return float(np.abs(a[:, 0] - a[:, -1]).mean()
                     + np.abs(a[0, :] - a[-1, :]).mean())

    print(f"erro de costura (0 = perfeito): R={seam_err(r):.4f} "
          f"G={seam_err(g):.4f} B={seam_err(b):.4f}")
    print("memória em VRAM (RGB8 + mipmaps ~1.33x): "
          f"{SIZE*SIZE*3*1.333/1024/1024:.2f} MB")


if __name__ == "__main__":
    main()