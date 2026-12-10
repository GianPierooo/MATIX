"""Genera las fixtures COMPARTIDAS Python ↔ Dart del parser de fechas y de la
ruta rápida (Plan_Sin_Servidor, Fase 1.3 y 1.4).

La verdad es el Python actual (`fechas_es`, `clasificador_rapido`): este script
corre cada caso y escribe el resultado esperado en `docs/fixtures/*.json`. Los
tests de AMBOS lados (pytest y `flutter test`) leen esas fixtures; si el port a
Dart se separa del Python, falla.

    cd cerebro && uv run python scripts/generar_fixtures_comandos.py

Para añadir un caso: agrégalo aquí, regenera, REVISA el diff del JSON (que el
resultado sea el correcto, no solo el que da Python) y corre ambos tests.
"""
from __future__ import annotations

import json
import sys
from datetime import datetime
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "cerebro"))

from app.matix import clasificador_rapido, fechas_es  # noqa: E402

# Jueves 2-jul-2026 10:00 en Lima (hora de pared, sin zona).
AHORA = "2026-07-02T10:00:00"

FECHAS: list[tuple[str, str]] = [
    # Resuelve
    ("comprar pan manana", AHORA),
    ("mañana a las 3pm", AHORA),
    ("pasado mañana en la noche", AHORA),
    ("hoy en la noche", AHORA),
    ("hoy al mediodia", AHORA),
    ("en 2 semanas", AHORA),
    ("en 3 dias", AHORA),
    ("en 1 dia", AHORA),
    ("recuerdame a las 8pm", AHORA),
    ("a las 15:00", AHORA),
    ("mañana 3 de la tarde", AHORA),
    ("manana en la mañana", AHORA),
    ("hoy 9:30pm", AHORA),
    ("a las 8am", AHORA),
    ("pagar la luz el 15", AHORA),
    ("pagar la luz el 15", "2026-07-20T10:00:00"),
    ("reunion el 3 de agosto", AHORA),
    ("comprar utiles el 2", "2026-12-31T10:00:00"),
    ("el viernes 10am", AHORA),
    ("el viernes 3pm", "2026-07-03T08:00:00"),
    ("el proximo viernes 10am", "2026-07-03T08:00:00"),
    ("comprar pan mañana a las 3pm", AHORA),
    ("Llamar al Banco el Miércoles por la tarde", AHORA),
    ("entregar informe el 31 de diciembre", "2026-12-15T10:00:00"),
    ("el 1 de enero", "2026-12-15T10:00:00"),
    ("a las 12pm", AHORA),
    ("a las 12am", AHORA),
    ("cita 10:30 p.m.", AHORA),
    ("estudiar a las 9 de la noche", AHORA),
    ("gimnasio esta noche", AHORA),
    ("el domingo", AHORA),
    ("el 31", "2026-02-10T10:00:00"),
    ("Pasado Mañana", AHORA),
    ("para el sábado", AHORA),
    ("el 15 de setiembre a las 4pm", AHORA),
    ("hoy a las 9am", AHORA),
    # Delega (None)
    ("a las 3", AHORA),
    ("recuerdame algo mas tarde", AHORA),
    ("nos vemos el finde", AHORA),
    ("hablamos la proxima", AHORA),
    ("todos los lunes revisar correo", AHORA),
    ("cada mañana meditar", AHORA),
    ("esta semana avanzar la tesis", AHORA),
    ("comprar pan", AHORA),
    ("llamar al banco pronto", AHORA),
    ("en la madrugada", AHORA),
    ("cuando pueda paso por ahi", AHORA),
    ("reunion en un rato", AHORA),
    ("", AHORA),
    ("   ", AHORA),
    ("el lunes o el martes", AHORA),
    ("el lunes o el martes 3pm", AHORA),
    ("a las 3pm o a las 5pm", AHORA),
    ("manana o pasado manana", AHORA),
    ("el 15 o el 20", AHORA),
    ("el lunes y el martes", AHORA),
    ("hoy o manana", AHORA),
    ("reunion a las 3pm y a las 6pm", AHORA),
    ("manana y el viernes", AHORA),
    ("a las 99pm", AHORA),
    ("a las 13pm", AHORA),
    ("el 3 de enero o el 5 de enero", AHORA),
    ("a las 10 o a las 11 de la manana", AHORA),
    ("manana temprano o el jueves", AHORA),
    ("el lunes 3pm o manana", AHORA),
    ("hoy a las 3pm y manana a las 4pm", AHORA),
    ("el 15 a las 3pm o a las 5pm", AHORA),
    ("manana o", AHORA),
    ("a las 0am", AHORA),
    ("el 00", AHORA),
    ("el 31 de febrero", AHORA),
    ("a la medianoche", AHORA),
    ("el 29 de febrero", "2026-01-10T10:00:00"),
    ("hoy a las 8am", AHORA),
    ("crea tarea llamar mañana a las 5", AHORA),
]

SENAL: list[str] = [
    "a las 3", "mañana", "el 15", "mas tarde", "cada lunes", "comprar pan",
    "llamar a mama", "revisar el correo", "a las 5", "en 3 dias", "10:30",
    "3pm", "el 4 de mayo", "por la tarde", "algún día",
]

# (mensaje, ahora | None, hay_imagen, hay_documento, modo_activo)
RUTA: list[tuple[str, str | None, bool, bool, str | None]] = [
    ("hola", None, False, False, None),
    ("HOLA!", None, False, False, None),
    ("¡Hola!", None, False, False, None),
    ("buenos días", None, False, False, None),
    ("gracias", None, False, False, None),
    ("ok", None, False, False, None),
    ("hola, ¿qué tal?", None, False, False, None),
    ("hola agrega una tarea de comprar pan", None, False, False, None),
    ("anota: la idea del bot de bolsa", None, False, False, None),
    ("anota probar una hipótesis", None, False, False, None),
    ("apunta probar una hipótesis", None, False, False, None),
    ("anotame probar una hipótesis", None, False, False, None),
    ("apúntame probar una hipótesis", None, False, False, None),
    ("toma nota de probar una hipótesis", None, False, False, None),
    ("guarda esto: probar una hipótesis", None, False, False, None),
    ("nota: probar una hipótesis", None, False, False, None),
    ("anota llamar a juan", None, False, False, None),
    ("anota comprar pan integral", None, False, False, None),
    ("anota la reunión mañana 10am", None, False, False, None),
    ("anota el examen el viernes", None, False, False, None),
    ("anota cita 14:00", None, False, False, None),
    ("anota: " + "contenido " * 50, None, False, False, None),
    ("anota", None, False, False, None),
    ("anota:", None, False, False, None),
    ("Anota: Idea para el TFG. Revisar luego", None, False, False, None),
    ("crea una tarea de comprar pan", None, False, False, None),
    ("agrega una tarea: pasear al perro", None, False, False, None),
    ("añade tarea revisar el correo", None, False, False, None),
    ("pon una tarea de pasar al supermercado", None, False, False, None),
    ("nueva tarea: ordenar el escritorio", None, False, False, None),
    ("recuérdame pasar por la farmacia", None, False, False, None),
    ("crea una tarea de comprar pan mañana", None, False, False, None),
    ("recuérdame llamar al banco el viernes", None, False, False, None),
    ("agrega tarea: entregar informe a las 10am", None, False, False, None),
    ("nueva tarea: cita el 15 de marzo", None, False, False, None),
    ("recuérdame llamar al banco mañana a las 3pm", AHORA, False, False, None),
    ("recuérdame llamar al banco a las 3", AHORA, False, False, None),
    ("crea una tarea de comprar pan", AHORA, False, False, None),
    ("crea tarea estudiar cálculo mañana a las 5", AHORA, False, False, None),
    ("crea tarea estudiar cálculo mañana a las 5pm", AHORA, False, False, None),
    ("Créame una tarea: Pagar la luz el 15", AHORA, False, False, None),
    ("agenda tarea dentista el viernes en la tarde", AHORA, False, False, None),
    ("recuerdame que tengo que llamar a mamá hoy en la noche", AHORA, False, False, None),
    ("recuérdame regar las plantas cada lunes", AHORA, False, False, None),
    ("qué tareas tengo hoy", AHORA, False, False, None),
    ("mis pendientes", AHORA, False, False, None),
    ("qué tareas tengo esta semana", AHORA, False, False, None),
    ("qué tengo hoy", AHORA, False, False, None),
    ("qué tareas tengo del curso de cálculo", AHORA, False, False, None),
    ("qué tareas tengo hoy de prioridad alta", AHORA, False, False, None),
    ("qué eventos tengo hoy", AHORA, False, False, None),
    ("qué tareas tengo hoy", None, False, False, None),
    ("que tareas tengo", AHORA, False, False, None),
    ("tareas pendientes", AHORA, False, False, None),
    ("que pendientes tengo", AHORA, False, False, None),
    ("mis tareas de manana", AHORA, False, False, None),
    ("que tareas hay hoy", AHORA, False, False, None),
    ("que tengo que hacer manana", AHORA, False, False, None),
    ("que tareas tengo pendientes con juan", AHORA, False, False, None),
    ("cuales son mis tareas de hoy", AHORA, False, False, None),
    ("que tareas tengo hoy y manana", AHORA, False, False, None),
    ("anota: la idea", None, True, False, None),
    ("hola", None, True, False, None),
    ("anota: la idea", None, False, True, None),
    ("hola", None, False, False, "tesis"),
    ("anota: la idea", None, False, False, "estudio"),
    ("hola", None, False, False, "motivacion"),
    ("", None, False, False, None),
    ("   ", None, False, False, None),
    ("¿qué tengo hoy?", None, False, False, None),
    ("explícame las matrices", None, False, False, None),
    ("anota la idea y crea una tarea de revisarla mañana", None, False, False, None),
]


def _iso(dt: datetime) -> str:
    return dt.replace(tzinfo=None).isoformat(timespec="seconds")


def generar_fechas() -> dict:
    casos = []
    for texto, ahora in FECHAS:
        r = fechas_es.parsear(texto, datetime.fromisoformat(ahora))
        casos.append({
            "texto": texto,
            "ahora": ahora,
            "esperado": None if r is None else {
                "fecha": _iso(r.dt), "texto_limpio": r.texto_limpio,
            },
        })
    senal = [{"texto": t, "esperado": fechas_es.hay_senal_de_fecha(t)} for t in SENAL]
    return {
        "_doc": "Generado por cerebro/scripts/generar_fixtures_comandos.py. "
                "Fechas en hora de pared de Lima, sin zona. esperado=null: delega/no adivina.",
        "parsear": casos,
        "hay_senal_de_fecha": senal,
    }


def generar_ruta() -> dict:
    casos = []
    for msg, ahora, img, doc, modo in RUTA:
        i = clasificador_rapido.detectar(
            msg, hay_imagen=img, hay_documento=doc, modo_activo=modo,
            ahora=datetime.fromisoformat(ahora) if ahora else None,
        )
        esperado = None
        if i is not None:
            args = dict(i.args) if i.args else None
            if args and "vence_en" in args:
                args["vence_en"] = _iso(datetime.fromisoformat(args["vence_en"]))
            esperado = {
                "tipo": i.tipo, "nombre": i.nombre, "args": args,
                "mensaje": i.mensaje, "etiqueta_motivo": i.etiqueta_motivo,
            }
        casos.append({
            "mensaje": msg, "ahora": ahora, "hay_imagen": img,
            "hay_documento": doc, "modo_activo": modo, "esperado": esperado,
        })
    return {
        "_doc": "Generado por cerebro/scripts/generar_fixtures_comandos.py. "
                "esperado=null: no es ruta rápida (antes iba al LLM).",
        "detectar": casos,
    }


def main() -> None:
    destino = RAIZ / "docs" / "fixtures"
    destino.mkdir(parents=True, exist_ok=True)
    for nombre, datos in (("fechas_es.json", generar_fechas()),
                          ("ruta_rapida.json", generar_ruta())):
        (destino / nombre).write_text(
            json.dumps(datos, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print("escrito", destino / nombre)


if __name__ == "__main__":
    main()
