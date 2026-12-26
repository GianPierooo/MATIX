"""Ambientes v2 de Matix: capas que no coinciden y sonido más natural.

Por qué v2 (docs/Sonidos.md, "Ambientes v2"):
- v1 era un archivo de 30 s por ambiente: en una noche se repite cientos de
  veces igual.
- v2 hace cada ambiente con 1 a 3 CAPAS de largos distintos (17 a 47 s). La
  app arranca cada vuelta de cada capa en un punto al azar, la funde con la
  anterior y mueve el volumen de cada capa despacio. Así la mezcla nunca
  vuelve a ser la misma. Cuánto tarda en repetirse se MIDE abajo, simulando
  el mismo programador que usa la app (`simular_repeticion`).
- La lluvia se arma con miles de impactos chicos, no con ruido filtrado. Las
  gotas son burbujas que suben de tono (el modelo de Minnaert) y golpes en
  hojas. El mar se arma con olas sueltas de largo distinto. La noche, con
  grillos de verdad (pulsos con su propio ritmo, cerca y lejos).
- Cada capa es un ciclo: lo que se pasa del final entra por el principio, así
  que cualquier punto sirve para empezar.

Síntesis propia, sin bancos ni IA. Salida:
- app/assets/sonido/ambientes/<ambiente>_<capa>.m4a
- salida/ambientes_v2/*.wav
- salida/ambientes_v2.json con las medidas.
"""

from __future__ import annotations

import json
import math
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy import signal

from sintetizar import (SALIDA, SR, ajustar, bucle, guardar_wav, pad,
                        paso_alto, paso_bajo, pasa_banda, pico_real,
                        respuesta_sala, ruido_rosa, sonoridad)

APP = Path(__file__).resolve().parent.parent.parent / "app" / "assets" / "sonido" / "ambientes"
OUT = SALIDA / "ambientes_v2"

# Lo que la app usa para empalmar (ambientes.dart): cruce y tramo mínimo.
CRUCE_APP = 1.5
TRAMO_MIN = 8.0


# ---------------------------------------------------------------- ayudas

def estereo(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    return np.stack([a, b], axis=1)


def poner(buf: np.ndarray, ev: np.ndarray, i: int, pan: float = 0.5,
          v: float = 1.0) -> None:
    """Suma `ev` (mono) en `buf` estéreo desde `i`, dando la vuelta al final
    (la capa es un ciclo). Paneo de potencia constante."""
    n = len(buf)
    g = (v * math.cos(pan * math.pi / 2), v * math.sin(pan * math.pi / 2))
    idx = (i + np.arange(len(ev))) % n
    np.add.at(buf[:, 0], idx, g[0] * ev)
    np.add.at(buf[:, 1], idx, g[1] * ev)


def ruido_marron(n: int, rng: np.random.Generator) -> np.ndarray:
    x = np.cumsum(rng.standard_normal(n))
    x = paso_alto(x, 20, 2)
    return x / np.std(x)


def curva_lenta(n: int, cada: float, rng: np.random.Generator) -> np.ndarray:
    """Curva cíclica lenta entre -1 y 1 (puntos cada `cada` s, interpolada
    con coseno y cerrada sobre sí misma)."""
    pts = max(3, int(round(n / SR / cada)))
    ys = rng.uniform(-1, 1, pts)
    pos = np.arange(n) / n * pts
    i0 = np.floor(pos).astype(int) % pts
    i1 = (i0 + 1) % pts
    f = pos - np.floor(pos)
    f = (1 - np.cos(f * math.pi)) / 2
    return ys[i0] * (1 - f) + ys[i1] * f


def filtro_ciclico(x: np.ndarray, sos: np.ndarray) -> np.ndarray:
    """Filtra un ciclo sin escalón: se filtra dos vueltas y se queda con la
    segunda (el estado del filtro ya está asentado en la unión)."""
    doble = np.concatenate([x, x], axis=0)
    y = signal.sosfilt(sos, doble, axis=0)
    return y[len(x):]


def banda(x, lo, hi, orden=2):
    return filtro_ciclico(x, signal.butter(orden, [lo, hi], "bandpass", fs=SR, output="sos"))


def bajo(x, hz, orden=2):
    return filtro_ciclico(x, signal.butter(orden, hz, "lowpass", fs=SR, output="sos"))


def alto(x, hz, orden=2):
    return filtro_ciclico(x, signal.butter(orden, hz, "highpass", fs=SR, output="sos"))


def sala_ciclica(x: np.ndarray, seg: float, oscura: float, mezcla: float,
                 rng: np.random.Generator) -> np.ndarray:
    """Reverberación circular (la cola que se pasa del final entra por el
    principio)."""
    ir = respuesta_sala(seg, rng, oscura)
    n = len(x)
    H = np.fft.rfft(ir, n)
    out = np.empty_like(x)
    for c in range(x.shape[1]):
        out[:, c] = x[:, c] + mezcla * np.fft.irfft(np.fft.rfft(x[:, c]) * H, n)
    return out


# ---------------------------------------------------------------- lluvia

def lluvia_cortina(seg: float) -> np.ndarray:
    """Miles de impactos chicos por segundo: el siseo de la lluvia con grano,
    no un ruido plano."""
    rng = np.random.default_rng(101)
    n = int(seg * SR)
    canales = []
    for _ in range(2):
        imp = np.zeros(n)
        k = int(seg * 2600)
        pos = rng.integers(0, n, k)
        amp = rng.exponential(1.0, k) ** 1.6 * rng.choice([-1, 1], k)
        np.add.at(imp, pos, amp)
        nucleo = rng.standard_normal(int(0.0025 * SR)) * np.exp(
            -np.arange(int(0.0025 * SR)) / (0.0006 * SR))
        x = np.real(np.fft.ifft(np.fft.fft(imp) * np.fft.fft(nucleo, n)))
        canales.append(x / np.std(x))
    y = estereo(*canales)
    y = banda(y, 700, 9500)
    # Densidad que respira despacio, distinta en cada lado.
    y *= 1 + 0.15 * np.stack([curva_lenta(n, 3.0, rng), curva_lenta(n, 3.4, rng)], 1)
    return y


def gota(rng: np.random.Generator) -> tuple[np.ndarray, float]:
    """Una gota: burbuja que sube de tono (Minnaert) o golpe en una hoja."""
    if rng.random() < 0.6:
        f0 = rng.uniform(1400, 3800)
        tau = rng.uniform(0.004, 0.012)
        dur = tau * 6
        tt = np.arange(int(dur * SR)) / SR
        f = f0 * (1 + rng.uniform(0.5, 1.6) * tt / dur)
        ev = np.sin(2 * math.pi * np.cumsum(f) / SR) * np.exp(-tt / tau)
        ev[: int(0.0007 * SR)] *= np.linspace(0, 1, int(0.0007 * SR))
        return ev, rng.uniform(0.25, 1.0)
    dur = rng.uniform(0.006, 0.02)
    tt = np.arange(int(dur * SR)) / SR
    ev = rng.standard_normal(len(tt)) * np.exp(-tt / (dur / 5))
    ev = signal.sosfilt(signal.butter(2, [rng.uniform(900, 2000), rng.uniform(3000, 6500)],
                                      "bandpass", fs=SR, output="sos"), ev)
    return ev / (np.max(np.abs(ev)) + 1e-9), rng.uniform(0.15, 0.6)


def lluvia_gotas(seg: float) -> np.ndarray:
    rng = np.random.default_rng(202)
    n = int(seg * SR)
    y = np.zeros((n, 2))
    t = 0.0
    while t < seg:
        t += rng.exponential(1 / 7.0)
        ev, v = gota(rng)
        lejos = rng.random()
        if lejos > 0.6:  # las de lejos, más suaves y oscuras
            ev = signal.sosfilt(signal.butter(1, 2500, "lowpass", fs=SR, output="sos"), ev)
            v *= 0.45
        poner(y, ev, int(t * SR) % n, rng.uniform(0.1, 0.9), v)
    return sala_ciclica(y, 0.5, 0.3, 0.25, rng)


def lluvia_fondo(seg: float) -> np.ndarray:
    """Lo lejano: techo, canaleta y ciudad, grave y suave, que sube y baja."""
    rng = np.random.default_rng(303)
    n = int(seg * SR)
    y = estereo(ruido_marron(n, rng), ruido_marron(n, rng))
    y = banda(y, 60, 380)
    rosa = banda(estereo(ruido_rosa(n, rng), ruido_rosa(n, rng)), 300, 1400)
    y = y + 0.35 * rosa
    y *= (1 + 0.3 * curva_lenta(n, 9.0, rng))[:, None]
    return y


# ---------------------------------------------------------------- mar

def ola(rng: np.random.Generator) -> tuple[np.ndarray, float]:
    """Una ola entera: llega, rompe y se lava en la arena."""
    D = rng.uniform(7.0, 12.0)
    n = int(D * SR)
    tt = np.arange(n) / SR
    subida = rng.uniform(0.28, 0.4) * D
    env = np.where(tt < subida, np.sin(np.clip(tt / subida, 0, 1) * math.pi / 2) ** 2.2,
                   np.exp(-(tt - subida) / (D * rng.uniform(0.16, 0.24))))
    base = rng.standard_normal(n)
    # El filtro se abre cuando rompe (por bloques de 20 ms).
    out = np.zeros(n)
    bloque = int(0.02 * SR)
    zi = None
    for i in range(0, n, bloque):
        corte = 250 + 3600 * env[i] ** 1.4
        sos = signal.butter(2, corte, "lowpass", fs=SR, output="sos")
        if zi is None:
            zi = signal.sosfilt_zi(sos) * 0
        y, zi = signal.sosfilt(sos, base[i:i + bloque], zi=zi)
        out[i:i + bloque] = y
    cuerpo = out * env
    # Espuma: siseo que llega después de la rompiente y se apaga lento.
    retraso = int(0.6 * SR)
    env_e = np.concatenate([np.zeros(retraso), env[:-retraso]]) ** 2
    espuma = signal.sosfilt(signal.butter(2, [2500, 9000], "bandpass", fs=SR, output="sos"),
                            rng.standard_normal(n)) * env_e
    ev = cuerpo / (np.std(cuerpo) + 1e-9) + 0.4 * espuma / (np.std(espuma) + 1e-9)
    return ev, D


def mar_olas(seg: float) -> np.ndarray:
    rng = np.random.default_rng(404)
    n = int(seg * SR)
    y = np.zeros((n, 2))
    t = rng.uniform(0, 2)
    while t < seg:
        ev, D = ola(rng)
        pan = rng.uniform(0.25, 0.75)
        # Cada ola entra un poco desde un lado y se abre: dos copias
        # levemente desfasadas.
        poner(y, ev, int(t * SR) % n, pan, rng.uniform(0.6, 1.0))
        t += D * rng.uniform(0.55, 0.85)
    return paso_alto(y, 70, 2)


def mar_resaca(seg: float) -> np.ndarray:
    """El burbujeo de la arena mojada, muy fino, siempre presente."""
    rng = np.random.default_rng(505)
    n = int(seg * SR)
    canales = []
    for _ in range(2):
        imp = np.zeros(n)
        k = int(seg * 900)
        np.add.at(imp, rng.integers(0, n, k), rng.exponential(1, k) ** 2)
        canales.append(imp)
    y = banda(estereo(*canales), 2000, 8000)
    y /= np.std(y)
    y *= (0.6 + 0.4 * curva_lenta(n, 6.0, rng))[:, None]
    return y


def mar_fondo(seg: float) -> np.ndarray:
    """El mar abierto de fondo: un rumor grave que crece y baja."""
    rng = np.random.default_rng(606)
    n = int(seg * SR)
    y = banda(estereo(ruido_marron(n, rng), ruido_marron(n, rng)), 50, 600)
    y *= (1 + 0.35 * curva_lenta(n, 7.0, rng))[:, None]
    return y


# ---------------------------------------------------------------- marrón

def marron(seg: float) -> np.ndarray:
    """Ruido marrón tipo ventilador: grave, parejo, con un aire leve."""
    rng = np.random.default_rng(707)
    n = int(seg * SR)
    y = estereo(ruido_marron(n, rng), ruido_marron(n, rng))
    y = bajo(alto(y, 30), 1100)
    aire = banda(estereo(ruido_rosa(n, rng), ruido_rosa(n, rng)), 900, 3200)
    y = y + 0.05 * aire
    y *= (1 + 0.04 * curva_lenta(n, 5.0, rng))[:, None]
    return y


# ---------------------------------------------------------------- noche

# Ronda 3 la pone en 0.03: cada canto se corre hasta un 3 % de tono, para que
# ningún grillo quede como un pito fijo. En 0 suena igual que la v2.
DERIVA_GRILLO = 0.0


def grillo(rng: np.random.Generator, seg: float, n: int, y: np.ndarray,
           v: float, pan: float, lejos: bool) -> None:
    f0 = rng.uniform(3900, 4900)
    f = f0
    pulsos = int(rng.integers(2, 5))
    ancho = rng.uniform(0.012, 0.02)
    separa = ancho * rng.uniform(1.6, 2.2)
    periodo = rng.uniform(0.38, 0.85)
    m = int(ancho * SR)
    tt = np.arange(m) / SR
    pulso = np.sin(2 * math.pi * f * tt) * np.sin(np.pi * tt / ancho) ** 2
    pulso += 0.25 * np.sin(4 * math.pi * f * tt) * np.sin(np.pi * tt / ancho) ** 4
    if lejos:
        pulso = signal.sosfilt(signal.butter(1, 3000, "lowpass", fs=SR, output="sos"), pulso)
    t = rng.uniform(0, periodo)
    canta = True
    while t < seg:
        if rng.random() < 0.02:  # a veces se calla un rato
            canta = not canta
        if canta:
            if DERIVA_GRILLO:
                f = f0 * (1 + DERIVA_GRILLO * rng.uniform(-1, 1))
                pulso = np.sin(2 * math.pi * f * tt) * np.sin(np.pi * tt / ancho) ** 2
                pulso += 0.25 * np.sin(4 * math.pi * f * tt) * np.sin(np.pi * tt / ancho) ** 4
                if lejos:
                    pulso = signal.sosfilt(signal.butter(1, 3000, "lowpass", fs=SR,
                                                         output="sos"), pulso)
            for k in range(pulsos):
                poner(y, pulso * rng.uniform(0.85, 1.0), int((t + k * separa) * SR) % n, pan, v)
        t += periodo * rng.uniform(0.95, 1.05)


def noche_grillos(seg: float) -> np.ndarray:
    rng = np.random.default_rng(808)
    n = int(seg * SR)
    y = np.zeros((n, 2))
    for pan, v in ((0.2, 0.5), (0.75, 0.4), (0.5, 0.22)):
        grillo(rng, seg, n, y, v, pan, False)
    return sala_ciclica(y, 0.9, 0.35, 0.35, rng)


def noche_coro(seg: float) -> np.ndarray:
    """El coro lejano: muchos grillos a distancia, casi una textura."""
    rng = np.random.default_rng(909)
    n = int(seg * SR)
    y = np.zeros((n, 2))
    for _ in range(18):
        grillo(rng, seg, n, y, rng.uniform(0.03, 0.08), rng.uniform(0, 1), True)
    return sala_ciclica(y, 1.6, 0.45, 0.6, rng)


def noche_viento(seg: float) -> np.ndarray:
    """Brisa suave entre árboles: banda que se mueve despacio."""
    rng = np.random.default_rng(1010)
    n = int(seg * SR)
    base = estereo(ruido_rosa(n, rng), ruido_rosa(n, rng))
    lento = curva_lenta(n, 6.0, rng)
    out = np.zeros_like(base)
    bloque = int(0.02 * SR)
    for c in range(2):
        zi = None
        doble = np.concatenate([base[:, c], base[:, c]])
        res = np.zeros(2 * n)
        for i in range(0, 2 * n, bloque):
            centro = 420 + 260 * lento[(i % n)]
            sos = signal.butter(2, [centro * 0.7, centro * 1.45], "bandpass", fs=SR, output="sos")
            if zi is None:
                zi = np.zeros((sos.shape[0], 2))
            r, zi = signal.sosfilt(sos, doble[i:i + bloque], zi=zi)
            res[i:i + bloque] = r
        out[:, c] = res[n:]
    out *= (0.55 + 0.45 * (curva_lenta(n, 8.0, rng) + 1) / 2)[:, None]
    return out


# ---------------------------------------------------------------- concentración

NOTAS = {"D3": 146.83, "A3": 220.0, "D4": 293.66, "E4": 329.63, "F#4": 369.99,
         "A4": 440.0, "B4": 493.88, "D5": 587.33, "E5": 659.26}


def nota_calida(hz: float, dur: float, rng: np.random.Generator) -> np.ndarray:
    """Nota de madera suave (familia Cálido): ataque lento, cola larga."""
    n = int(dur * SR)
    tt = np.arange(n) / SR
    env = (1 - np.exp(-tt / 0.06)) * np.exp(-tt / (dur * 0.32))
    x = np.zeros(n)
    for k, a in ((1, 1.0), (2, 0.18), (3, 0.06)):
        x += a * np.sin(2 * math.pi * hz * k * tt * 2 ** (rng.uniform(-3, 3) / 1200))
    return x * env


def concentracion(seg: float, notas: list[tuple[str, float]], semilla: int,
                  zumbido: str | None = None) -> np.ndarray:
    """Una capa de pocas notas (estilo de bucles que se desfasan): cada capa
    tiene su largo y juntas no vuelven a coincidir en horas."""
    rng = np.random.default_rng(semilla)
    n = int(seg * SR)
    y = np.zeros((n, 2))
    for nombre, t0 in notas:
        ev = nota_calida(NOTAS[nombre], 7.0, rng)
        poner(y, ev, int(t0 * SR) % n, rng.uniform(0.3, 0.7), 1.0)
    if zumbido:
        tt = np.arange(n) / SR
        hz = NOTAS[zumbido] / 2
        # Ciclos enteros en el largo de la capa: cierra sin escalón.
        hz = round(hz * seg) / seg
        z = 0.05 * np.sin(2 * math.pi * hz * tt) * (1 + 0.3 * curva_lenta(n, 6.0, rng))
        y += z[:, None]
    y = bajo(y, 2400)
    return sala_ciclica(y, 3.2, 0.5, 0.55, rng)


# ---------------------------------------------------------------- fondo suave

def fondo_pad(seg: float) -> np.ndarray:
    return bucle(pad, seg, 3.0)


def fondo_voces(seg: float) -> np.ndarray:
    """Voces altas que crecen y se apagan muy lento, en la pentatónica de
    Re: calzan sobre cualquier acorde del pad."""
    rng = np.random.default_rng(1212)
    n = int(seg * SR)
    y = np.zeros((n, 2))
    tt = np.arange(int(9.0 * SR)) / SR
    for nombre, t0 in (("A4", 2.0), ("F#4", 15.0), ("D5", 27.0), ("E5", 34.0)):
        hz = NOTAS[nombre]
        env = np.sin(np.pi * tt / 9.0) ** 2
        ev = env * (np.sin(2 * math.pi * hz * tt) + 0.12 * np.sin(4 * math.pi * hz * tt))
        poner(y, ev, int(t0 * SR) % n, rng.uniform(0.25, 0.75), 1.0)
    return sala_ciclica(bajo(y, 2000), 3.0, 0.5, 0.5, rng)


def marron_b(seg: float) -> np.ndarray:
    """Segunda capa del marrón, de otro largo y otra semilla: la mezcla de
    las dos no se repite."""
    rng = np.random.default_rng(717)
    n = int(seg * SR)
    y = estereo(ruido_marron(n, rng), ruido_marron(n, rng))
    return bajo(alto(y, 30), 900)


def fondo_aire(seg: float) -> np.ndarray:
    rng = np.random.default_rng(1111)
    n = int(seg * SR)
    y = banda(estereo(ruido_rosa(n, rng), ruido_rosa(n, rng)), 1200, 5000)
    y *= (1 + 0.25 * curva_lenta(n, 4.0, rng))[:, None]
    return y


# ---------------------------------------------------------------- catálogo

@dataclass
class Capa:
    clave: str
    seg: float
    render: object
    nivel_db: float   # nivel relativo dentro del ambiente
    kbps: int


@dataclass
class AmbienteV2:
    clave: str
    titulo: str
    lufs: float
    capas: list


AMBIENTES = [
    AmbienteV2("lluvia", "Lluvia", -26.0, [
        Capa("cortina", 19, lluvia_cortina, 0.0, 80),
        Capa("gotas", 31, lluvia_gotas, -9.0, 64),
        Capa("fondo", 43, lluvia_fondo, -8.0, 48),
    ]),
    AmbienteV2("mar", "Mar", -26.0, [
        Capa("olas", 37, mar_olas, 0.0, 80),
        Capa("resaca", 23, mar_resaca, -20.0, 48),
        Capa("fondo", 41, mar_fondo, -9.0, 48),
    ]),
    AmbienteV2("marron", "Ruido marrón", -28.0, [
        Capa("base", 23, marron, 0.0, 48),
        Capa("hondo", 17, marron_b, -3.0, 40),
    ]),
    AmbienteV2("noche", "Noche tranquila", -28.0, [
        Capa("grillos", 29, noche_grillos, 0.0, 64),
        Capa("coro", 37, noche_coro, -4.0, 64),
        Capa("viento", 47, noche_viento, -10.0, 48),
    ]),
    AmbienteV2("concentracion", "Concentración", -27.0, [
        Capa("a", 19, lambda s: concentracion(s, [("D4", 1.0), ("A4", 10.5)], 1201, "D3"), 0.0, 64),
        Capa("b", 23, lambda s: concentracion(s, [("F#4", 4.0), ("E5", 15.0)], 1202), -2.0, 64),
        Capa("c", 29, lambda s: concentracion(s, [("B4", 7.5), ("D5", 19.0), ("E4", 24.0)], 1203), -3.0, 64),
    ]),
    AmbienteV2("fondo", "Fondo suave", -27.0, [
        Capa("pad", 30, fondo_pad, 0.0, 64),
        Capa("voces", 41, fondo_voces, -8.0, 48),
        Capa("aire", 17, fondo_aire, -20.0, 40),
    ]),
]


# ---------------------------------------------------------------- medidas

def mezcla_simulada(capas: dict[str, np.ndarray], seg: float,
                    rng: np.random.Generator, vaiven: bool = True) -> np.ndarray:
    """Lo que la app hace con las capas, en Python: cada vuelta arranca en un
    punto al azar, se funde 1.5 s con la anterior (potencia constante) y,
    con `vaiven`, el volumen de cada capa se mueve despacio entre -3 y 0 dB (ronda 3; antes -4)."""
    n = int(seg * SR)
    out = np.zeros((n, 2))
    c = int(CRUCE_APP * SR)
    sube = np.sin(np.linspace(0, math.pi / 2, c))[:, None]
    baja = sube[::-1]
    for x in capas.values():
        L = len(x)
        capa = np.zeros((n, 2))
        t = 0
        primera = True
        while t < n:
            maxp = max(0, L - c - int(TRAMO_MIN * SR))
            p = int(rng.integers(0, maxp + 1))
            tramo = x[p:].copy()
            if not primera:
                tramo[:c] *= sube
            tramo[-c:] *= baja
            fin = min(n, t + len(tramo))
            capa[t:fin] += tramo[: fin - t]
            t += len(tramo) - c
            primera = False
        if vaiven:
            capa *= (10 ** ((-1.5 + 1.5 * curva_lenta(n, 25.0, rng)) / 20))[:, None]
        out += capa
    return out


def _tramos_repetidos(clave: np.ndarray, ventana: int) -> int:
    """Cuántos tramos de `ventana` segundos seguidos ya habían sonado igual
    antes (misma combinación, segundo a segundo)."""
    filas = np.lib.stride_tricks.sliding_window_view(clave, ventana)
    _, cuenta = np.unique(filas, axis=0, return_counts=True)
    return int(np.sum(cuenta - 1))


def simular_repeticion(largos: list[float], horas: float = 8.0,
                       rng: np.random.Generator | None = None,
                       ventana: int = 10) -> dict:
    """Mide cada cuánto se repite DE VERDAD lo que suena. Se reproduce el
    programador de la app por capa y, cada segundo, se anota en qué punto de
    su archivo va cada capa (redondeado a 0.25 s). Una repetición es un tramo
    de `ventana` segundos seguidos idéntico a uno que ya sonó: lo que el oído
    podría reconocer. Se mide la mezcla y cada capa sola."""
    rng = rng or np.random.default_rng(1)
    total = int(horas * 3600)
    posiciones = []
    for L in largos:
        pos = np.zeros(total)
        t = 0.0
        while t < total:
            p = rng.uniform(0, max(0.0, L - CRUCE_APP - TRAMO_MIN))
            dur = L - p - CRUCE_APP
            i0, i1 = int(math.ceil(t)), min(total, int(math.ceil(t + dur)))
            pos[i0:i1] = p + (np.arange(i0, i1) - t)
            t += dur
        posiciones.append(np.round(pos * 4).astype(np.int64))
    clave = np.zeros(total, dtype=np.int64)
    for p in posiciones:
        clave = clave * 1000 + p
    v1 = np.round(((np.arange(total) % 27.5)) * 4).astype(np.int64)
    return {
        "horas": horas,
        "ventana_s": ventana,
        "tramos_repetidos_mezcla": _tramos_repetidos(clave, ventana),
        "tramos_repetidos_por_capa": [_tramos_repetidos(p, ventana) for p in posiciones],
        "tramos_repetidos_v1": _tramos_repetidos(v1, ventana),
        "tramos_totales": total - ventana + 1,
    }


def m4a(wav: Path, destino: Path, kbps: int) -> None:
    ff = shutil.which("ffmpeg")
    destino.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([ff, "-y", "-loglevel", "error", "-i", str(wav), "-c:a", "aac",
                    "-b:a", f"{kbps}k", "-ar", "44100", "-movflags", "+faststart",
                    str(destino)], check=True)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for viejo in APP.glob("*.m4a"):
        viejo.unlink()
    medidas: dict = {"cruce_app_s": CRUCE_APP, "tramo_min_s": TRAMO_MIN, "ambientes": {}}
    total_kb = 0.0
    for amb in AMBIENTES:
        capas = {}
        for cp in amb.capas:
            x = cp.render(cp.seg)
            x = x / (np.sqrt(np.mean(x ** 2)) + 1e-12) * 10 ** (cp.nivel_db / 20) * 0.05
            capas[cp.clave] = x
        # Nivel del ambiente: se mide la mezcla de 60 s como la arma la app y
        # se escala todas las capas por igual.
        rng = np.random.default_rng(42)
        mezcla = mezcla_simulada(capas, 60.0, rng, vaiven=False)
        g = 10 ** ((amb.lufs - sonoridad(mezcla)) / 20)
        capas = {k: v * g for k, v in capas.items()}
        mezcla *= g
        pico = pico_real(mezcla)
        if pico > -3.0:
            r = 10 ** ((-3.0 - pico) / 20)
            capas = {k: v * r for k, v in capas.items()}
            mezcla *= r
        info = {"titulo": amb.titulo, "lufs_mezcla": round(sonoridad(mezcla), 1),
                "pico_dbtp": round(pico_real(mezcla), 1), "capas": {}}
        for cp in amb.capas:
            wav = OUT / f"{amb.clave}_{cp.clave}.wav"
            guardar_wav(wav, capas[cp.clave])
            dst = APP / f"{amb.clave}_{cp.clave}.m4a"
            m4a(wav, dst, cp.kbps)
            kb = dst.stat().st_size / 1024
            total_kb += kb
            info["capas"][cp.clave] = {"segundos": cp.seg, "kbps": cp.kbps, "kb": round(kb, 1)}
        guardar_wav(OUT / f"{amb.clave}_mezcla60.wav", mezcla)
        info["repeticion"] = simular_repeticion([cp.seg for cp in amb.capas])
        medidas["ambientes"][amb.clave] = info
        print(amb.clave, json.dumps(info, ensure_ascii=False))
    medidas["kb_total_ambientes"] = round(total_kb, 1)
    print("total ambientes KB", round(total_kb, 1))
    (SALIDA / "ambientes_v2.json").write_text(json.dumps(medidas, ensure_ascii=False, indent=2),
                                              encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
