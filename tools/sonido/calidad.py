"""Medidas de calidad de los ambientes, sin oído (ronda 3).

Mide lo que delata un sonido sintético o cansado sobre la mezcla que arma la
app: se decodifican las capas que de verdad van en el APK (los .m4a), se
programan como lo hace `ReproductorAmbiente` (arranque al azar, cruce de
1.5 s, vaivén de volumen) y se miden 10 minutos.

Las METAS se fijaron antes de tocar ningún sonido y no se movieron después.

Uso:  python calidad.py [carpeta_de_capas] [salida.json]
"""

from __future__ import annotations

import json
import subprocess
import shutil
import sys
from pathlib import Path

import numpy as np
from scipy import signal

from ambientes_v2 import AMBIENTES, mezcla_simulada
from sintetizar import SR, sonoridad

APP = Path(__file__).resolve().parent.parent.parent / "app" / "assets" / "sonido" / "ambientes"
MINUTOS = 10

# --------------------------------------------------------------- metas
# Cada meta es (mínimo, máximo); None = sin límite por ese lado.
METAS_COMUNES = {
    # Variación lenta: desviación del nivel en ventanas de 3 s (dB). Ni plano
    # (cansa) ni bombeando.
    "nivel_lento_db": (0.4, 2.5),
    # Timbre lento: desviación del centroide espectral en ventanas de 3 s,
    # en % de su media.
    "timbre_lento_pct": (3.0, 25.0),
    # Correlación estéreo L/R: ni mono (estrecho) ni opuesto (se cae en mono).
    "correlacion": (0.2, 0.85),
    # Cuánto baja al sumarlo a mono (dB): sin cancelaciones.
    "caida_mono_db": (-3.0, None),
    # Cuánto se pierde por el parlante de un celular (paso alto 400 Hz y
    # paso bajo 10 kHz), en dB.
    "caida_parlante_db": (-12.0, None),
}
METAS_POR_AMBIENTE = {
    # Picos aislados: percentil 99 menos mediana del nivel en ventanas de
    # 50 ms (dB). "golpe": máximo menos mediana. Áspero: energía de 2 a 5 kHz
    # respecto del total (dB). Tono fijo: la línea del espectro que más
    # sobresale sobre la mediana de su tercio de octava (dB).
    "lluvia": {"picos_p99_db": (None, 9.0), "golpe_db": (None, 14.0),
               "aspero_db": (None, -12.0), "tono_fijo_db": (None, 8.0)},
    "mar": {"picos_p99_db": (None, 9.0), "golpe_db": (None, 14.0),
            "aspero_db": (None, -12.0), "tono_fijo_db": (None, 8.0)},
    "marron": {"picos_p99_db": (None, 3.0), "golpe_db": (None, 6.0),
               "aspero_db": (None, -20.0), "tono_fijo_db": (None, 8.0)},
    "noche": {"picos_p99_db": (None, 6.0), "golpe_db": (None, 9.0),
              "aspero_db": (None, -15.0), "tono_fijo_db": (None, 10.0)},
    # Concentración y fondo son música suave: las notas son tonos a
    # propósito; el tope solo evita que una sola nota tape a las demás.
    "concentracion": {"picos_p99_db": (None, 6.0), "golpe_db": (None, 10.0),
                      "aspero_db": (None, -20.0), "tono_fijo_db": (None, 22.0)},
    "fondo": {"picos_p99_db": (None, 6.0), "golpe_db": (None, 10.0),
              "aspero_db": (None, -20.0), "tono_fijo_db": (None, 22.0)},
}


def leer_m4a(ruta: Path) -> np.ndarray:
    ff = shutil.which("ffmpeg")
    crudo = subprocess.run([ff, "-loglevel", "error", "-i", str(ruta), "-f", "f32le",
                            "-ac", "2", "-ar", str(SR), "-"],
                           check=True, capture_output=True).stdout
    return np.frombuffer(crudo, dtype=np.float32).reshape(-1, 2).astype(np.float64)


def _db(x: float) -> float:
    return 10 * np.log10(max(x, 1e-20))


def ventanas(x: np.ndarray, seg: float) -> np.ndarray:
    n = int(seg * SR)
    k = len(x) // n
    return x[: k * n].reshape(k, n, *x.shape[1:])


def medir(m: np.ndarray) -> dict:
    mono = m.mean(axis=1)
    # Nivel y timbre lentos (ventanas de 3 s).
    v3 = ventanas(mono, 3.0)
    niveles = np.array([_db(np.mean(w ** 2)) for w in v3])
    f, P = signal.welch(v3, SR, nperseg=4096, axis=-1)
    cent = (P * f).sum(axis=1) / (P.sum(axis=1) + 1e-30)
    # Picos en ventanas de 50 ms.
    v50 = np.array([_db(np.mean(w ** 2)) for w in ventanas(mono, 0.05)])
    med = np.median(v50)
    # Espectro largo para tonos y aspereza.
    f2, P2 = signal.welch(mono, SR, nperseg=16384)
    total = P2.sum()
    aspero = P2[(f2 >= 2000) & (f2 <= 5000)].sum() / total
    # Hasta 6 kHz: más arriba el AAC de 40-64 kbps corta en seco (7-8 kHz) y
    # el borde del corte parece un tono que no está en el sonido.
    rango = (f2 >= 100) & (f2 <= 6000)
    lo = np.searchsorted(f2, f2 / 2 ** (1 / 6))
    hi = np.searchsorted(f2, f2 * 2 ** (1 / 6), side="right")
    sobresale = [_db(P2[i]) - _db(np.median(P2[lo[i]:hi[i]])) for i in np.where(rango)[0]]
    # Estéreo, mono y parlante de celular.
    l, r = m[:, 0], m[:, 1]
    corr = float(np.corrcoef(l, r)[0, 1])
    est = sonoridad(m)
    mono2 = np.repeat(mono[:, None], 2, axis=1)
    sos = signal.butter(4, [400, 10000], "bandpass", fs=SR, output="sos")
    parl = signal.sosfilt(sos, mono2, axis=0)
    return {
        "lufs": round(est, 1),
        "nivel_lento_db": round(float(np.std(niveles)), 2),
        "timbre_lento_pct": round(float(np.std(cent) / np.mean(cent) * 100), 1),
        "centroide_hz": round(float(np.mean(cent))),
        "picos_p99_db": round(float(np.percentile(v50, 99) - med), 1),
        "golpe_db": round(float(v50.max() - med), 1),
        "aspero_db": round(_db(aspero), 1),
        "tono_fijo_db": round(float(max(sobresale)), 1),
        "tono_fijo_hz": round(float(f2[np.where(rango)[0][int(np.argmax(sobresale))]])),
        "correlacion": round(corr, 2),
        "caida_mono_db": round(sonoridad(mono2) - est, 1),
        "caida_parlante_db": round(sonoridad(parl) - est, 1),
    }


def cumple(clave: str, medidas: dict) -> dict[str, bool]:
    metas = {**METAS_COMUNES, **METAS_POR_AMBIENTE[clave]}
    res = {}
    for k, (lo, hi) in metas.items():
        v = medidas[k]
        res[k] = (lo is None or v >= lo) and (hi is None or v <= hi)
    return res


def mezcla_de(clave: str, carpeta: Path, semilla: int = 7) -> np.ndarray:
    amb = next(a for a in AMBIENTES if a.clave == clave)
    capas = {cp.clave: leer_m4a(carpeta / f"{clave}_{cp.clave}.m4a") for cp in amb.capas}
    return mezcla_simulada(capas, MINUTOS * 60.0, np.random.default_rng(semilla))


def main() -> int:
    carpeta = Path(sys.argv[1]) if len(sys.argv) > 1 else APP
    salida = Path(sys.argv[2]) if len(sys.argv) > 2 else None
    todo = {}
    for amb in AMBIENTES:
        m = medir(mezcla_de(amb.clave, carpeta))
        ok = cumple(amb.clave, m)
        todo[amb.clave] = {"medidas": m, "falla": [k for k, v in ok.items() if not v]}
        print(amb.clave, json.dumps(m), "FALLA:", todo[amb.clave]["falla"])
    if salida:
        salida.write_text(json.dumps(todo, indent=2, ensure_ascii=False), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
