"""Detecta COSTURA e ESTIRAMENTO nas capturas do giro 360°.

Duas métricas objetivas:

1. COSTURA — no giro 360° em passos de 45°, cada frame tem 70° de FOV. Se a
   textura/projeção tivesse emenda, apareceria como uma linha vertical nítida
   em algum frame. Medimos o gradiente horizontal máximo por coluna: uma
   emenda produz um pico isolado muito acima da mediana.

2. ESTIRAMENTO no horizonte — perto do horizonte a projeção planar comprime o
   UV. Se não houvesse fade, apareceriam faixas horizontais longas. Medimos a
   razão de aspecto média das nuvens detectadas por faixa de elevação.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/skybat"


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 255.0


def luma(a):
    return 0.2126 * a[:, :, 0] + 0.7152 * a[:, :, 1] + 0.0722 * a[:, :, 2]


def seam_score(a):
    """Detecta EMENDA (linha vertical de 1 coluna) no céu.

    Uma emenda real tem assinatura própria: o gradiente é alto em UMA coluna e
    volta ao normal imediatamente na coluna seguinte. Uma borda de nuvem é
    LARGA (várias colunas com gradiente elevado).

    Medimos `isolamento` = pico / média das 6 colunas vizinhas. Emenda → muito
    alto (>5). Borda de nuvem → ~1-2, porque as vizinhas também têm gradiente.

    IMPORTANTE: recorta o CENTRO do quadro. A primeira versão media a largura
    inteira e acusava "costura" em TODOS os frames — mas o pico era a BORDA DO
    PAINEL DE DEBUG (à direita), não o céu.
    """
    l = luma(a)
    h, w = l.shape
    # Região ESTRITAMENTE de céu, longe de TODO elemento de HUD:
    #   * x 25%..62%  → evita o painel de debug (direita) e o minimapa
    #   * y 15%..50%  → começa ABAIXO do painel de título (que termina em ~13%
    #                   da altura) e acima dos prédios.
    # Sem esses recortes o detector acusava "costura" em TODOS os frames na
    # mesma coluna — era a borda vertical do painel de título, não o céu.
    x0, x1 = int(w * 0.25), int(w * 0.62)
    y0, y1 = int(h * 0.15), int(h * 0.50)
    sky = l[y0:y1, x0:x1]
    col = np.abs(np.diff(sky, axis=1)).mean(axis=0)
    n = len(col)
    best_iso = 0.0
    best_col = -1
    for i in range(3, n - 3):
        neigh = np.concatenate([col[i - 3:i], col[i + 1:i + 4]])
        base = float(neigh.mean())
        iso = float(col[i]) / max(base, 1e-6)
        if iso > best_iso:
            best_iso = iso
            best_col = i
    return best_iso, best_col, float(np.median(col))


def band_metrics(a, bands=6):
    """Por faixa horizontal, mede o gradiente vertical/horizontal médio.

    Horizonte com estiramento tem gradiente HORIZONTAL muito menor que o
    VERTICAL (faixas longas e achatadas). Nuvens saudáveis têm os dois
    comparáveis.
    """
    l = luma(a)
    h = l.shape[0]
    out = []
    for i in range(bands):
        y0 = int(h * (0.05 + 0.55 * i / bands))
        y1 = int(h * (0.05 + 0.55 * (i + 1) / bands))
        if y1 - y0 < 4:
            continue
        b = l[y0:y1, :]
        gx = float(np.abs(np.diff(b, axis=1)).mean())
        gy = float(np.abs(np.diff(b, axis=0)).mean())
        out.append((i, gx, gy, gx / max(gy, 1e-6)))
    return out


if __name__ == "__main__":
    spin = sorted(glob.glob(os.path.join(OUT, "spin_*.png")))
    if not spin:
        print("sem capturas spin_* em", OUT)
        sys.exit(1)

    print("=== COSTURA (giro 360°) ===")
    print("isolamento = pico / média das vizinhas (emenda real > 5; borda de nuvem ~1-2)")
    print(f"{'frame':<14}{'isolamento':>12}{'coluna':>8}  veredito")
    worst = 0.0
    for p in spin:
        iso, col, med = seam_score(load(p))
        worst = max(worst, iso)
        verdict = "OK" if iso < 5.0 else "SUSPEITO"
        print(f"{os.path.basename(p):<14}{iso:>12.2f}{col:>8}  {verdict}")
    print(f"\npior isolamento = {worst:.2f} (limite 5.0)")

    print("\n=== ESTIRAMENTO por faixa de elevação ===")
    print("(gx/gy ≈ 1 = nuvens isotrópicas; << 1 = faixas esticadas)")
    sample = os.path.join(OUT, "h009.0_partly_cloudy_side.png")
    if not os.path.exists(sample):
        cands = sorted(glob.glob(os.path.join(OUT, "*partly_cloudy_side.png")))
        sample = cands[0] if cands else None
    if sample:
        print(f"amostra: {os.path.basename(sample)}")
        print(f"{'faixa':>6}{'gx':>9}{'gy':>9}{'gx/gy':>8}  veredito")
        for i, gx, gy, r in band_metrics(load(sample)):
            v = "OK" if r > 0.45 else ("esticado" if r < 0.25 else "leve")
            print(f"{i:>6}{gx:>9.4f}{gy:>9.4f}{r:>8.2f}  {v}")