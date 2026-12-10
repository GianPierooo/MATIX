"""Imprime la versión del último release de Shorebird ("1.0.0+229") o nada.

Lee por stdin la salida de `shorebird releases list --platform <p> --json`.
El CI la usa para que un patch apunte al release base correcto y reuse su
número de build en los --dart-define (Shorebird rechaza patches cuyos
defines difieren de los del release).
"""

import json
import re
import sys

PATRON = re.compile(r"^\d+\.\d+\.\d+\+(\d+)$")


def versiones(nodo):
    """Recorre el JSON y junta todo string con forma x.y.z+N."""
    if isinstance(nodo, dict):
        for valor in nodo.values():
            yield from versiones(valor)
    elif isinstance(nodo, list):
        for valor in nodo:
            yield from versiones(valor)
    elif isinstance(nodo, str) and PATRON.match(nodo):
        yield nodo


def main() -> None:
    texto = sys.stdin.read()
    inicio = texto.find("{")
    if inicio < 0:
        return
    datos = json.loads(texto[inicio:])
    encontradas = set(versiones(datos.get("data", datos)))
    if encontradas:
        print(max(encontradas, key=lambda v: int(PATRON.match(v).group(1))))


if __name__ == "__main__":
    main()
