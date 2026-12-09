#!/usr/bin/env python3
"""Compara duas pastas de capturas (antes/depois) e reporta a diferença.

Uso:
    .venv-tools/bin/python tools/diff_captures.py <pasta_antes> <pasta_depois>

Para cada PNG com o MESMO nome nas duas pastas, calcula:
  - mean_abs  : diferença média absoluta em luminância (0..255)
  - p99_abs   : percentil 99 da diferença (pixels que mais mudaram)
  - frac>8    : fração de pixels com diferença > 8 (mudança perceptível)

Referência de ruído de render (medida no projeto): mean 0.76 / p99 3.
Diferenças abaixo disso são ruído de GPU, não mudança visual.

Saída: tabela por arquivo + resumo. Retorna código 1 se NENHUM par for
encontrado (erro de uso), 0 caso contrário.
"""
import sys
import os
import glob
import numpy as np
from PIL import Image

NOISE_MEAN = 0.76
NOISE_P99 = 3.0


def load_luma(path, size=None):
    img = Image.open(path).convert("RGB")
    if size is not None and img.size != size:
        img = img.resize(size, Image.BILINEAR)
    a = np.asarray(img, dtype=np.float32)
    return 0.299 * a[:, :, 0] + 0.587 * a[:, :, 1] + 0.114 * a[:, :, 2]


def diff_pair(a_path, b_path):
    b = load_luma(b_path)
    a = load_luma(a_path, size=(b.shape[1], b.shape[0]))
    d = np.abs(a - b)
    return {
        "mean": float(d.mean()),
        "p99": float(np.percentile(d, 99)),
        "frac8": float((d > 8.0).mean()),
    }


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 1
    before_dir, after_dir = sys.argv[1], sys.argv[2]
    before = {os.path.basename(p): p for p in glob.glob(os.path.join(before_dir, "*.png"))}
    after = {os.path.basename(p): p for p in glob.glob(os.path.join(after_dir, "*.png"))}
    common = sorted(set(before) & set(after))
    if not common:
        print(f"[ERRO] Nenhum PNG com o mesmo nome em {before_dir} e {after_dir}")
        return 1

    print(f"{'arquivo':38s} {'mean':>7s} {'p99':>7s} {'%>8':>7s}  {'status'}")
    print("-" * 78)
    changed = 0
    for name in common:
        r = diff_pair(before[name], after[name])
        if r is None:
            print(f"{name:38s}  (dimensões diferentes)")
            continue
        sig = "MUDOU" if (r["mean"] > NOISE_MEAN and r["p99"] > NOISE_P99) else "~igual"
        if sig == "MUDOU":
            changed += 1
        print(f"{name:38s} {r['mean']:7.2f} {r['p99']:7.2f} {r['frac8']*100:6.1f}%  {sig}")

    print("-" * 78)
    print(f"{len(common)} pares comparados · {changed} com mudança acima do ruído "
          f"(mean>{NOISE_MEAN}, p99>{NOISE_P99})")
    return 0


if __name__ == "__main__":
    sys.exit(main())