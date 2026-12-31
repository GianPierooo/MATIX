"""Convierte las fotos de la galería de widgets en las vistas previas del selector.

Uso: python tools/previas_widgets.py <carpeta con los PNG de la galería>
Escribe app/android/app/src/main/res/drawable{,-night}-nodpi/w_previa_*.webp.
Necesita Pillow. Ver docs/Widgets.md §7.
"""

import sys
from pathlib import Path

from PIL import Image

# El tamaño al que se fotografía cada una (igual que VistaPreviaWidgets.tamanos).
PREVIAS = {
    "agua": "agua_164x164", "anotar": "anotar_344x76", "calendario": "calendario_344x344",
    "entreno": "entreno_164x164", "hoy": "hoy_344x250", "meta": "meta_344x164",
    "plata": "plata_344x164", "pregunta": "pregunta_344x76", "proximo": "proximo_344x164",
    "sueno": "sueno_noche_164x164",
}
RES = Path(__file__).resolve().parent.parent / "app/android/app/src/main/res"


def main(origen: Path) -> None:
    for carpeta, tema in (("drawable-nodpi", "claro"), ("drawable-night-nodpi", "oscuro")):
        (RES / carpeta).mkdir(exist_ok=True)
        for nombre, foto in PREVIAS.items():
            archivo = next(origen.rglob(f"{foto}_{tema}.png"))
            im = Image.open(archivo).convert("RGBA")
            destino = RES / carpeta / f"w_previa_{nombre}.webp"
            im.save(destino, quality=90, method=6)
            print(destino.name, tema, im.size, f"{destino.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
