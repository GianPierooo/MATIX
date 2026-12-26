"""Firma sonora de Matix: todos los sonidos y ambientes, por síntesis propia.

Sin bancos de sonido, sin IA y sin licencias ajenas: cada archivo sale de este
script, con semilla fija, así que es repetible. Uso:

    python tools/sonido/sintetizar.py            # todo a tools/sonido/salida/

Necesita numpy y scipy; ffmpeg (en PATH) para los .ogg de los ambientes.

Qué produce:
- Efectos en dos estilos, "cristal" y "calido": misma familia (tonalidad de
  Re mayor pentatónica: Re, Mi, Fa#, La, Si) y mismo timbre dentro de cada
  estilo. WAV 48 kHz, 16 bits, mono (se decodifican al instante).
- Tres ambientes en bucle sin corte: lluvia, mar y pad lento. Estéreo, 30 s,
  OGG Vorbis (y WAV de referencia).
- medidas.json: duración, pico real (sobremuestreo x4), sonoridad
  (BS.1770, K-weighting) y, en los bucles, cómo empata la unión.

Reglas de oído que el script hace cumplir:
- Nada por debajo de ~250 Hz en los efectos (un parlante de celular no lo da
  y solo suma pico); ambientes con paso alto a 90 Hz.
- Ataque mínimo de 2 ms y cola con fundido de coseno: sin clics.
- Sonoridad pareja por grupo y pico real <= -3 dBTP.
"""

from __future__ import annotations

import json
import math
import shutil
import subprocess
import sys
import wave
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from scipy import signal

SR = 48_000
RAIZ = Path(__file__).resolve().parent
SALIDA = RAIZ / "salida"

# Re mayor pentatónica (Hz). La familia vive entre La4 y Re7.
NOTA = {
    "A4": 440.00, "B4": 493.88, "D5": 587.33, "E5": 659.26, "F#5": 739.99,
    "A5": 880.00, "B5": 987.77, "D6": 1174.66, "E6": 1318.51,
    "F#6": 1479.98, "A6": 1760.00, "B6": 1975.53, "D7": 2349.32,
}

PICO_MAX_DBTP = -3.0


# ---------------------------------------------------------------- utilidades


def db(x: float) -> float:
    return 20 * math.log10(max(x, 1e-12))


def t(segundos: float) -> np.ndarray:
    return np.arange(int(round(segundos * SR))) / SR


def rampa_cos(n: int) -> np.ndarray:
    """0 -> 1 en n muestras, con forma de medio coseno (sin esquina)."""
    if n <= 1:
        return np.ones(max(n, 0))
    return 0.5 - 0.5 * np.cos(np.linspace(0, math.pi, n))


def paso_alto(x: np.ndarray, hz: float, orden: int = 4) -> np.ndarray:
    sos = signal.butter(orden, hz, "highpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def paso_bajo(x: np.ndarray, hz: float, orden: int = 4) -> np.ndarray:
    sos = signal.butter(orden, hz, "lowpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def pasa_banda(x: np.ndarray, lo: float, hi: float, orden: int = 2) -> np.ndarray:
    sos = signal.butter(orden, [lo, hi], "bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def k_ponderado(x: np.ndarray) -> np.ndarray:
    """Filtro K de ITU-R BS.1770 (coeficientes de 48 kHz)."""
    b1 = [1.53512485958697, -2.69169618940638, 1.19839281085285]
    a1 = [1.0, -1.69065929318241, 0.73248077421585]
    b2 = [1.0, -2.0, 1.0]
    a2 = [1.0, -1.99004745483398, 0.99007225036621]
    return signal.lfilter(b2, a2, signal.lfilter(b1, a1, x, axis=0), axis=0)


def sonoridad(x: np.ndarray) -> float:
    """LUFS sobre la duración del sonido (con la compuerta absoluta de -70,
    en bloques de 400 ms con 75 % de solape; un efecto más corto que un
    bloque se mide entero)."""
    m = x if x.ndim == 2 else x[:, None]
    z = k_ponderado(m) ** 2
    bloque = int(0.4 * SR)
    if len(z) <= bloque:
        return -0.691 + 10 * math.log10(max(z.mean(axis=0).sum(), 1e-12))
    salto = bloque // 4
    energias = np.array([
        z[i:i + bloque].mean(axis=0).sum()
        for i in range(0, len(z) - bloque + 1, salto)
    ])
    lufs = -0.691 + 10 * np.log10(np.maximum(energias, 1e-12))
    energias = energias[lufs > -70]
    if len(energias) == 0:
        return -70.0
    # Compuerta relativa (-10 LU) como en la norma.
    rel = -0.691 + 10 * math.log10(energias.mean()) - 10
    lufs2 = -0.691 + 10 * np.log10(energias)
    return -0.691 + 10 * math.log10(energias[lufs2 > rel].mean())


def pico_real(x: np.ndarray) -> float:
    """Pico real en dBTP (sobremuestreo x4)."""
    sobre = signal.resample_poly(x, 4, 1, axis=0)
    return db(float(np.max(np.abs(sobre))))


def recortar_cola(x: np.ndarray, umbral_db: float = -60.0) -> np.ndarray:
    """Corta el silencio final y cierra con un fundido de 25 ms."""
    env = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    lim = np.max(env) * 10 ** (umbral_db / 20)
    vivos = np.nonzero(env > lim)[0]
    fin = (vivos[-1] + int(0.01 * SR)) if len(vivos) else len(x)
    y = x[: min(fin, len(x))].copy()
    n = min(int(0.025 * SR), len(y))
    y[-n:] *= rampa_cos(n)[::-1] if y.ndim == 1 else rampa_cos(n)[::-1, None]
    return y


def ajustar(x: np.ndarray, lufs_meta: float) -> np.ndarray:
    """Lleva a la sonoridad meta; si el pico real se pasa, baja más."""
    y = x * 10 ** ((lufs_meta - sonoridad(x)) / 20)
    sobra = pico_real(y) - PICO_MAX_DBTP
    if sobra > 0:
        y *= 10 ** (-sobra / 20)
    return y


# ------------------------------------------------------------------- reverb


def respuesta_sala(seg: float, rng: np.random.Generator, oscura: float) -> np.ndarray:
    """Cola de sala sintética: ruido que decae y se oscurece. Mono."""
    n = int(seg * SR)
    tt = np.arange(n) / SR
    ruido = rng.standard_normal(n)
    # Dos bandas que caen a distinto ritmo: los agudos mueren antes.
    agudo = paso_alto(ruido, 3000, 2) * np.exp(-tt / (seg * 0.12))
    medio = paso_bajo(ruido, 3000, 2) * np.exp(-tt / (seg * oscura))
    ir = paso_alto(agudo * 0.5 + medio, 300, 2)
    ir[: int(0.012 * SR)] = 0  # predelay corto
    return ir / np.sqrt(np.sum(ir**2))


def con_sala(x: np.ndarray, ir: np.ndarray, mezcla: float) -> np.ndarray:
    hum = signal.fftconvolve(x, ir)[: len(x) + len(ir) - 1]
    seco = np.concatenate([x, np.zeros(len(hum) - len(x))])
    return seco + mezcla * hum


# ------------------------------------------------------------------ timbres


@dataclass
class Estilo:
    nombre: str
    titulo: str
    descripcion: str
    # (razón, amplitud, decaimiento relativo) de cada parcial.
    parciales: list[tuple[float, float, float]]
    ataque_ms: float
    decaimiento: float  # segundos del parcial base a -60 dB, aprox.
    transposicion: float  # multiplica todas las notas
    golpe: float  # nivel del "toque" de ruido al inicio
    golpe_hz: tuple[float, float]
    sala_mezcla: float
    sala_oscura: float
    brillo_hz: float  # paso bajo final
    extra: dict = field(default_factory=dict)


CRISTAL = Estilo(
    nombre="cristal",
    titulo="Cristal",
    descripcion=(
        "Copa de vidrio tocada con suavidad: parciales inarmónicos que "
        "brillan y se apagan rápido. Claro y moderno."
    ),
    parciales=[(1.0, 1.0, 1.0), (2.32, 0.30, 0.55), (4.25, 0.12, 0.32),
               (6.63, 0.05, 0.20)],
    ataque_ms=3.0,
    decaimiento=0.9,
    transposicion=1.0,
    golpe=0.035,
    golpe_hz=(4000, 12000),
    sala_mezcla=0.22,
    sala_oscura=0.30,
    brillo_hz=11000,
)

CALIDO = Estilo(
    nombre="calido",
    titulo="Cálido",
    descripcion=(
        "Marimba de madera suave con mazo de fieltro: una octava más abajo, "
        "redondo y cercano. Más tranquilo, cansa menos."
    ),
    parciales=[(1.0, 1.0, 1.0), (3.99, 0.22, 0.30), (2.0, 0.10, 0.6),
               (9.9, 0.03, 0.12)],
    ataque_ms=5.0,
    decaimiento=0.7,
    transposicion=0.5,
    golpe=0.05,
    golpe_hz=(900, 3500),
    sala_mezcla=0.16,
    sala_oscura=0.22,
    brillo_hz=7000,
)


def nota(est: Estilo, hz: float, dur: float, vel: float, rng: np.random.Generator,
         cents: float = 0.0, decay: float | None = None) -> np.ndarray:
    """Una nota del estilo: suma de parciales con envolvente percusiva."""
    f0 = hz * est.transposicion * 2 ** (cents / 1200)
    tt = t(dur)
    d = decay if decay is not None else est.decaimiento
    y = np.zeros_like(tt)
    for razon, amp, rel in est.parciales:
        f = f0 * razon
        if f > 16000:
            continue
        # Leve variación de amplitud por parcial: cada golpe es distinto.
        a = amp * (1 + 0.08 * rng.uniform(-1, 1))
        tau = (d * rel) / 6.9  # -60 dB en d*rel segundos
        fase = rng.uniform(0, 2 * math.pi)
        y += a * np.exp(-tt / tau) * np.sin(2 * math.pi * f * tt + fase)
    n_at = max(int(est.ataque_ms / 1000 * SR), int(0.002 * SR))
    y[:n_at] *= rampa_cos(n_at)
    # El toque: ruido filtrado de pocos ms (el "tic" del mazo o la uña).
    if est.golpe > 0:
        n_g = int(0.010 * SR)
        g = pasa_banda(rng.standard_normal(n_g), *est.golpe_hz)
        g *= np.exp(-np.arange(n_g) / (0.0025 * SR)) * rampa_cos(n_g)[::-1]
        g *= rampa_cos(n_g) ** 0.3
        y[:n_g] += est.golpe * g / (np.max(np.abs(g)) + 1e-9)
    return vel * y


def mezclar(pistas: list[tuple[float, np.ndarray]]) -> np.ndarray:
    largo = max(int(round(ini * SR)) + len(x) for ini, x in pistas)
    out = np.zeros(largo)
    for ini, x in pistas:
        i = int(round(ini * SR))
        out[i:i + len(x)] += x
    return out


def deslizamiento(est: Estilo, f_ini: float, f_fin: float, dur: float,
                  vel: float) -> np.ndarray:
    """Tono que baja o sube de forma continua (para borrar)."""
    tt = t(dur)
    f = f_ini * est.transposicion * (f_fin / f_ini) ** (tt / dur)
    fase = 2 * math.pi * np.cumsum(f) / SR
    y = np.sin(fase) + 0.15 * np.sin(2 * fase)
    env = np.exp(-tt / (dur / 4)) * rampa_cos(len(tt))[::-1] ** 0.5
    n_at = int(0.004 * SR)
    env[:n_at] *= rampa_cos(n_at)
    return vel * y * env


def susurro(dur: float, lo: float, hi: float, vel: float,
            rng: np.random.Generator) -> np.ndarray:
    """Aire filtrado con forma de campana (barrido suave)."""
    n = int(dur * SR)
    r = pasa_banda(rng.standard_normal(n), lo, hi)
    env = np.sin(np.linspace(0, math.pi, n)) ** 2
    return vel * r * env / (np.max(np.abs(r)) + 1e-9)


# ------------------------------------------------------------------ efectos


@dataclass
class Efecto:
    clave: str
    titulo: str
    momento: str
    grupo: str  # "frecuente" o "especial"
    variantes: int = 1


EFECTOS = [
    Efecto("aparicion", "Aparece Matix",
           "Al abrir la hoja de anotar o Pregúntale a Matix.", "frecuente"),
    Efecto("guardado", "Guardado",
           "Al guardar una tarea, un gasto, un apunte o un evento.",
           "frecuente", variantes=3),
    Efecto("completado", "Completado",
           "Al marcar una tarea como hecha o un vaso de agua.",
           "frecuente", variantes=3),
    Efecto("meta", "Meta cumplida",
           "Al cerrar todo lo de hoy, una racha o una meta (con la fiesta).",
           "especial"),
    Efecto("error", "Error amable",
           "Cuando algo no se pudo guardar o no se entendió.", "frecuente"),
    Efecto("borrar", "Borrar",
           "Al mandar algo a la papelera (antes del Deshacer).", "frecuente"),
    Efecto("dictado_inicio", "Empieza el dictado",
           "Cuando el micrófono empieza a escuchar.", "frecuente"),
    Efecto("dictado_fin", "Termina el dictado",
           "Cuando el micrófono deja de escuchar.", "frecuente"),
    Efecto("conteo", "Conteo del descanso",
           "Los últimos 3 segundos del descanso entre series.", "frecuente"),
    Efecto("fin_descanso", "Fin del descanso",
           "Cuando termina el descanso y toca la siguiente serie.",
           "especial"),
]

LUFS_META = {"frecuente": -27.0, "especial": -23.0}


def componer(est: Estilo, clave: str, rng: np.random.Generator,
             variante: int) -> np.ndarray:
    """La partitura de cada efecto. La misma para los dos estilos: cambia el
    timbre, no la idea musical."""
    c = [0.0, 9.0, -8.0][variante]  # cents: las variantes no cansan
    N = NOTA
    if clave == "aparicion":
        return mezclar([
            (0.000, nota(est, N["D6"], 0.45, 0.55, rng, c,
                         decay=est.decaimiento * 0.55)),
            (0.055, nota(est, N["A6"], 0.50, 0.75, rng, c,
                         decay=est.decaimiento * 0.65)),
            (0.000, susurro(0.16, 2500, 9000, 0.05, rng)),
        ])
    if clave == "guardado":
        return nota(est, N["A6"] if variante != 2 else N["F#6"], 0.30, 0.9,
                    rng, c, decay=est.decaimiento * 0.45)
    if clave == "completado":
        a, b = [("A5", "D6"), ("A5", "E6"), ("B5", "D6")][variante]
        return mezclar([
            (0.000, nota(est, N[a], 0.30, 0.60, rng, c,
                         decay=est.decaimiento * 0.5)),
            (0.070, nota(est, N[b], 0.40, 0.85, rng, c,
                         decay=est.decaimiento * 0.45)),
        ])
    if clave == "meta":
        pistas = []
        for i, (n, v) in enumerate([("D6", 0.55), ("F#6", 0.6), ("A6", 0.7),
                                    ("D7", 0.85)]):
            pistas.append((i * 0.085, nota(est, N[n], 1.5, v, rng,
                                           decay=est.decaimiento * 1.8)))
        # Acorde que queda brillando debajo.
        for n in ("D6", "A6", "F#6"):
            pistas.append((0.34, nota(est, N[n], 1.3, 0.22, rng, 4.0,
                                      decay=est.decaimiento * 1.6)))
        pistas.append((0.30, susurro(0.9, 4000, 12000, 0.03, rng)))
        return mezclar(pistas)
    if clave == "error":
        # Cuarta descendente, suave y algo apagada: avisa sin regañar.
        ap = Estilo(**{**est.__dict__, "golpe": est.golpe * 0.5})
        return paso_bajo(mezclar([
            (0.000, nota(ap, N["E6"], 0.30, 0.55, rng,
                         decay=est.decaimiento * 0.32)),
            (0.095, nota(ap, N["B5"], 0.40, 0.65, rng,
                         decay=est.decaimiento * 0.38)),
        ]), 4000 * est.transposicion * 2, 2)
    if clave == "borrar":
        return mezclar([
            (0.000, deslizamiento(est, N["D6"], N["A5"], 0.17, 0.5)),
            (0.000, susurro(0.18, 1500, 6000, 0.12, rng)),
        ])
    if clave == "dictado_inicio":
        return mezclar([
            (0.000, nota(est, N["B5"], 0.20, 0.5, rng,
                         decay=est.decaimiento * 0.3)),
            (0.045, nota(est, N["E6"], 0.25, 0.7, rng,
                         decay=est.decaimiento * 0.35)),
        ])
    if clave == "dictado_fin":
        return mezclar([
            (0.000, nota(est, N["E6"], 0.20, 0.6, rng,
                         decay=est.decaimiento * 0.3)),
            (0.045, nota(est, N["B5"], 0.25, 0.55, rng,
                         decay=est.decaimiento * 0.35)),
        ])
    if clave == "conteo":
        return nota(est, N["A6"], 0.12, 0.8, rng, decay=est.decaimiento * 0.12)
    if clave == "fin_descanso":
        return mezclar([
            (0.00, nota(est, N["D6"], 0.8, 0.7, rng, decay=est.decaimiento)),
            (0.00, nota(est, N["A6"], 0.8, 0.6, rng, decay=est.decaimiento)),
            (0.12, nota(est, N["D7"], 0.8, 0.8, rng, decay=est.decaimiento)),
        ])
    raise KeyError(clave)


def terminar_efecto(est: Estilo, x: np.ndarray, grupo: str,
                    salas: dict[str, np.ndarray]) -> np.ndarray:
    # Los frecuentes van con sala corta y se cortan antes: suenan ~150 ms.
    frecuente = grupo == "frecuente"
    y = con_sala(x, salas[grupo], est.sala_mezcla * (0.7 if frecuente else 1))
    y = paso_bajo(paso_alto(y, 250, 4), est.brillo_hz, 2)
    y = recortar_cola(y, -42.0 if frecuente else -50.0)
    return ajustar(y, LUFS_META[grupo])


def cuerpo_ms(x: np.ndarray, caida_db: float = 20.0) -> int:
    """Lo que se oye de verdad: ms hasta que la envolvente cae [caida_db]
    por debajo de su pico y ya no vuelve a subir."""
    env = np.abs(signal.hilbert(x)) if x.ndim == 1 else np.abs(x).max(axis=1)
    env = paso_bajo(env, 40, 2)
    lim = env.max() * 10 ** (-caida_db / 20)
    vivos = np.nonzero(env > lim)[0]
    return int(round((vivos[-1] if len(vivos) else 0) / SR * 1000))


# ---------------------------------------------------------------- ambientes

LARGO_BUCLE = 30.0
CRUCE = 3.0  # segundos de fundido entre la cola y la cabeza


def bucle(render, largo: float = LARGO_BUCLE,
          cruce: float = CRUCE) -> np.ndarray:
    """Renderiza largo+cruce y funde la cola sobre la cabeza con potencia
    constante: el bucle empata sin escalón."""
    x = render(largo + cruce)
    n = int(largo * SR)
    m = int(cruce * SR)
    out = x[:n].copy()
    fi = np.sin(np.linspace(0, math.pi / 2, m))[:, None]
    fo = np.cos(np.linspace(0, math.pi / 2, m))[:, None]
    out[:m] = x[:m] * fi + x[n:n + m] * fo
    return out


def ruido_rosa(n: int, rng: np.random.Generator) -> np.ndarray:
    blanco = rng.standard_normal(n)
    espectro = np.fft.rfft(blanco)
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1]
    rosa = np.fft.irfft(espectro / np.sqrt(f), n)
    return rosa / np.std(rosa)


def suave_aleatorio(seg: float, cada: float, rng: np.random.Generator,
                    n_canales: int = 1) -> np.ndarray:
    """Curva lenta y aleatoria entre -1 y 1 (puntos cada `cada` s)."""
    puntos = int(seg / cada) + 3
    xs = np.arange(puntos) * cada
    out = []
    for _ in range(n_canales):
        ys = rng.uniform(-1, 1, puntos)
        out.append(np.interp(np.arange(int(seg * SR)) / SR, xs, ys))
    c = np.stack(out, axis=1)
    return paso_bajo(c, 1.0 / cada, 2)


def lluvia(seg: float) -> np.ndarray:
    rng = np.random.default_rng(11)
    n = int(seg * SR)
    # Cortina: ruido rosa estéreo, decorrelado, en la banda de la lluvia.
    base = np.stack([ruido_rosa(n, rng), ruido_rosa(n, rng)], axis=1)
    cortina = pasa_banda(base, 500, 9000, 2)
    vaiven = 1 + 0.18 * suave_aleatorio(seg, 2.5, rng, 2)
    cortina *= vaiven
    # Gotas: tonos cortos que caen en altura, con paneo al azar.
    gotas = np.zeros((n, 2))
    for _ in range(int(seg * 22)):
        i = rng.integers(0, n - int(0.03 * SR))
        dur = rng.uniform(0.008, 0.022)
        tt = t(dur)
        f0 = rng.uniform(1800, 4200)
        g = np.sin(2 * math.pi * np.cumsum(f0 * (1 + 0.8 * tt / dur)) / SR)
        g *= np.exp(-tt / (dur / 4)) * rampa_cos(len(tt)) ** 0.2
        pan = rng.uniform(0.15, 0.85)
        v = rng.uniform(0.04, 0.16)
        gotas[i:i + len(g), 0] += v * g * math.cos(pan * math.pi / 2)
        gotas[i:i + len(g), 1] += v * g * math.sin(pan * math.pi / 2)
    # Fondo grave y lejano (techo, ciudad), suave.
    fondo = pasa_banda(np.stack([ruido_rosa(n, rng)] * 2, axis=1), 120, 450, 2)
    y = cortina + gotas * 3.0 + 0.6 * fondo
    return paso_alto(y, 90, 2)


def mar(seg: float) -> np.ndarray:
    rng = np.random.default_rng(23)
    n = int(seg * SR)
    tt = np.arange(n) / SR
    # Olas: suma de ciclos que dividen 30 s (10, 7.5 y 15 s): no se repiten
    # igual y aun así vuelven a empatar en el bucle.
    ola = (0.55 * np.sin(2 * math.pi * tt / 10.0 - 1.2)
           + 0.30 * np.sin(2 * math.pi * tt / 7.5 + 0.4)
           + 0.20 * np.sin(2 * math.pi * tt / 15.0 + 2.0))
    ola = (ola - ola.min()) / (ola.max() - ola.min())  # 0..1
    ola = ola ** 1.6
    base = np.stack([ruido_rosa(n, rng), ruido_rosa(n, rng)], axis=1)
    # El filtro se abre cuando la ola rompe: se pasa por bloques de 20 ms.
    out = np.zeros_like(base)
    bloque = int(0.02 * SR)
    zi = None
    for i in range(0, n, bloque):
        corte = 350 + 3200 * ola[min(i, n - 1)]
        sos = signal.butter(2, corte, "lowpass", fs=SR, output="sos")
        if zi is None:
            zi = np.zeros((sos.shape[0], 2, 2))
        seg_x = base[i:i + bloque]
        y, zi = signal.sosfilt(sos, seg_x, axis=0, zi=zi)
        out[i:i + bloque] = y
    cuerpo = out * (0.25 + 0.75 * ola[:, None])
    # Espuma: siseo agudo que llega un poco después de la cresta.
    retraso = int(0.9 * SR)
    ola_r = np.concatenate([np.zeros(retraso), ola[:-retraso]])
    espuma = pasa_banda(base[:, ::-1], 3000, 10000, 2) * (ola_r**3)[:, None]
    y = cuerpo + 0.35 * espuma
    return paso_alto(y, 90, 2)


def pad(seg: float) -> np.ndarray:
    """Pad lento para dormir o concentrarse: Re mayor con novena, sin
    percusión, con un filtro que respira muy despacio."""
    rng = np.random.default_rng(37)
    n = int(seg * SR)
    tt = np.arange(n) / SR
    # Progresión de 7.5 s por acorde, vuelve a Re a los 30 s.
    acordes = [
        [146.83, 220.00, 293.66, 329.63, 369.99],    # Dmaj9
        [123.47, 185.00, 246.94, 293.66, 369.99],    # Bm7(add11)
        [98.00 * 2, 246.94, 293.66, 369.99, 440.0],  # Gmaj7 (sin bajo hondo)
        [110.0 * 2, 277.18, 329.63, 440.0, 493.88],  # A6sus
    ]
    dur_ac = 7.5
    y = np.zeros((n, 2))
    for k in range(int(math.ceil(seg / dur_ac)) + 1):
        ac = acordes[k % len(acordes)]
        ini = k * dur_ac - 1.5  # se solapan 1.5 s antes y después
        fin = ini + dur_ac + 3.0
        i0, i1 = max(0, int(ini * SR)), min(n, int(fin * SR))
        if i0 >= i1:
            continue
        tl = tt[i0:i1] - ini
        env = np.clip(tl / 3.0, 0, 1) * np.clip((fin - ini - tl) / 3.0, 0, 1)
        env = np.sin(env * math.pi / 2) ** 2
        for f in ac:
            for canal, desaf in ((0, -3.0), (1, 3.0)):
                fd = f * 2 ** (desaf / 1200)
                fase = rng.uniform(0, 2 * math.pi)
                voz = (np.sin(2 * math.pi * fd * tl + fase)
                       + 0.30 * np.sin(4 * math.pi * fd * tl + fase)
                       + 0.12 * np.sin(6 * math.pi * fd * tl + fase))
                y[i0:i1, canal] += env * voz / len(ac)
    # Respiración: un trémolo lentísimo (periodo de 10 s, divide 30).
    y *= (1 + 0.12 * np.sin(2 * math.pi * tt / 10.0))[:, None]
    # Aire suave encima para que un parlante chico lo sienta.
    aire = pasa_banda(np.stack([ruido_rosa(n, rng), ruido_rosa(n, rng)],
                               axis=1), 1500, 6000, 2)
    y = paso_bajo(y, 2200, 2) + 0.025 * aire
    ir = respuesta_sala(3.0, rng, 0.45)
    y = np.stack([signal.fftconvolve(y[:, c], ir)[:n] * 0.35 + y[:, c]
                  for c in range(2)], axis=1)
    return paso_alto(y, 90, 2)


def despertar(seg: float) -> np.ndarray:
    """Tono para despertar: una frase de 8 s en Re mayor que se repite. El
    volumen sube de a poco en el reproductor de la alarma (aquí va parejo,
    para poder repetirlo sin corte)."""
    rng = np.random.default_rng(41)
    est = Estilo(**{**CRISTAL.__dict__, "transposicion": 0.5,
                    "decaimiento": 2.8, "golpe": 0.02})
    frase = [("D6", 0.0), ("F#6", 0.5), ("A6", 1.0), ("B6", 1.5),
             ("A6", 2.25), ("F#6", 3.0), ("E6", 4.0), ("F#6", 4.5),
             ("D6", 5.0)]
    pistas = []
    for vuelta in range(int(math.ceil(seg / 8.0)) + 1):
        for n_, ini in frase:
            momento = vuelta * 8.0 + ini
            if momento < seg:
                pistas.append((momento, nota(est, NOTA[n_], 3.0, 0.7, rng)))
    x = mezclar(pistas)[: int(seg * SR)]
    if len(x) < int(seg * SR):
        x = np.concatenate([x, np.zeros(int(seg * SR) - len(x))])
    ir = respuesta_sala(1.6, rng, 0.35)
    x = con_sala(x, ir, 0.25)[: int(seg * SR)]
    x = paso_alto(x, 250, 4)
    return np.stack([x, x], axis=1)


@dataclass
class Ambiente:
    clave: str
    titulo: str
    momento: str
    render: object
    largo: float = LARGO_BUCLE
    lufs: float = -26.0


AMBIENTES = [
    Ambiente("lluvia", "Lluvia",
             "Dormir: lluvia fina sobre el techo, con gotas sueltas.", lluvia),
    Ambiente("mar", "Mar",
             "Dormir: olas lentas que van y vienen (ciclos de 7.5 a 15 s).",
             mar),
    Ambiente("pad", "Pad lento",
             "Dormir o concentrarte: acordes de Re mayor que respiran, sin "
             "ritmo.", pad),
    Ambiente("despertar", "Despertar (opcional)",
             "Alarma: frase de 8 s que se repite; el volumen sube de a poco "
             "desde el reproductor. Si el archivo falla, suena el tono del "
             "sistema.", despertar, largo=8.0, lufs=-20.0),
]



def medir_union(x: np.ndarray) -> dict:
    """Cómo empata el final con el principio del bucle."""
    m = x.mean(axis=1) if x.ndim == 2 else x
    # Salto de muestra en la unión contra el percentil 99 de los saltos
    # normales del mismo bucle (<= 1: la unión es un paso más).
    salto = float(np.max(np.abs(x[-1] - x[0])))
    paso_tipico = float(np.percentile(np.abs(np.diff(x, axis=0)), 99))
    w = int(0.05 * SR)

    def rms(a):
        return db(float(np.sqrt(np.mean(a**2))))

    # Sonoridad de 400 ms justo antes y justo después de la unión.
    v = int(0.4 * SR)
    antes, despues = sonoridad(x[-v:]), sonoridad(x[:v])
    # Flujo espectral en la unión contra el percentil 95 del bucle entero
    # (<= 1: en la unión no cambia nada que no cambie en cualquier momento).
    envuelta = np.concatenate([m, m[:SR]])
    _, _, S = signal.stft(envuelta, SR, nperseg=1024, noverlap=768,
                          boundary=None, padded=False)
    mag = np.abs(S)
    flujo = np.sqrt(np.sum(np.diff(mag, axis=1).clip(min=0) ** 2, axis=0))
    centro = int(len(m) / 256) - 1
    union = float(np.max(flujo[centro - 3:centro + 4]))
    tipico = float(np.percentile(flujo[: centro - 8], 95))
    return {
        "salto_muestra": round(salto, 5),
        "salto_vs_p99": round(salto / max(paso_tipico, 1e-9), 2),
        "rms_50ms_fin_db": round(rms(m[-w:]), 1),
        "rms_50ms_inicio_db": round(rms(m[:w]), 1),
        "lufs_400ms_antes": round(antes, 1),
        "lufs_400ms_despues": round(despues, 1),
        "flujo_union_vs_p95": round(union / max(tipico, 1e-9), 2),
    }


# ------------------------------------------------------------------ archivos


def guardar_wav(ruta: Path, x: np.ndarray) -> None:
    ruta.parent.mkdir(parents=True, exist_ok=True)
    datos = np.clip(x, -1, 1)
    datos = (datos * 32767).round().astype("<i2")
    with wave.open(str(ruta), "wb") as w:
        w.setnchannels(1 if datos.ndim == 1 else datos.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(datos.tobytes())


def a_ogg(wav: Path, ogg: Path, calidad: int = 4) -> bool:
    ff = shutil.which("ffmpeg")
    if not ff:
        return False
    subprocess.run([ff, "-y", "-loglevel", "error", "-i", str(wav),
                    "-c:a", "libvorbis", "-q:a", str(calidad), str(ogg)],
                   check=True)
    return True


def centroide(x: np.ndarray) -> float:
    """Brillo: centro de gravedad del espectro, en Hz."""
    S = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return float((S * f).sum() / S.sum())


def leer_wav(ruta: Path) -> np.ndarray:
    with wave.open(str(ruta)) as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0


def guardar_wav_sr(ruta: Path, x: np.ndarray, sr: int) -> None:
    """WAV mono de 16 bits a [sr] (remuestreado desde 48 kHz)."""
    g = math.gcd(sr, SR)
    y = signal.resample_poly(x, sr // g, SR // g)
    ruta.parent.mkdir(parents=True, exist_ok=True)
    datos = (np.clip(y, -1, 1) * 32767).round().astype("<i2")
    with wave.open(str(ruta), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(datos.tobytes())


# Frecuencia de muestreo de cada estilo en la app: Cálido no pasa de 7 kHz
# (paso bajo) y va a 24 kHz; Cristal llega a 11 kHz y va a 32 kHz.
SR_APP = {"calido": 24_000, "cristal": 32_000}
APP_ASSETS = RAIZ.parent.parent / "app" / "assets" / "sonido"


def exportar_app() -> dict:
    """Copia los efectos a app/assets/sonido/: los dos estilos completos y,
    en mixto/, "aparece" y "meta" de Cristal nivelados para convivir con
    Cálido (menos brillo y un punto menos de volumen en "aparece")."""
    info: dict = {}
    for est in ("calido", "cristal"):
        for wav in sorted((SALIDA / "efectos" / est).glob("*.wav")):
            guardar_wav_sr(APP_ASSETS / est / wav.name, leer_wav(wav),
                           SR_APP[est])
    # Mixto: el resto lo pone Cálido (la capa elige la carpeta por efecto).
    ref = np.mean([centroide(leer_wav(SALIDA / "efectos" / "calido" / f))
                   for f in ("aparicion.wav", "meta.wav")])
    for nombre, lufs in (("aparicion", -28.0), ("meta", -23.0)):
        x = leer_wav(SALIDA / "efectos" / "cristal" / f"{nombre}.wav")
        antes = centroide(x)
        y = ajustar(paso_bajo(x, 5200, 2), lufs)
        guardar_wav_sr(APP_ASSETS / "mixto" / f"{nombre}.wav", y,
                       SR_APP["cristal"])
        info[f"mixto/{nombre}"] = {
            "brillo_hz_antes": round(antes), "brillo_hz": round(centroide(y)),
            "brillo_calido_ref": round(float(ref)),
            "lufs": round(sonoridad(y), 1), "pico_dbtp": round(pico_real(y), 1),
        }
    # Ambientes para la app: AAC (m4a) estéreo a 96 kbps, que leen Android e
    # iOS. El relleno del códec al inicio no importa: la app no repite el
    # archivo pegado, cruza dos reproductores (ver ambientes.dart).
    ff = shutil.which("ffmpeg")
    if ff:
        for clave in ("lluvia", "mar", "pad"):
            destino = APP_ASSETS / "ambientes" / f"{clave}.m4a"
            destino.parent.mkdir(parents=True, exist_ok=True)
            subprocess.run([ff, "-y", "-loglevel", "error", "-i",
                            str(SALIDA / "ambientes" / f"{clave}.wav"),
                            "-c:a", "aac", "-b:a", "96k", "-ar", "44100",
                            "-movflags", "+faststart", str(destino)],
                           check=True)
            info[f"kb_ambiente_{clave}"] = round(destino.stat().st_size / 1024, 1)
    for carpeta in ("calido", "cristal", "mixto"):
        kb = sum(f.stat().st_size for f in (APP_ASSETS / carpeta).glob("*.wav"))
        info[f"kb_{carpeta}"] = round(kb / 1024, 1)
    print("app:", info)
    return info


def main() -> int:
    SALIDA.mkdir(exist_ok=True)
    medidas: dict = {"sr": SR, "efectos": {}, "ambientes": {}}

    for est in (CRISTAL, CALIDO):
        rng = np.random.default_rng(7)
        salas = {
            "frecuente": respuesta_sala(0.45, rng, est.sala_oscura),
            "especial": respuesta_sala(1.2, rng, est.sala_oscura),
        }
        medidas["efectos"][est.nombre] = {
            "titulo": est.titulo, "descripcion": est.descripcion,
            "sonidos": {},
        }
        for ef in EFECTOS:
            lista = []
            for v in range(ef.variantes):
                x = terminar_efecto(est, componer(est, ef.clave, rng, v),
                                    ef.grupo, salas)
                nombre = (f"{ef.clave}.wav" if ef.variantes == 1
                          else f"{ef.clave}_{v + 1}.wav")
                ruta = SALIDA / "efectos" / est.nombre / nombre
                guardar_wav(ruta, x)
                lista.append({
                    "archivo": ruta.relative_to(SALIDA).as_posix(),
                    "ms": round(len(x) / SR * 1000),
                    "ms_cuerpo": cuerpo_ms(x),
                    "pico_dbtp": round(pico_real(x), 1),
                    "lufs": round(sonoridad(x), 1),
                    "kb": round(ruta.stat().st_size / 1024, 1),
                })
            medidas["efectos"][est.nombre]["sonidos"][ef.clave] = {
                "titulo": ef.titulo, "momento": ef.momento,
                "grupo": ef.grupo, "variantes": lista,
            }
            print(f"{est.nombre:8} {ef.clave:15} "
                  + "  ".join(f"{d['ms_cuerpo']}/{d['ms']}ms {d['lufs']}LUFS {d['pico_dbtp']}dBTP"
                              for d in lista))

    for amb in AMBIENTES:
        x = bucle(amb.render, amb.largo, min(CRUCE, amb.largo / 4))
        x = ajustar(x, amb.lufs)
        wav = SALIDA / "ambientes" / f"{amb.clave}.wav"
        guardar_wav(wav, x)
        ogg = wav.with_suffix(".ogg")
        hay_ogg = a_ogg(wav, ogg)
        union = medir_union(x)
        medidas["ambientes"][amb.clave] = {
            "titulo": amb.titulo, "momento": amb.momento,
            "archivo_ogg": ogg.relative_to(SALIDA).as_posix() if hay_ogg else None,
            "archivo_wav": wav.relative_to(SALIDA).as_posix(),
            "segundos": amb.largo,
            "pico_dbtp": round(pico_real(x), 1),
            "lufs": round(sonoridad(x), 1),
            "kb_ogg": round(ogg.stat().st_size / 1024, 1) if hay_ogg else None,
            "kb_wav": round(wav.stat().st_size / 1024, 1),
            "union": union,
        }
        print(f"ambiente {amb.clave:8} {medidas['ambientes'][amb.clave]['lufs']}"
              f" LUFS  pico {medidas['ambientes'][amb.clave]['pico_dbtp']} dBTP"
              f"  union {union}")

    medidas["app"] = exportar_app()

    (SALIDA / "medidas.json").write_text(
        json.dumps(medidas, ensure_ascii=False, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
