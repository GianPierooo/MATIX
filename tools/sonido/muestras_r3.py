"""Ronda 3: muestras para decidir (no van en la app).

- Despertar: la frase de 8 s de la alarma con una subida gradual de 60 s,
  como la haría el reproductor de la alarma (el archivo va parejo).
- Avisos: 3 candidatos de sonido propio para las notificaciones, claramente
  distintos de "guardado" y con volumen para oírse en el bolsillo.

Salida: salida/r3/*.ogg y salida/r3/muestras.json
"""

from __future__ import annotations

import json
import math
import sys
import wave

import numpy as np
from scipy import signal

from sintetizar import (CALIDO, CRISTAL, NOTA, SALIDA, SR, a_ogg, ajustar,
                        con_sala, despertar, guardar_wav, mezclar, nota,
                        paso_alto, paso_bajo, pico_real, respuesta_sala,
                        sonoridad)

R3 = SALIDA / "r3"
ASSETS = SALIDA.parent.parent.parent / "app" / "assets" / "sonido"

SUBIDA_S = 60.0
DESDE_DB = -30.0


def ganancia_despertar(t: np.ndarray) -> np.ndarray:
    """De -30 dB a 0 dB en 60 s, recta en dB (el oído la siente pareja)."""
    x = np.clip(t / SUBIDA_S, 0, 1)
    return 10 ** ((DESDE_DB * (1 - x)) / 20)


def muestra_despertar(seg: float = 90.0) -> tuple[np.ndarray, list]:
    frase = ajustar(despertar(8.0), -20.0)
    vueltas = int(math.ceil(seg / 8.0))
    x = np.concatenate([frase] * vueltas)[: int(seg * SR)]
    t = np.arange(len(x)) / SR
    x = x * ganancia_despertar(t)[:, None]
    curva = []
    for s in range(0, int(seg), 10):
        tramo = x[int(s * SR): int((s + 8) * SR)]
        curva.append({"s": s, "lufs": round(sonoridad(tramo), 1)})
    return x, curva


def aviso(clave: str) -> np.ndarray:
    rng = np.random.default_rng({"campanita": 1, "tatan": 2, "pasos": 3}[clave])
    N = NOTA
    if clave == "campanita":
        # Dos golpes de campana, quinta hacia arriba, cola larga.
        x = mezclar([
            (0.00, nota(CRISTAL, N["D6"], 1.2, 0.8, rng, decay=CRISTAL.decaimiento * 1.4)),
            (0.18, nota(CRISTAL, N["A6"], 1.3, 0.9, rng, decay=CRISTAL.decaimiento * 1.5)),
        ])
        sala = 0.25
    elif clave == "tatan":
        # "Ta-tán" de madera: una nota corta y un acorde que baja una cuarta.
        x = mezclar([
            (0.00, nota(CALIDO, N["E6"], 0.25, 0.7, rng, decay=CALIDO.decaimiento * 0.5)),
            (0.16, nota(CALIDO, N["B5"], 0.9, 0.9, rng, decay=CALIDO.decaimiento * 1.2)),
            (0.16, nota(CALIDO, N["E6"], 0.9, 0.5, rng, decay=CALIDO.decaimiento * 1.1)),
        ])
        sala = 0.2
    else:
        # Tres pasos que suben y quedan sonando.
        x = mezclar([
            (0.00, nota(CALIDO, N["F#5"], 0.3, 0.6, rng, decay=CALIDO.decaimiento * 0.6)),
            (0.10, nota(CALIDO, N["A5"], 0.3, 0.7, rng, decay=CALIDO.decaimiento * 0.6)),
            (0.20, nota(CRISTAL, N["D6"], 1.0, 0.9, rng, decay=CRISTAL.decaimiento * 1.1)),
            (0.20, nota(CRISTAL, N["A6"], 1.0, 0.35, rng, decay=CRISTAL.decaimiento * 1.0)),
        ])
        sala = 0.2
    y = con_sala(x, respuesta_sala(0.8, rng, 0.4), sala)
    y = paso_bajo(paso_alto(y, 300, 4), 9000, 2)
    y = y[: int(1.5 * SR)]
    n = int(0.05 * SR)
    y[-n:] *= np.linspace(1, 0, n)
    y = ajustar(y, -16.0)
    p = pico_real(y)
    if p > -1.0:
        y *= 10 ** ((-1.0 - p) / 20)
    return y


def leer_mono(ruta) -> np.ndarray:
    with wave.open(str(ruta)) as w:
        sr = w.getframerate()
        c = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0
    x = x.reshape(-1, c).mean(axis=1)
    if sr != SR:
        g = math.gcd(sr, SR)
        x = signal.resample_poly(x, SR // g, sr // g)
    return x


def en_bolsillo(x: np.ndarray) -> np.ndarray:
    """Tela encima (agudos -6 dB desde 2 kHz) y parlante de celular (nada
    bajo 400 Hz)."""
    agudo = paso_alto(x, 2000, 2)
    y = x - 0.5 * agudo
    return paso_alto(y, 400, 4)


def ataques(x: np.ndarray) -> int:
    env = paso_bajo(np.abs(x), 30, 2)
    d = np.diff(env)
    picos, _ = signal.find_peaks(d, height=d.max() * 0.25, distance=int(0.06 * SR))
    return len(picos)


def describir(x: np.ndarray) -> dict:
    env = np.abs(signal.hilbert(x))
    sobre = np.where(env > env.max() * 10 ** (-30 / 20))[0]
    f, P = signal.welch(x, SR, nperseg=2048)
    return {
        "lufs": round(sonoridad(np.stack([x, x], 1)), 1),
        "pico_dbtp": round(pico_real(x), 1),
        "dura_ms": int((sobre[-1] - sobre[0]) / SR * 1000) if len(sobre) else 0,
        "ataques": ataques(x),
        "centroide_hz": round(float((P * f).sum() / P.sum())),
        "en_bolsillo_lufs": round(sonoridad(np.stack([en_bolsillo(x)] * 2, 1)), 1),
    }


def main() -> int:
    R3.mkdir(parents=True, exist_ok=True)
    out: dict = {}
    x, curva = muestra_despertar()
    guardar_wav(R3 / "despertar_subida.wav", x)
    a_ogg(R3 / "despertar_subida.wav", R3 / "despertar_subida.ogg", 4)
    out["despertar"] = {"subida_s": SUBIDA_S, "desde_db": DESDE_DB, "curva": curva}
    out["avisos"] = {}
    for clave in ("campanita", "tatan", "pasos"):
        y = aviso(clave)
        guardar_wav(R3 / f"aviso_{clave}.wav", y)
        a_ogg(R3 / f"aviso_{clave}.wav", R3 / f"aviso_{clave}.ogg", 5)
        out["avisos"][clave] = describir(y)
    out["avisos"]["guardado (comparar)"] = describir(leer_mono(ASSETS / "calido" / "guardado_1.wav"))
    (R3 / "muestras.json").write_text(json.dumps(out, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(out, indent=1, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
