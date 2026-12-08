"""Recalibra CLOUD_THR para o campo de nuvens baseado em TEXTURA (v2).

O campo mudou por completo: antes era `fbm2`/`billow2` procedurais, agora é
`texture(cloud_noise).r` menos erosão por `.g`. A tabela CLOUD_THR da v1.9 está
calibrada para o campo antigo e produziria cobertura errada.

Aqui replicamos o campo do shader em Python, usando a MESMA textura que o jogo
carrega (resources/cloud_noise.png), e derivamos o limiar por quantil para cada
cobertura alvo. Como o campo é uma textura e não ruído analítico, a replicação
é exata — não há divergência de implementação.

Uso:
    python3 tools/calibrate_cloud_texture_thr.py
"""
import os

import numpy as np
from PIL import Image

SIZE = 512


def load_noise():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    path = os.path.join(root, "resources", "cloud_noise.png")
    img = Image.open(path).convert("RGB")
    a = np.asarray(img).astype(np.float32) / 255.0
    return a[:, :, 0], a[:, :, 1], a[:, :, 2]


def bilinear(tex, u, v):
    """Amostragem bilinear com WRAP — igual ao repeat_enable do shader."""
    h, w = tex.shape
    x = (u % 1.0) * w - 0.5
    y = (v % 1.0) * h - 0.5
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    fx = (x - x0).astype(np.float32)
    fy = (y - y0).astype(np.float32)
    x0m, x1m = x0 % w, (x0 + 1) % w
    y0m, y1m = y0 % h, (y0 + 1) % h
    a = tex[y0m, x0m]
    b = tex[y0m, x1m]
    c = tex[y1m, x0m]
    d = tex[y1m, x1m]
    top = a + (b - a) * fx
    bot = c + (d - c) * fx
    return top + (bot - top) * fy


def camera_rays(fov_deg=70.0, pitch_deg=28.0, w=300, h=169):
    """Raios da câmera de validação (mesma convenção do shader)."""
    aspect = 16.0 / 9.0
    ty = np.tan(np.radians(fov_deg) / 2.0)
    tx = ty * aspect
    xs = np.linspace(-tx, tx, w, dtype=np.float32)
    ys = np.linspace(-ty, ty, h, dtype=np.float32)
    NX, NY = np.meshgrid(xs, ys)
    cx, cy, cz = NX, NY, -np.ones_like(NX)
    p = np.radians(pitch_deg)
    ry = cy * np.cos(p) - cz * np.sin(p)
    rz = cy * np.sin(p) + cz * np.cos(p)
    d = np.stack([cx, ry, rz], axis=-1).astype(np.float32)
    return (d / np.linalg.norm(d, axis=-1, keepdims=True)).astype(np.float32)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


PROJECTION = 1.7
SCALE = 0.42
DET = 1.0


def low_layer_field(d, tex_r, tex_g):
    """dens_low do shader (cumulus puro: sem stratus)."""
    up = d[..., 1]
    y = np.maximum(up, 0.0)
    # cloud_layer(d, 1.0*proj) * 0.42
    plx = (d[..., 0] / (y + 0.12) * PROJECTION * SCALE).astype(np.float32)
    ply = (d[..., 2] / (y + 0.12) * PROJECTION * SCALE).astype(np.float32)
    form = bilinear(tex_r, plx, ply)
    det_uv_x = plx * 3.2 + 0.37
    det_uv_y = ply * 3.2 + 0.71
    detail = bilinear(tex_g, det_uv_x, det_uv_y)
    return form - (1.0 - detail) * (0.10 + (0.26 - 0.10) * DET)


CASES = [
    ("clear", 0.00, 0.10),
    ("partly_cloudy", 0.20, 0.34),
    ("overcast", 0.78, 0.72),
    ("rain", 0.84, 0.78),
    ("storm", 0.95, 0.90),
    ("fog", 0.22, 0.40),
]
ALPHA_MIN = 0.35
SOFT = 0.10


def main():
    tex_r, tex_g, _ = load_noise()
    d = camera_rays()
    up = d[..., 1]
    sky = up > 0.05
    field = low_layer_field(d, tex_r, tex_g)
    hfade = smoothstep(0.015, 0.115, up)
    v = field[sky]

    print("campo (dens_low) no céu visível:")
    for p in (1, 5, 25, 50, 75, 95, 99):
        print(f"  p{p:02d} = {np.percentile(v, p):.4f}")
    print(f"  min={v.min():.4f} max={v.max():.4f} "
          f"media={v.mean():.4f} desvio={v.std():.4f}")

    # Distribuição uniforme? (ideal para limiar por quantil)
    hist, _ = np.histogram(v, bins=10, range=(float(v.min()), float(v.max())))
    frac = 100.0 * hist / hist.sum()
    print("  distribuição (10 faixas, ideal 10% cada): "
          + " ".join(f"{x:.1f}" for x in frac))

    # Limiar por QUANTIL dá o ponto de partida, mas a janela `soft` do
    # smoothstep e o piso de opacidade deslocam a fração medida. Resolvemos o
    # limiar por BUSCA BINÁRIA na métrica final (opacidade visível > 0.35),
    # que é a mesma que o harness de aceite usa.
    covs = np.arange(0, 21) * 0.05

    def measured(thr, dens):
        c_low = smoothstep(thr, thr + SOFT, field)
        a = c_low * (0.88 + (1.0 - 0.88) * dens) * hfade
        return float((a[sky] > ALPHA_MIN).mean())

    def solve(cov, dens):
        if cov <= 0.0:
            return float(v.max()) + 1e-3
        if cov >= 1.0:
            return float(v.min()) - 1e-3
        lo, hi = float(v.min()) - 0.2, float(v.max()) + 0.2
        for _ in range(60):
            mid = 0.5 * (lo + hi)
            if measured(mid, dens) > cov:
                lo = mid
            else:
                hi = mid
        return 0.5 * (lo + hi)

    # A densidade varia por clima; usamos 0.72 (mediana do catálogo) para a
    # calibração, e o piso 0.88 de opacidade absorve a diferença.
    lut = np.array([solve(c, 0.72) for c in covs])
    for i in range(1, len(lut)):
        lut[i] = min(lut[i], lut[i - 1])

    print("\n=== validação (fração de céu com opacidade visível) ===")
    print(f"{'clima':<16}{'alvo%':>7}{'medido%':>9}{'erro':>7}")
    err = 0.0
    for name, cov, dens in CASES:
        thr = float(np.interp(cov, covs, lut))
        c_low = smoothstep(thr, thr + SOFT, field)
        a = c_low * (0.88 + (1.0 - 0.88) * dens) * hfade
        got = 100.0 * float((a[sky] > ALPHA_MIN).mean())
        err += abs(got - 100.0 * cov)
        print(f"{name:<16}{100*cov:>7.0f}{got:>9.1f}{got-100*cov:>7.1f}")
    print(f"{'erro medio':<16}{'':>7}{'':>9}{err/len(CASES):>7.2f}")

    print("\n=== CLOUD_THR para o shader ===")
    print("const float CLOUD_THR[21] = float[21](")
    for i in range(0, 21, 4):
        print("\t" + ", ".join("%.6f" % t for t in lut[i:i + 4]) + ",")
    print(");")


if __name__ == "__main__":
    main()