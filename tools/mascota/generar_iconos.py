"""Ícono de la app, splash nativo e ícono de notificación, todo con Matix.

Fuente: la pose `normal-512.webp` del personaje oficial (carpeta
`public/matix/` del repo de Logimatix; solo el personaje, nada de la marca
Logimatix). Colores de la guía de Matix (`docs/marca/matix/index.html`):
violeta profundo y cian; fondo oscuro de la app.

Uso (desde la raíz del repo):

    python tools/mascota/generar_iconos.py <carpeta_con_public_matix>

Escribe:
- Android: ícono adaptativo (fondo + Matix + monocromo para Android 13+),
  `ic_launcher.png` de respaldo, el Matix del splash y su fondo.
- iPhone: todos los tamaños de `AppIcon` (sin transparencia) y `LaunchImage`.
El monocromo y el ícono de notificación son vectores a mano (ver
`res/drawable/ic_launcher_mono.xml` y `ic_stat_matix.xml`), sacados del
ícono plano de la guía: dos tapas, visor hueco y dos ojos.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

RAIZ = Path(__file__).resolve().parents[2] / "app"
RES = RAIZ / "android" / "app" / "src" / "main" / "res"
IOS = RAIZ / "ios" / "Runner" / "Assets.xcassets"

CUADRO_POSE = (46, 58, 466, 478)  # mismo encuadre que las poses de la app
FONDO_CENTRO = (42, 31, 92)  # violeta profundo
FONDO_BORDE = (11, 15, 26)  # fondo oscuro de la app (#0B0F1A)
DENSIDADES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def matix(origen: Path) -> Image.Image:
    return Image.open(origen / "normal-512.webp").convert("RGBA").crop(CUADRO_POSE)


def fondo(lado: int) -> Image.Image:
    y, x = np.mgrid[0:lado, 0:lado] / lado - 0.5
    d = np.clip(np.sqrt(x * x + y * y) / 0.75, 0, 1)[..., None]
    rgb = np.array(FONDO_CENTRO) * (1 - d) + np.array(FONDO_BORDE) * d
    return Image.fromarray(rgb.astype(np.uint8), "RGB").convert("RGBA")


def con_sombra(m: Image.Image, lado: int, frac: float) -> Image.Image:
    """Matix centrado en un lienzo transparente, ocupando `frac` del lado, con
    una sombra suave debajo para que no flote pegado."""
    t = round(lado * frac)
    mm = m.resize((t, t), Image.LANCZOS)
    lienzo = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    sombra = Image.new("RGBA", (t, t), (10, 5, 30, 255))
    sombra.putalpha(mm.getchannel("A").point(lambda v: int(v * 0.45)))
    o = (lado - t) // 2
    capa = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    capa.alpha_composite(sombra, (o, o + round(lado * 0.03)))
    lienzo.alpha_composite(capa.filter(ImageFilter.GaussianBlur(lado * 0.02)))
    lienzo.alpha_composite(mm, (o, o))
    return lienzo


def icono_lleno(m: Image.Image, lado: int, frac: float = 0.66) -> Image.Image:
    f = fondo(lado)
    f.alpha_composite(con_sombra(m, lado, frac))
    return f


def android(m: Image.Image) -> None:
    for nombre, k in DENSIDADES.items():
        carpeta = RES / f"mipmap-{nombre}"
        # Capas del adaptativo: 108 dp. Matix en 56 dp (zona segura 66).
        lado = round(108 * k)
        con_sombra(m, lado, 56 / 108).save(carpeta / "ic_launcher_frente.png")
        fondo(lado).convert("RGB").save(carpeta / "ic_launcher_fondo.png")
        # Respaldo (lanzadores sin adaptativo): 48 dp, esquinas redondeadas.
        lado = round(48 * k)
        ic = icono_lleno(m, lado * 4).resize((lado, lado), Image.LANCZOS)
        mascara = Image.new("L", (lado, lado), 0)
        ImageDraw.Draw(mascara).rounded_rectangle(
            (0, 0, lado - 1, lado - 1), radius=round(lado * 0.22), fill=255
        )
        ic.putalpha(mascara)
        ic.save(carpeta / "ic_launcher.png")
        # Splash anterior a Android 12: Matix de 120 dp sobre el morado.
        lado = round(120 * k)
        (RES / f"drawable-{nombre}").mkdir(exist_ok=True)
        m.resize((lado, lado), Image.LANCZOS).save(
            RES / f"drawable-{nombre}" / "splash_matix.png"
        )


def ios(m: Image.Image) -> None:
    carpeta = IOS / "AppIcon.appiconset"
    grande = icono_lleno(m, 1024).convert("RGB")
    contenido = json.loads((carpeta / "Contents.json").read_text(encoding="utf-8"))
    for img in contenido["images"]:
        nombre = img.get("filename")
        if not nombre:
            continue
        pt = float(img["size"].split("x")[0])
        esc = int(img["scale"].rstrip("x"))
        lado = round(pt * esc)
        grande.resize((lado, lado), Image.LANCZOS).save(carpeta / nombre)
    lanzar = IOS / "LaunchImage.imageset"
    for esc, nombre in ((1, "LaunchImage.png"), (2, "LaunchImage@2x.png"), (3, "LaunchImage@3x.png")):
        m.resize((120 * esc, 120 * esc), Image.LANCZOS).save(lanzar / nombre)


def main() -> None:
    m = matix(Path(sys.argv[1]))
    android(m)
    ios(m)


if __name__ == "__main__":
    main()
