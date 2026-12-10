"""Paridad Python ↔ Dart (Plan_Sin_Servidor, Fase 1.3/1.4).

Las fixtures `docs/fixtures/*.json` las corre también `flutter test`
(`app/test/core/fechas_es_test.dart` y `ruta_rapida_test.dart`). Si este test o
el de Dart falla, el port se separó del original. Regenerar con
`uv run python scripts/generar_fixtures_comandos.py`."""
from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

import pytest

from app.matix import clasificador_rapido, fechas_es

_FIX = Path(__file__).resolve().parents[2] / "docs" / "fixtures"
_FECHAS = json.loads((_FIX / "fechas_es.json").read_text(encoding="utf-8"))
_RUTA = json.loads((_FIX / "ruta_rapida.json").read_text(encoding="utf-8"))


def _iso(dt: datetime) -> str:
    return dt.replace(tzinfo=None).isoformat(timespec="seconds")


@pytest.mark.parametrize("caso", _FECHAS["parsear"], ids=lambda c: c["texto"] or "<vacio>")
def test_parsear(caso):
    r = fechas_es.parsear(caso["texto"], datetime.fromisoformat(caso["ahora"]))
    obtenido = None if r is None else {"fecha": _iso(r.dt), "texto_limpio": r.texto_limpio}
    assert obtenido == caso["esperado"]


@pytest.mark.parametrize("caso", _FECHAS["hay_senal_de_fecha"], ids=lambda c: c["texto"])
def test_hay_senal(caso):
    assert fechas_es.hay_senal_de_fecha(caso["texto"]) is caso["esperado"]


@pytest.mark.parametrize("caso", _RUTA["detectar"], ids=lambda c: c["mensaje"][:40] or "<vacio>")
def test_ruta_rapida(caso):
    i = clasificador_rapido.detectar(
        caso["mensaje"],
        hay_imagen=caso["hay_imagen"],
        hay_documento=caso["hay_documento"],
        modo_activo=caso["modo_activo"],
        ahora=datetime.fromisoformat(caso["ahora"]) if caso["ahora"] else None,
    )
    obtenido = None
    if i is not None:
        args = dict(i.args) if i.args else None
        if args and "vence_en" in args:
            args["vence_en"] = _iso(datetime.fromisoformat(args["vence_en"]))
        obtenido = {
            "tipo": i.tipo, "nombre": i.nombre, "args": args,
            "mensaje": i.mensaje, "etiqueta_motivo": i.etiqueta_motivo,
        }
    assert obtenido == caso["esperado"]
