"""Genera los assets de Matix (poses fijas y animaciones) para la app.

Fuente: el personaje oficial de Matix, en `public/matix/` del repo de
Logimatix (poses WebP 512 con transparencia y videos mp4 en fondo verde).
Solo se toma el personaje: nada de textos, logos ni datos de negocio.

Uso (desde la raíz del repo, con ffmpeg y Pillow instalados):

    python tools/mascota/generar_mascota.py <carpeta_con_public_matix>

Salida en `app/assets/mascota/`:
- `<pose>.webp`: 7 poses fijas de 384 px, encuadre "lleno" (Matix ocupa
  casi todo el cuadro, igual que los PNG de antes).
- `anim/<video>.webp`: 5 animaciones (WebP animado con alfa, 15 cps). El
  fondo verde se quita aquí, una sola vez, con la misma fórmula que el
  shader de `matix.js` (`llave_verde`).

Cada animación se recorta más holgada que la pose fija (Matix se mueve). El
widget `MatixAnimado` la dibuja agrandada y desplazada según `ENCUADRES`
para que Matix quede del mismo tamaño y en el mismo sitio que la pose fija.
Si cambias los recortes, copia los números que imprime este script a
`kEncuadresMatix` en `app/lib/widgets/matix_animado.dart`.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

POSES = ["normal", "feliz", "piensa", "celebra", "duerme", "sorpresa", "visor-vacio"]
LADO_POSE = 384
# Cuadro común de las poses de 512 (Matix centrado en ~(256, 268), alto 381).
CUADRO_POSE = (46, 58, 466, 478)  # 420 px

# Caja "de pose" medida sobre los videos de 720 (Matix en reposo): 588 px.
CAJA_720 = (66, 84, 588)
FPS = 15
LADO_ANIM = 240  # px que ocupa la caja de pose dentro de la animación
VIDEOS = {
    # nombre: (recorte x, y, lado) en px del video, factor a px de 720,
    # origen del video en px de 720.
    "entrada": ((20, 39, 680), 1.0, (0.0, 0.0)),
    "saluda": ((20, 39, 680), 1.0, (0.0, 0.0)),
    "explica": ((20, 39, 680), 1.0, (0.0, 0.0)),
    "piensa": ((20, 39, 680), 1.0, (0.0, 0.0)),
    # Celebra viene en 900 y salta fuera del cuadro (igual que matix.css:
    # 128 % del cuadro, corrido -14 % y -11,5 %).
    "celebra": ((90, 5, 810), 1.024, (-100.8, -82.8)),
}


def poses(origen: Path, destino: Path) -> None:
    for p in POSES:
        im = Image.open(origen / f"{p}-512.webp").convert("RGBA")
        im = im.crop(CUADRO_POSE).resize((LADO_POSE, LADO_POSE), Image.LANCZOS)
        im.save(destino / f"{p}.webp", quality=82, method=6)


def llave_verde(rgb: np.ndarray) -> np.ndarray:
    """Quita el verde igual que el shader de `matix.js`: k = cuánto domina el
    verde; alfa con borde suave; el verde se recorta al máximo de rojo y azul
    (sin reflejo verde). El cian de los ojos tiene mucho azul, así que no se
    toca (el `despill` de ffmpeg lo volvía azul)."""
    c = rgb.astype(np.float32) / 255.0
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    m = np.maximum(r, b)
    k = g - m
    t = np.clip((k - 0.05) / (0.18 - 0.05), 0.0, 1.0)
    a = 1.0 - t * t * (3.0 - 2.0 * t)  # 1 - smoothstep(0.05, 0.18, k)
    g2 = np.minimum(g, m * 0.96)
    out = np.stack([r, g2, b, a], axis=-1)
    out[a <= 0.02] = 0.0
    return (out * 255.0 + 0.5).astype(np.uint8)


def animaciones(origen: Path, destino: Path) -> None:
    (destino / "anim").mkdir(exist_ok=True)
    cx, cy, caja = CAJA_720
    for nombre, ((x, y, lado), factor, (ox, oy)) in VIDEOS.items():
        # Recorte expresado en unidades de la caja de pose.
        izq = (x * factor + ox - cx) / caja
        arr = (y * factor + oy - cy) / caja
        escala = lado * factor / caja
        px = round(LADO_ANIM * escala)
        filtro = f"crop={lado}:{lado}:{x}:{y},scale={px}:{px}:flags=lanczos,fps={FPS}"
        crudo = subprocess.run(
            [
                "ffmpeg", "-v", "error", "-i", str(origen / f"{nombre}.mp4"),
                "-vf", filtro, "-f", "rawvideo", "-pix_fmt", "rgb24", "-",
            ],
            check=True, capture_output=True,
        ).stdout
        cuadros = np.frombuffer(crudo, np.uint8).reshape(-1, px, px, 3)
        rgba = llave_verde(cuadros)
        salida = destino / "anim" / f"{nombre}.webp"
        subprocess.run(
            [
                "ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba",
                "-s", f"{px}x{px}", "-r", str(FPS), "-i", "-",
                "-c:v", "libwebp_anim", "-q:v", "60", "-compression_level", "4",
                "-loop", "0", "-an", str(salida),
            ],
            check=True, input=rgba.tobytes(),
        )
        print(f"'{nombre}': EncuadreMatix({escala:.3f}, {izq:.3f}, {arr:.3f}),  "
              f"// {salida.stat().st_size // 1024} KB", flush=True)


def main() -> None:
    origen = Path(sys.argv[1])
    destino = Path(__file__).resolve().parents[2] / "app" / "assets" / "mascota"
    if "--solo-anim" not in sys.argv:
        poses(origen, destino)
    animaciones(origen, destino)


if __name__ == "__main__":
    main()
