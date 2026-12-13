#!/usr/bin/env python3
"""Respaldo y restauración de los datos de Matix (sin servidor, gratis).

Uso (necesita SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY en el entorno, o
--env cerebro/.env; nunca imprime la llave):

  python tools/respaldo.py respaldar            # exporta y sube al bucket privado `backups`
  python tools/respaldo.py listar               # respaldos guardados en el bucket
  python tools/respaldo.py descargar [NOMBRE] [--a CARPETA]   # copia local (por defecto el último)
  python tools/respaldo.py restaurar ARCHIVO [--tablas a,b] [--aplicar]

`respaldar` lo corre a diario el workflow `.github/workflows/respaldo.yml`
(04:10 Lima). El archivo es un JSON comprimido con todas las tablas de datos
del usuario; quedan los últimos RETENER días en el bucket privado `backups`
(sin políticas para anon: solo el service_role lo lee).

`restaurar` por defecto NO escribe: muestra qué haría. Con --aplicar hace UPSERT
por llave primaria (reinserta lo borrado y devuelve lo editado a como estaba en
el respaldo). No borra filas creadas después del respaldo.

Solo librería estándar, para correr igual en GitHub Actions y en la PC.
"""
from __future__ import annotations

import argparse
import gzip
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

BUCKET = "backups"
PREFIJO = "matix-respaldo-"
RETENER = 30
PAGINA = 1000
LIMA = timezone(timedelta(hours=-5))  # Lima no tiene horario de verano

# Tablas que NO se respaldan: secretos y tokens (se regeneran), bitácoras del
# motor de avisos, infraestructura y fragmentos con embeddings (se reconstruyen).
EXCLUIDAS = frozenset({
    "secretos_runtime", "oauth_google", "latido", "app_versions", "device_tokens",
    "costos_api", "recordatorios_enviados", "nudges_enviados", "rituales_enviados",
    "planificacion_enviados", "proactividad_enviados", "pings_rendicion_cuentas",
    "material_chunks", "apunte_chunks", "auditoria_cambios", "pruebas_push",
})


# ── Puras (testeables sin red) ───────────────────────────────────────────────

def nombre_respaldo(ahora: datetime) -> str:
    """Nombre del archivo del día, con la fecha de Lima."""
    return f"{PREFIJO}{ahora.astimezone(LIMA).date().isoformat()}.json.gz"


def tablas_a_respaldar(todas: list[str]) -> list[str]:
    return sorted(t for t in todas if t not in EXCLUIDAS and not t.startswith("_"))


def a_rotar(nombres: list[str], retener: int = RETENER) -> list[str]:
    """Los respaldos propios que sobran (los más viejos), dejando `retener`."""
    propios = sorted(n for n in nombres if n.startswith(PREFIJO))
    return propios[:-retener] if len(propios) > retener else []


def lotes(filas: list[dict], n: int = 500) -> list[list[dict]]:
    return [filas[i:i + n] for i in range(0, len(filas), n)]


# ── Red ──────────────────────────────────────────────────────────────────────

class Supa:
    def __init__(self, url: str, llave: str) -> None:
        self.url = url.rstrip("/")
        self.h = {"apikey": llave, "Authorization": "Bearer " + llave}

    def _req(self, metodo: str, ruta: str, cuerpo: bytes | None = None,
             extra: dict | None = None) -> tuple[int, bytes, dict]:
        h = dict(self.h, **(extra or {}))
        r = urllib.request.Request(self.url + ruta, data=cuerpo, method=metodo, headers=h)
        try:
            with urllib.request.urlopen(r, timeout=120) as resp:
                return resp.status, resp.read(), dict(resp.headers)
        except urllib.error.HTTPError as e:
            return e.code, e.read(), dict(e.headers)

    def tablas(self) -> list[str]:
        s, b, _ = self._req("GET", "/rest/v1/", extra={"Accept": "application/openapi+json"})
        if s != 200:
            raise SystemExit(f"no pude listar tablas (HTTP {s})")
        defs = json.loads(b).get("definitions", {})
        return list(defs.keys())

    def leer(self, tabla: str) -> list[dict]:
        filas: list[dict] = []
        desde = 0
        while True:
            s, b, _ = self._req("GET", f"/rest/v1/{tabla}?select=*",
                                extra={"Range-Unit": "items",
                                       "Range": f"{desde}-{desde + PAGINA - 1}"})
            if s not in (200, 206):
                raise SystemExit(f"no pude leer {tabla} (HTTP {s}): {b[:160]!r}")
            pagina = json.loads(b)
            filas.extend(pagina)
            if len(pagina) < PAGINA:
                return filas
            desde += PAGINA

    def subir(self, nombre: str, datos: bytes) -> None:
        s, b, _ = self._req("POST", f"/storage/v1/object/{BUCKET}/{nombre}", datos,
                            {"Content-Type": "application/gzip", "x-upsert": "true"})
        if s not in (200, 201):
            raise SystemExit(f"no pude subir el respaldo (HTTP {s}): {b[:160]!r}")

    def listar(self) -> list[str]:
        cuerpo = json.dumps({"prefix": "", "limit": 1000,
                             "sortBy": {"column": "name", "order": "asc"}}).encode()
        s, b, _ = self._req("POST", f"/storage/v1/object/list/{BUCKET}", cuerpo,
                            {"Content-Type": "application/json"})
        if s != 200:
            raise SystemExit(f"no pude listar el bucket (HTTP {s})")
        return [o["name"] for o in json.loads(b)]

    def borrar(self, nombres: list[str]) -> None:
        if not nombres:
            return
        cuerpo = json.dumps({"prefixes": nombres}).encode()
        self._req("DELETE", f"/storage/v1/object/{BUCKET}", cuerpo,
                  {"Content-Type": "application/json"})

    def bajar(self, nombre: str) -> bytes:
        s, b, _ = self._req("GET", f"/storage/v1/object/{BUCKET}/{nombre}")
        if s != 200:
            raise SystemExit(f"no pude descargar {nombre} (HTTP {s})")
        return b

    def upsert(self, tabla: str, filas: list[dict]) -> tuple[int, str]:
        s, b, _ = self._req("POST", f"/rest/v1/{tabla}", json.dumps(filas).encode(),
                            {"Content-Type": "application/json",
                             "Prefer": "resolution=merge-duplicates,return=minimal"})
        return s, b.decode(errors="replace")[:200]


# ── Comandos ─────────────────────────────────────────────────────────────────

def respaldar(sb: Supa) -> None:
    ahora = datetime.now(timezone.utc)
    tablas = tablas_a_respaldar(sb.tablas())
    datos = {t: sb.leer(t) for t in tablas}
    doc = {"formato": 1, "creado_en": ahora.isoformat(), "tablas": datos}
    gz = gzip.compress(json.dumps(doc, ensure_ascii=False, default=str).encode())
    nombre = nombre_respaldo(ahora)
    sb.subir(nombre, gz)
    sobran = a_rotar(sb.listar())
    sb.borrar(sobran)
    total = sum(len(v) for v in datos.values())
    print(f"respaldo {nombre}: {len(tablas)} tablas, {total} filas, "
          f"{len(gz) // 1024} KB; rotados {len(sobran)}")


def descargar(sb: Supa, nombre: str | None, carpeta: str) -> None:
    propios = sorted(n for n in sb.listar() if n.startswith(PREFIJO))
    if not propios:
        raise SystemExit("no hay respaldos en el bucket")
    nombre = nombre or propios[-1]
    os.makedirs(carpeta, exist_ok=True)
    destino = os.path.join(carpeta, nombre)
    with open(destino, "wb") as f:
        f.write(sb.bajar(nombre))
    print(f"guardado en {destino}")


def restaurar(sb: Supa, archivo: str, tablas: list[str] | None, aplicar: bool) -> None:
    with open(archivo, "rb") as f:
        doc = json.loads(gzip.decompress(f.read()))
    datos: dict[str, list[dict]] = doc["tablas"]
    elegidas = [t for t in datos if not tablas or t in tablas]
    print(f"respaldo del {doc['creado_en']}")
    for t in elegidas:
        print(f"  {t}: {len(datos[t])} filas")
    if not aplicar:
        print("simulación: nada escrito. Repite con --aplicar para restaurar.")
        return
    # Las llaves foráneas obligan a un orden; en vez de calcularlo, se reintenta
    # lo que falló hasta que no haya avance.
    pendientes = [t for t in elegidas if datos[t]]
    for _ in range(len(pendientes) + 1):
        fallidas = []
        for t in pendientes:
            errores = [r for lote in lotes(datos[t]) if (r := sb.upsert(t, lote))[0] >= 300]
            if errores:
                fallidas.append((t, errores[0]))
            else:
                print(f"  restaurada {t}")
        if not fallidas or len(fallidas) == len(pendientes):
            for t, (s, msg) in fallidas:
                print(f"  NO se pudo restaurar {t} (HTTP {s}): {msg}", file=sys.stderr)
            return
        pendientes = [t for t, _ in fallidas]


def _cargar_env(ruta: str) -> None:
    for linea in open(ruta, encoding="utf-8"):
        linea = linea.strip()
        if linea and not linea.startswith("#") and "=" in linea:
            k, v = linea.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--env", help="archivo .env con SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("respaldar")
    sub.add_parser("listar")
    d = sub.add_parser("descargar")
    d.add_argument("nombre", nargs="?")
    d.add_argument("--a", default=os.path.expanduser("~/Matix_backups"))
    r = sub.add_parser("restaurar")
    r.add_argument("archivo")
    r.add_argument("--tablas")
    r.add_argument("--aplicar", action="store_true")
    a = p.parse_args()
    if a.env:
        _cargar_env(a.env)
    url, llave = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    if not url or not llave:
        raise SystemExit("faltan SUPABASE_URL o SUPABASE_SERVICE_ROLE_KEY")
    sb = Supa(url, llave)
    if a.cmd == "respaldar":
        respaldar(sb)
    elif a.cmd == "listar":
        print("\n".join(n for n in sb.listar() if n.startswith(PREFIJO)) or "(vacío)")
    elif a.cmd == "descargar":
        descargar(sb, a.nombre, a.a)
    else:
        restaurar(sb, a.archivo, a.tablas.split(",") if a.tablas else None, a.aplicar)


if __name__ == "__main__":
    main()
