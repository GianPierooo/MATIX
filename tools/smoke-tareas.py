"""Smoke test de TAREAS contra Supabase REAL, como la app: PostgREST con la
anon key (Plan_Sin_Servidor, Fase 1.2). Crea tareas `__smoke_tareas`, prueba
CRUD + RPC (completar con repetición, reabrir, papelera, permanente) y las
BORRA al final pase lo que pase.

    python tools/smoke-tareas.py

La anon key se pide a la Management API con el token de
tools/.env.prod.local (GITIGNORED) y vive solo en memoria: nunca se imprime.
"""
from __future__ import annotations

import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

ENV = Path(__file__).with_name(".env.prod.local")
TITULO = "__smoke_tareas"


def _env() -> dict[str, str]:
    out = {}
    for linea in ENV.read_text(encoding="utf-8").splitlines():
        if "=" in linea and not linea.lstrip().startswith("#"):
            k, v = linea.split("=", 1)
            out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def _req(url, method="GET", body=None, headers=None):
    r = urllib.request.Request(
        url, method=method, headers=headers or {},
        data=None if body is None else json.dumps(body).encode())
    with urllib.request.urlopen(r) as resp:
        texto = resp.read().decode()
        return resp.status, (json.loads(texto) if texto else None)


def main() -> int:
    env = _env()
    ref, tok = env["SUPABASE_PROJECT_REF"], env["SUPABASE_ACCESS_TOKEN"]
    _, llaves = _req(f"https://api.supabase.com/v1/projects/{ref}/api-keys",
                     headers={"Authorization": f"Bearer {tok}", "User-Agent": "matix-tools"})
    anon = next(k["api_key"] for k in llaves if k["name"] == "anon")
    base = f"https://{ref}.supabase.co/rest/v1"
    h = {"apikey": anon, "Authorization": f"Bearer {anon}",
         "Content-Type": "application/json", "Prefer": "return=representation"}
    fallas = 0

    def ok(nombre: str, cond: bool) -> None:
        nonlocal fallas
        fallas += 0 if cond else 1
        print("OK   " if cond else "FALLA", nombre)

    def rpc(nombre: str, tid: str):
        return _req(f"{base}/rpc/{nombre}", "POST", {"p_id": tid}, h)[1]

    try:
        s, f = _req(f"{base}/tareas", "POST", {
            "titulo": TITULO, "prioridad": "media", "repeticion": "diaria",
            "vence_en": "2030-01-01T14:00:00Z"}, h)
        tid = f[0]["id"]
        ok("insert como anon", s == 201)
        s, _ = _req(f"{base}/tareas?id=eq.{tid}", "PATCH", {"nota": "smoke"}, h)
        ok("update como anon", s == 200)
        r = rpc("completar_tarea", tid)
        ok("rpc completar_tarea", r["tarea"]["completada"] and r["repetida"])
        _, f = _req(f"{base}/tareas?titulo=eq.{TITULO}&completada=is.false&select=vence_en", headers=h)
        ok("la repetición creó la siguiente (+1 día)",
           len(f) == 1 and f[0]["vence_en"].startswith("2030-01-02"))
        ok("rpc reabrir_tarea", not rpc("reabrir_tarea", tid)["tarea"]["completada"])
        s, _ = _req(f"{base}/subtareas", "POST", {"tarea_id": tid, "titulo": "s"}, h)
        ok("subtarea como anon", s == 201)
        ok("rpc eliminar_tarea", rpc("eliminar_tarea", tid)["tarea"]["eliminado_en"] is not None)
        _, f = _req(f"{base}/tareas?eliminado_en=not.is.null&id=eq.{tid}&select=id", headers=h)
        ok("aparece en la papelera", len(f) == 1)
        ok("rpc restaurar_tarea", rpc("restaurar_tarea", tid)["tarea"]["eliminado_en"] is None)
        ok("permanente NO borra una tarea viva", rpc("borrar_tarea_permanente", tid) is False)
        n = _req(f"{base}/rpc/archivar_tareas", "POST", {"p_ids": [tid]}, h)[1]
        ok("rpc archivar_tareas (0065)", n == 1)
        _, f = _req(f"{base}/tareas?id=eq.{tid}&eliminado_en=is.null&archivada_en=is.null&select=id", headers=h)
        ok("archivada no sale en la lista", f == [])
        n = _req(f"{base}/rpc/desarchivar_tareas", "POST", {"p_ids": [tid]}, h)[1]
        ok("rpc desarchivar_tareas (deshacer)", n == 1)
        try:
            rpc("eliminar_tarea", "00000000-0000-0000-0000-000000000000")
            ok("id inexistente da 404", False)
        except urllib.error.HTTPError as e:
            ok("id inexistente da 404", e.code == 404)
        _, f = _req(f"{base}/categorias?select=id,nombre,color&order=nombre", headers=h)
        ok(f"selectores: categorias ({len(f)})", isinstance(f, list))
        _, f = _req(f"{base}/proyectos?select=id,nombre,estado,color"
                    "&order=prioridad.nullslast,creado_en.desc", headers=h)
        ok(f"selectores: proyectos ({len(f)})", isinstance(f, list))
    finally:
        _, f = _req(f"{base}/tareas?titulo=eq.{TITULO}&select=id", headers=h)
        for x in f:
            rpc("eliminar_tarea", x["id"])
            rpc("borrar_tarea_permanente", x["id"])
        _, f = _req(f"{base}/tareas?titulo=eq.{TITULO}&select=id", headers=h)
        ok("limpieza: 0 filas de prueba", f == [])
    print("PASA" if fallas == 0 else f"{fallas} FALLAS")
    return 1 if fallas else 0


if __name__ == "__main__":
    sys.exit(main())
