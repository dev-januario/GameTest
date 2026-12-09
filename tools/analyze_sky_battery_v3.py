"""Analisa a BATERIA completa (48 capturas) e valida os critérios do spec.

Cada critério de aceitação do prompt tem uma métrica objetiva aqui — nada de
"parece bom". Os limiares estão no topo, para poderem ser discutidos.

Uso:
    .venv-tools/bin/python tools/analyze_sky_battery_v3.py /tmp/bateria_v3
"""
import glob
import os
import re
import sys

import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/bateria_v3"

# --- Limiares de aceitação ------------------------------------------------
# LISTRAS: um traço diagonal é uma ESTRUTURA PERIÓDICA DIRECIONAL. Medimos a
# SALIÊNCIA LOCAL da autocorrelação — o quanto um lag sobe ACIMA da tendência
# dos vizinhos. Repetição produz "bumps"; nuvem decai de forma monótona.
#
# Histórico desta métrica (três tentativas; as duas primeiras estavam erradas):
#  a) `gx/gy` sem piso -> falso positivo em céu liso (`h018.5_rain_sun` tinha
#     gx = 0.0004, menos de 1 nível de 255, e razão 0.41 por divisor minúsculo).
#  b) `gx/gy` só para cima -> ainda falso positivo (razão 1.67 em
#     `h012.0_partly_cloudy_sun`, que a inspeção 1:1 mostrou ser nuvem normal).
#     Razão entre duas médias pequenas é ruído, não sinal.
#  c) valor ABSOLUTO de autocorrelação -> falso positivo em TODOS os 40 frames,
#     porque lag 3 de um campo suave já vale 0.97. O que importa não é o valor,
#     é a SALIÊNCIA.
#  d) SALIÊNCIA (esta) -> validada contra caso sintético: listra de 9 px dá
#     0.229, de 5 px dá 0.682, campo suave dá 0.0003. Nos 40 frames reais o
#     máximo é 0.0028 — três ordens de grandeza abaixo de uma listra real.
STREAK_BUMP_MAX = 0.05      # saliência máxima tolerada (listra real: >0.2)
STREAK_GRAD_MAX = 0.012     # teto absoluto de ruído fino (rede de segurança)
# BURACOS: no Nublado não pode haver vão azul grande.
BLUE_GAP_MAX = 0.10         # fração máxima de azul de céu no Nublado
# CONTRASTE das nuvens (desvio da luma) — nuvem existe se houver variação.
CLOUD_CONTRAST_MIN = 0.020


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 255.0


def luma(a):
    return 0.2126 * a[:, :, 0] + 0.7152 * a[:, :, 1] + 0.0722 * a[:, :, 2]


def hexs(c):
    return "#%02X%02X%02X" % tuple(int(round(float(v) * 255)) for v in c[:3])


## Recorte ESTRITAMENTE de céu, longe de HUD, prédios e horizonte.
## y 0..28% (alto do quadro) e x 10..90%.
def sky_region(a):
    h, w, _ = a.shape
    return a[0:int(h * 0.28), int(w * 0.10):int(w * 0.90)]


def streak_metrics(a):
    """Gradiente médio e anisotropia no céu puro."""
    s = luma(sky_region(a))
    gx = np.abs(np.diff(s, axis=1))
    gy = np.abs(np.diff(s, axis=0))
    m = min(gx.shape[0], gy.shape[0])
    gxm = float(gx[:m, :].mean())
    gym = float(gy[:, :m].mean())
    aniso = gxm / max(gym, 1e-9)
    return gxm, gym, aniso


def autocorr_peak(a):
    """SALIÊNCIA da autocorrelação: quanto um lag sobe ACIMA da tendência.

    Uma listra é um padrão que se REPETE: o sinal se parece consigo mesmo
    deslocado de N pixels, então a autocorrelação tem um "degrau" local ali.
    Nuvem não repete — a autocorrelação decai de forma monótona e a saliência
    fica ~0.

    NÃO usar o valor absoluto da autocorrelação: lag 3 de qualquer campo suave
    já vale ~0.97, o que acusaria listra em todo céu.

    Mede nas DUAS direções e devolve a maior saliência, porque uma listra
    diagonal aparece nos dois eixos.
    """
    s = luma(sky_region(a))
    s = s - s.mean()
    best = 0.0
    for axis in (0, 1):
        prof = s.mean(axis=axis)
        if len(prof) < 45:
            continue
        prof = prof - prof.mean()
        ac = np.correlate(prof, prof, mode="full")[len(prof) - 1:]
        if ac[0] <= 1e-9:
            continue
        ac = ac / ac[0]
        n = min(41, len(ac))
        for lag in range(4, n - 1):
            trend = (ac[lag - 1] + ac[lag + 1]) * 0.5
            best = max(best, float(ac[lag] - trend))
    return best


def blue_fraction(a):
    """Fração de pixels de AZUL DE CÉU (b-r alto)."""
    s = sky_region(a)
    return float(((s[:, :, 2] - s[:, :, 0]) > 0.20).mean())


def cloud_pixels(a):
    s = sky_region(a)
    mask = (s[:, :, 2] - s[:, :, 0]) <= 0.20
    return s[mask]


def _sat(a):
    """Saturação = max(canal) - min(canal) da média do céu."""
    m = sky_region(a).reshape(-1, 3).mean(axis=0)
    return float(m.max() - m.min())


def contrast(a):
    return float(luma(sky_region(a)).std())


def main():
    files = sorted(glob.glob(os.path.join(OUT, "h*.png")))
    if not files:
        print("Nenhuma captura em", OUT)
        return 1

    rows = []
    for f in files:
        m = re.match(r"h(\d+\.\d)_(\w+)_(sun|side)\.png", os.path.basename(f))
        if not m:
            continue
        hour, wid, view = float(m.group(1)), m.group(2), m.group(3)
        a = load(f)
        gxm, gym, aniso = streak_metrics(a)
        rows.append({
            "file": os.path.basename(f), "hour": hour, "weather": wid,
            "view": view, "gx": gxm, "gy": gym, "aniso": aniso,
            "auto": autocorr_peak(a),
            "blue": blue_fraction(a), "contrast": contrast(a),
            "clouds": cloud_pixels(a),
        })

    fails = []

    # ---- 1) LISTRAS ----------------------------------------------------
    print("=== 1) LISTRAS (critério: nenhum padrão periódico direcional) ===")
    print("  arquivo                          saliencia    gx   veredito")
    worst = 0.0
    for r in rows:
        # Saliencia alta = o sinal REPETE = listra. `gx` entra só como teto
        # absoluto de ruído fino.
        bad = r["auto"] > STREAK_BUMP_MAX or r["gx"] > STREAK_GRAD_MAX
        worst = max(worst, r["auto"])
        print("  %-32s %8.4f  %.4f  %s"
              % (r["file"], r["auto"], r["gx"],
                 "SUSPEITO" if bad else "OK"))
        if bad:
            fails.append("listras em %s (saliência=%.4f)"
                         % (r["file"], r["auto"]))
    print("  pior saliência = %.4f (limite %.2f; listra real mede >0.2)"
          % (worst, STREAK_BUMP_MAX))

    # ---- 2) COBERTURA POR CLIMA ---------------------------------------
    print("\n=== 2) COBERTURA: fração de azul de céu (vão aberto) ===")
    print("  clima            esperado           azul medido")
    # Céu limpo é avaliado POR HORÁRIO: ao crepúsculo (18:30) o céu é
    # laranja/escuro por projeto, então `b - r` é negativo e a métrica de azul
    # não se aplica. Medir a média de 5 horários juntos dava 0.788 e parecia
    # defeito — era o pôr do sol entrando na conta.
    clear_dayside = [r["blue"] for r in rows
                     if r["weather"] == "clear" and r["hour"] < 17.0]
    if clear_dayside:
        m = sum(clear_dayside) / len(clear_dayside)
        ok = m >= 0.90
        print("  %-15s >=0.90 (dia)      %.3f  %s"
              % ("clear", m, "OK" if ok else "FORA"))
        if not ok:
            fails.append("céu limpo diurno com %.3f de azul" % m)
    for wid, lo, hi in [("partly_cloudy", 0.45, 0.60),
                        ("overcast", 0.00, BLUE_GAP_MAX),
                        ("rain", 0.00, BLUE_GAP_MAX)]:
        vals = [r["blue"] for r in rows if r["weather"] == wid]
        if not vals:
            continue
        mean = sum(vals) / len(vals)
        ok = lo <= mean <= hi
        print("  %-15s %.2f..%.2f          %.3f  %s"
              % (wid, lo, hi, mean, "OK" if ok else "FORA"))
        if not ok:
            fails.append("cobertura de %s = %.3f (esperado %.2f..%.2f)"
                         % (wid, mean, lo, hi))

    # ---- 3) NUVENS TÊM CONTRASTE --------------------------------------
    print("\n=== 3) CONTRASTE das nuvens (nuvem existe = há variação) ===")
    for wid in ["partly_cloudy", "overcast", "rain"]:
        vals = [r["contrast"] for r in rows if r["weather"] == wid]
        if not vals:
            continue
        mean = sum(vals) / len(vals)
        ok = mean >= CLOUD_CONTRAST_MIN
        print("  %-15s desvio=%.4f  %s" % (wid, mean, "OK" if ok else "CHAPADO"))
        if not ok:
            fails.append("%s sem contraste (%.4f)" % (wid, mean))

    # ---- 4) COR DAS NUVENS --------------------------------------------
    print("\n=== 4) COR das nuvens (alvo: lado Sol ~#F2F4F7, base ~#8D9BB0) ===")
    for wid in ["partly_cloudy", "overcast"]:
        px = [r["clouds"] for r in rows if r["weather"] == wid]
        if not px:
            continue
        allpx = np.concatenate(px, axis=0)
        l = luma(allpx.reshape(1, -1, 3)).ravel()
        o = np.argsort(l)
        n = len(l)
        p10 = allpx[o[int(n * 0.10)]]
        p50 = allpx[o[int(n * 0.50)]]
        p90 = allpx[o[int(n * 0.90)]]
        print("  %-15s p10=%s p50=%s p90=%s"
              % (wid, hexs(p10), hexs(p50), hexs(p90)))

    # ---- 5) NEBLINA COERENTE ------------------------------------------
    print("\n=== 5) NEBLINA: saturação do céu (limpo deve ser bem maior) ===")
    for wid in ["clear", "fog"]:
        sats = []
        for r in rows:
            if r["weather"] != wid:
                continue
            a = load(os.path.join(OUT, r["file"]))
            reg = sky_region(a).reshape(-1, 3).mean(axis=0)
            sats.append(float(reg.max() - reg.min()))
        if sats:
            print("  %-15s saturação média=%.3f" % (wid, sum(sats) / len(sats)))
    clear_sat = np.mean([_sat(load(os.path.join(OUT, r["file"])))
                         for r in rows if r["weather"] == "clear"])
    fog_sat = np.mean([_sat(load(os.path.join(OUT, r["file"])))
                       for r in rows if r["weather"] == "fog"])
    if fog_sat > clear_sat * 0.75:
        fails.append("neblina ainda saturada (%.3f vs limpo %.3f)"
                     % (fog_sat, clear_sat))

    # ---- RESUMO -------------------------------------------------------
    print("\n" + "=" * 62)
    if fails:
        print("FALHAS (%d):" % len(fails))
        for f in fails:
            print("  -", f)
        return 1
    print("TODOS OS CRITÉRIOS DE ACEITAÇÃO PASSARAM (%d capturas)" % len(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main())