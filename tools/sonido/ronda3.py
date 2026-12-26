"""Ronda 3: pulido de los ambientes según las medidas de `calidad.py`.

Parte de las capas que deja `ambientes_v2.py` (salida/ambientes_v2/*.wav) y
corrige solo lo que no llegó a la meta: ecualización (menos aspereza de 2 a
5 kHz), compresión lenta (menos golpes y vaivén de nivel), ancho estéreo y el
nivel de cada capa. Después vuelve a nivelar el ambiente igual que la v2
(sonoridad meta y pico de -3 dBTP) y exporta los .m4a de la app.

Uso:
  python ronda3.py medir      mezcla de 3 min en memoria, rápido, para iterar
  python ronda3.py exportar   escribe app/assets/sonido/ambientes/*.m4a
"""

from __future__ import annotations

import json
import sys
from multiprocessing import Pool

import numpy as np
from scipy import signal

import ambientes_v2
from ambientes_v2 import AMBIENTES, APP, OUT, curva_lenta, m4a, mezcla_simulada
from calidad import cumple, medir
import wave

from sintetizar import SALIDA, SR, guardar_wav, pico_real, sonoridad

DESTINO = SALIDA / "ambientes_v3"


# ---------------------------------------------------------------- herramientas

def leer_wav(ruta) -> np.ndarray:
    with wave.open(str(ruta)) as w:
        c = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0
    return x.reshape(-1, c)

def repisa_aguda(x: np.ndarray, hz: float, db: float) -> np.ndarray:
    """Baja (db < 0) todo lo que está por encima de `hz`, en suave."""
    alto = signal.sosfiltfilt(signal.butter(2, hz, "highpass", fs=SR, output="sos"), x, axis=0)
    return x + (10 ** (db / 20) - 1) * alto


def repisa_grave(x: np.ndarray, hz: float, db: float) -> np.ndarray:
    bajo = signal.sosfiltfilt(signal.butter(2, hz, "lowpass", fs=SR, output="sos"), x, axis=0)
    return x + (10 ** (db / 20) - 1) * bajo


def paso_alto(x: np.ndarray, hz: float) -> np.ndarray:
    return signal.sosfiltfilt(signal.butter(2, hz, "highpass", fs=SR, output="sos"), x, axis=0)


def ancho(x: np.ndarray, factor: float) -> np.ndarray:
    """Ancho estéreo: <1 estrecha (más correlación), >1 abre."""
    m = (x[:, 0] + x[:, 1]) / 2
    s = (x[:, 0] - x[:, 1]) / 2 * factor
    return np.stack([m + s, m - s], axis=1)


def comprimir(x: np.ndarray, ventana: float, sobre_db: float, razon: float) -> np.ndarray:
    """Compresión suave y CIRCULAR (la capa es un bucle): por encima de la
    mediana + `sobre_db`, el nivel sube 1/`razon`. La envolvente se mide en
    ventanas de `ventana` segundos, sin mirar adelante ni atrás del bucle."""
    n = len(x)
    e = np.mean(x ** 2, axis=1)
    k = max(1, int(ventana * SR))
    doble = np.concatenate([e[-k:], e, e[:k]])
    c = np.concatenate([[0.0], np.cumsum(doble)])
    env = (c[2 * k + 1:] - c[:-(2 * k + 1)]) / (2 * k + 1)
    env = env[:n]
    db = 10 * np.log10(env + 1e-20)
    umbral = np.median(db) + sobre_db
    exceso = np.maximum(0, db - umbral)
    g = 10 ** (-(exceso * (1 - 1 / razon)) / 20)
    return x * g[:, None]


# ---------------------------------------------------------------- recetas
# Por ambiente y capa: lista de pasos y el nivel relativo extra (dB).

def receta(amb: str, capa: str, x: np.ndarray) -> np.ndarray:
    if amb == "lluvia":
        x = repisa_aguda(x, 1800, -14)
        x = ancho(x, 0.7)
        if capa == "gotas":
            x = comprimir(x, 0.03, 6, 3)
    elif amb == "mar":
        x = repisa_aguda(x, 1800, -12)
        if capa == "olas":
            # El brillo de la rompiente sube y baja menos (compresión solo
            # por encima de 700 Hz).
            agudo = paso_alto(x, 700)
            x = (x - agudo) + comprimir(agudo, 0.2, -1, 8)
            x = comprimir(x, 0.5, 1, 3)
            x = comprimir(x, 0.05, 3, 3)
        if capa == "resaca":
            x = comprimir(x, 0.05, 3, 3)
    elif amb == "marron":
        x = paso_alto(x, 60)
        x = repisa_grave(x, 110, -5)
        x = ancho(x, 0.55)
        # Se mueve despacio, como un ventilador de verdad: nivel y brillo.
        rng = np.random.default_rng(31 if capa == "base" else 37)
        n = len(x)
        x = x * (10 ** (1.5 * curva_lenta(n, 9.0, rng) / 20))[:, None]
        x = x + 0.35 * curva_lenta(n, 13.0, rng)[:, None] * paso_alto(x, 250)
    elif amb == "noche":
        x = comprimir(x, 0.01, 3, 4)
        if capa == "grillos":
            x = repisa_aguda(x, 3000, -6)
        if capa == "coro":
            x = repisa_aguda(x, 2500, -14)
        if capa == "viento":
            x = ancho(x, 0.6)
    elif amb == "concentracion":
        x = ancho(x, 1.6)
        x = comprimir(x, 1.0, 1, 4.5)
        x = comprimir(x, 0.05, 3, 2)
    elif amb == "fondo":
        x = ancho(x, 0.7)
    return x


NIVEL_EXTRA = {
    ("noche", "grillos"): -29.0,
    ("noche", "coro"): -16.0,
    ("noche", "viento"): 5.0,
    ("lluvia", "fondo"): 4.0,
    ("mar", "resaca"): -3.0,
    ("mar", "fondo"): 4.0,
}

LUFS = {a.clave: a.lufs for a in AMBIENTES}
NUEVAS = {("noche", "grillos"), ("noche", "coro")}


def _escala_v2(amb) -> float:
    """La ganancia común que la v2 le dio al ambiente: se deduce de una capa
    que no cambia (la primera que no se vuelve a sintetizar)."""
    for cp in amb.capas:
        if (amb.clave, cp.clave) not in NUEVAS:
            x = leer_wav(OUT / f"{amb.clave}_{cp.clave}.wav")
            y = cp.render(cp.seg)
            y = y / (np.sqrt(np.mean(y ** 2)) + 1e-12) * 10 ** (cp.nivel_db / 20) * 0.05
            return float(np.sqrt(np.mean(x ** 2)) / np.sqrt(np.mean(y ** 2)))
    return 1.0


def pulir(amb) -> dict[str, np.ndarray]:
    capas = {}
    for cp in amb.capas:
        if (amb.clave, cp.clave) in NUEVAS:
            # Se vuelve a sintetizar (con el cambio de la ronda 3) y se deja al
            # mismo nivel relativo que en la v2.
            ambientes_v2.DERIVA_GRILLO = 0.06
            x = cp.render(cp.seg)
            x = x / (np.sqrt(np.mean(x ** 2)) + 1e-12) * 10 ** (cp.nivel_db / 20) * 0.05
            x *= _escala_v2(amb)
        else:
            x = leer_wav(OUT / f"{amb.clave}_{cp.clave}.wav")
        x = receta(amb.clave, cp.clave, x)
        x *= 10 ** (NIVEL_EXTRA.get((amb.clave, cp.clave), 0.0) / 20)
        capas[cp.clave] = x
    mezcla = mezcla_simulada(capas, 60.0, np.random.default_rng(42), vaiven=False)
    g = 10 ** ((amb.lufs - sonoridad(mezcla)) / 20)
    pico = pico_real(mezcla * g)
    if pico > -3.0:
        g *= 10 ** ((-3.0 - pico) / 20)
    return {k: v * g for k, v in capas.items()}


def _medir(clave: str) -> tuple[str, dict]:
    amb = next(a for a in AMBIENTES if a.clave == clave)
    capas = pulir(amb)
    m = medir(mezcla_simulada(capas, 180.0, np.random.default_rng(7)))
    return clave, {"medidas": m, "falla": [k for k, v in cumple(clave, m).items() if not v]}


def _exportar(clave: str) -> tuple[str, float]:
    amb = next(a for a in AMBIENTES if a.clave == clave)
    capas = pulir(amb)
    DESTINO.mkdir(parents=True, exist_ok=True)
    kb = 0.0
    for cp in amb.capas:
        wav = DESTINO / f"{clave}_{cp.clave}.wav"
        guardar_wav(wav, capas[cp.clave])
        dst = APP / f"{clave}_{cp.clave}.m4a"
        m4a(wav, dst, cp.kbps)
        kb += dst.stat().st_size / 1024
    return clave, kb


# Lo mismo que `CapaAmbiente.dormirDb` en app/lib/core/sonido/ambientes.dart.
PARA_DORMIR = {
    "lluvia": {"cortina": -10, "gotas": -14, "fondo": -4},
    "mar": {"olas": -8, "resaca": -14, "fondo": -4},
    "marron": {"base": -8, "hondo": -3},
    "noche": {"grillos": -14, "coro": -12, "viento": -5},
    "concentracion": {"a": -6, "b": -9, "c": -12},
    "fondo": {"pad": -5, "voces": -10, "aire": -14},
}


def curva_dormir(minuto: float) -> float:
    x = min(max(minuto / 30.0, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def _dormir(clave: str) -> tuple[str, list]:
    """Sonoridad y centroide cada 5 minutos de la versión para dormir."""
    amb = next(a for a in AMBIENTES if a.clave == clave)
    capas = {cp.clave: leer_wav(DESTINO / f"{clave}_{cp.clave}.wav") for cp in amb.capas}
    filas = []
    for minuto in range(0, 31, 5):
        k = curva_dormir(minuto)
        g = {c: x * 10 ** (PARA_DORMIR[clave][c] * k / 20) for c, x in capas.items()}
        m = mezcla_simulada(g, 30.0, np.random.default_rng(minuto), vaiven=False)
        mono = m.mean(axis=1)
        f, P = signal.welch(mono, SR, nperseg=4096)
        filas.append({"min": minuto, "lufs": round(sonoridad(m), 1),
                      "centroide_hz": round(float((P * f).sum() / P.sum()))})
    return clave, filas


def main() -> int:
    modo = sys.argv[1] if len(sys.argv) > 1 else "medir"
    claves = sys.argv[2:] or [a.clave for a in AMBIENTES]
    with Pool(len(claves)) as p:
        if modo == "dormir":
            todo = dict(p.map(_dormir, claves))
            (SALIDA / "dormir_curva.json").write_text(json.dumps(todo, indent=2), encoding="utf-8")
            for clave, filas in todo.items():
                print(clave, " ".join(f"{r['min']}m:{r['lufs']}/{r['centroide_hz']}" for r in filas))
        elif modo == "medir":
            for clave, r in p.map(_medir, claves):
                print(clave, json.dumps(r["medidas"]), "FALLA:", r["falla"])
        else:
            total = 0.0
            for clave, kb in p.map(_exportar, claves):
                print(clave, round(kb, 1), "KB")
                total += kb
            print("total", round(total, 1), "KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
