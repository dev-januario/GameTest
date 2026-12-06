#!/usr/bin/env python3
"""Gera as texturas da Lua a partir dos mapas REAIS da NASA (LRO / CGI Moon Kit).

Fonte (domínio público):
  https://svs.gsfc.nasa.gov/4720  — "CGI Moon Kit"
    lroc_color_poles_2k.tif  → albedo colorido equirretangular
    ldem_3_8bit.jpg          → heightmap (LOLA) equirretangular

O jogo desenha a Lua como um DISCO (projeção ortográfica do hemisfério
visível). Este script reprojeta os mapas equirretangulares para essa vista,
o que é geometricamente exato e evita distorção de UV no shader.

Saídas (1024x1024, disco inscrito):
  resources/moon/moon_albedo.png  — albedo em cinza quente neutro
  resources/moon/moon_height.png  — heightmap (relevo) para perturbar a normal

Paleta (definida pelo projeto, saturação <= 8%):
  terras altas  #B9B4AA .. #CFCAC0
  mares         #6F6C68 .. #85817C
  sombra        #4A4845

Uso:
    python3 tools/make_moon_textures.py <pasta_com_os_tiffs> [saida_dir]
"""
import math
import os
import sys

from PIL import Image

OUT_SIZES = (1024, 2048)
## Nome-base de cada saída; o sufixo com o tamanho é acrescentado.
# 1024 → moon_albedo.png / moon_height.png        (escalas < 2.35x)
# 2048 → moon_albedo_2k.png / moon_height_2k.png  (escalas >= 2.35x)

# --- Paleta neutra (saturação muito baixa, cinza levemente quente) ---------
HIGHLAND_LO = (0xB9, 0xB4, 0xAA)   # terra alta mais escura
HIGHLAND_HI = (0xCF, 0xCA, 0xC0)   # terra alta mais clara
MARIA_LO = (0x6F, 0x6C, 0x68)      # mar mais escuro
MARIA_HI = (0x85, 0x81, 0x7C)      # mar mais claro
SHADOW = (0x4A, 0x48, 0x45)        # fundo de cratera

# Faixa de luminância que separa "mar" de "terra alta" no mapa da NASA.
MARIA_LEVEL = 0.42
HIGHLAND_LEVEL = 0.72


def lerp(a, b, t):
    return a + (b - a) * t


def lerp_rgb(a, b, t):
    return tuple(lerp(a[i], b[i], t) for i in range(3))


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    src = sys.argv[1]
    out_dir = sys.argv[2] if len(sys.argv) > 2 else "resources/moon"

    color_path = os.path.join(src, "lroc_color_poles_8k.tif")
    if not os.path.exists(color_path):
        color_path = os.path.join(src, "lroc_color_poles_2k.tif")
    if not os.path.exists(color_path):
        color_path = os.path.join(src, "lroc_color_poles_1k.jpg")
    # Heightmap: prefere o 16-bit (5760x2880); cai para o 8-bit (1024x512).
    height_path = os.path.join(src, "ldem_16.tif")
    if not os.path.exists(height_path):
        height_path = os.path.join(src, "ldem_3_8bit.jpg")
    if not os.path.exists(color_path):
        print(f"ERRO: mapa de cor não encontrado em {src}")
        return 1

    color = Image.open(color_path).convert("RGB")
    cw, ch = color.size
    cpx = color.load()
    print(f"albedo equirretangular: {color.size}")

    height = None
    hpx = None
    hw = hh = 0
    h_lo = 0.0
    h_hi = 1.0
    if os.path.exists(height_path):
        height = Image.open(height_path)
        if height.mode not in ("L", "F"):
            height = height.convert("L")
        hpx = height.load()
        hw, hh = height.size
        print(f"heightmap equirretangular: {height.size} ({height.mode})")
        if height.mode == "F":
            # O TIFF da LOLA traz ELEVAÇÃO em km (ex.: -7.8 .. +8.6). É preciso
            # reescalar min..max para 0..255; usar clamp(0,1) achataria todo o
            # hemisfério sul (elevação negativa) em zero e mataria o relevo.
            h_lo = min(hpx[x, y] for y in range(0, hh, 16)
                for x in range(0, hw, 16))
            h_hi = max(hpx[x, y] for y in range(0, hh, 16)
                for x in range(0, hw, 16))
            print(f"  faixa de elevação: {h_lo:.2f} .. {h_hi:.2f} km")
    else:
        print("AVISO: heightmap ausente; relevo virá do próprio albedo")

    os.makedirs(out_dir, exist_ok=True)
    for out_size in OUT_SIZES:
        _render_disc(cpx, cw, ch, height, hpx, hw, hh, h_lo, h_hi, out_size,
            out_dir)
    return 0


def _render_disc(cpx, cw, ch, height, hpx, hw, hh, h_lo, h_hi, out_size, out_dir):
    albedo = Image.new("RGB", (out_size, out_size), (0, 0, 0))
    a_out = albedo.load()
    height_out = Image.new("L", (out_size, out_size), 0)
    h_out = height_out.load()

    half = out_size / 2.0
    for py in range(out_size):
        # v em [-1, 1]: +1 no topo (norte).
        v = -(py - half + 0.5) / half
        for px in range(out_size):
            u = (px - half + 0.5) / half
            r2 = u * u + v * v
            if r2 > 1.0:
                continue  # fora do disco (fica preto; o shader descarta)
            z = math.sqrt(1.0 - r2)

            # Coordenadas no referencial da Lua: X leste, Y norte, Z para nós.
            # Longitude 0 = centro da face visível.
            lon = math.atan2(u, z)          # [-pi/2, pi/2]
            lat = math.asin(max(-1.0, min(1.0, v)))

            # Mapeia para a imagem equirretangular (lon 0 no centro).
            su = (lon / (2.0 * math.pi) + 0.5) * (cw - 1)
            sv = (0.5 - lat / math.pi) * (ch - 1)
            ix = max(0, min(cw - 1, int(su + 0.5)))
            iy = max(0, min(ch - 1, int(sv + 0.5)))

            rr, gg, bb = cpx[ix, iy]
            # Luminância perceptual do mapa NASA.
            lum = (0.299 * rr + 0.587 * gg + 0.114 * bb) / 255.0

            # Remapeia para a paleta neutra do projeto.
            if lum <= MARIA_LEVEL:
                t = lum / MARIA_LEVEL
                col = lerp_rgb(MARIA_LO, MARIA_HI, t)
            else:
                t = (lum - MARIA_LEVEL) / (HIGHLAND_LEVEL - MARIA_LEVEL)
                t = max(0.0, min(1.0, t))
                col = lerp_rgb(MARIA_HI, HIGHLAND_HI, t)
            # As áreas mais escuras (fundos de cratera) descem até SHADOW.
            if lum < 0.16:
                t2 = lum / 0.16
                col = lerp_rgb(SHADOW, MARIA_LO, t2)
            a_out[px, py] = (int(col[0]), int(col[1]), int(col[2]))

            if hpx is not None:
                hs = (lon / (2.0 * math.pi) + 0.5) * (hw - 1)
                hv = (0.5 - lat / math.pi) * (hh - 1)
                hix = max(0, min(hw - 1, int(hs + 0.5)))
                hiy = max(0, min(hh - 1, int(hv + 0.5)))
                sample = hpx[hix, hiy]
                if height.mode == "F":
                    # Elevação em km → 0..255 pela faixa real observada.
                    span = max(h_hi - h_lo, 1e-6)
                    sample = int(max(0.0, min(1.0,
                        (sample - h_lo) / span)) * 255.0)
                h_out[px, py] = int(sample)
            else:
                h_out[px, py] = int(lum * 255)

    suffix = "" if out_size == 1024 else "_2k"
    ap = os.path.join(out_dir, f"moon_albedo{suffix}.png")
    hp = os.path.join(out_dir, f"moon_height{suffix}.png")
    albedo.save(ap, optimize=True)
    height_out.save(hp, optimize=True)
    print(f"salvo {ap} ({out_size}x{out_size})")
    print(f"salvo {hp} ({out_size}x{out_size})")


if __name__ == "__main__":
    raise SystemExit(main())