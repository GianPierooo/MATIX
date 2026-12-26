"""versionCode de Android y número de build lógico (el run_number del CI).

Hasta el 10-dic-2026 el CI publicaba con `--split-per-abi` y Flutter le ponía
al APK arm64 versionCode = 2000 + build (unos 22xx). Desde Shorebird el
versionCode quedó en el build a secas (228, 465...), MENOR que lo instalado,
y Android rechaza ese downgrade con "el paquete no es válido". Por eso el APK
lleva versionCode = DESFASE + build, que supera todo lo publicado.

El número lógico (MATIX_BUILD_NUMBER, app_versions.build_number, nombre del
APK) sigue siendo el run_number: es lo que compara el actualizador instalado.
iOS no usa nada de esto.

Uso en el CI:
  version_android.py codigo <build>          -> versionCode del release
  version_android.py build <x.y.z+N>         -> build lógico de un release base
  version_android.py verificar <vc> <build>  -> sale con error si no sirve
"""

import re
import sys

DESFASE = 10000
# El más alto publicado con --split-per-abi fue 2000 + build (< 3000).
MINIMO = 2999


def codigo_android(build: int) -> int:
    """versionCode del APK para el run_number `build`."""
    return DESFASE + build


def build_logico(version_code: int) -> int:
    """Quita el desfase; los releases viejos (sin desfase) quedan igual."""
    return version_code - DESFASE if version_code >= DESFASE else version_code


def build_de_release(version: str) -> int:
    """'1.0.0+10466' -> 466; '1.0.0+465' -> 465 (base vieja sin desfase)."""
    m = re.fullmatch(r"\d+\.\d+\.\d+\+(\d+)", version.strip())
    if not m:
        raise ValueError(f"versión de release inesperada: {version!r}")
    return build_logico(int(m.group(1)))


def problema(version_code: int, build: int) -> str | None:
    """Motivo por el que el APK no se debe publicar, o None si está bien."""
    if version_code <= MINIMO:
        return (
            f"versionCode {version_code} no supera {MINIMO}: Android lo "
            "rechazaría como downgrade sobre los APK de --split-per-abi"
        )
    if version_code != codigo_android(build):
        return f"versionCode {version_code} no es {codigo_android(build)} (build {build})"
    return None


def main(args: list[str]) -> int:
    if len(args) == 2 and args[0] == "codigo":
        print(codigo_android(int(args[1])))
        return 0
    if len(args) == 2 and args[0] == "build":
        print(build_de_release(args[1]))
        return 0
    if len(args) == 3 and args[0] == "verificar":
        motivo = problema(int(args[1]), int(args[2]))
        if motivo:
            print(f"::error::{motivo}")
            return 1
        print(f"versionCode {args[1]} OK (build {args[2]})")
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
