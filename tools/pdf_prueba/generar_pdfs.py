"""PDF INVENTADOS para probar la lectura de PDF de Matix (sin datos reales).

Genera, con PyMuPDF, documentos de mentira de cada tipo (estado de cuenta,
tarjeta en dólares, horario, cronograma, tareas, boleta, apunte, dos columnas,
texto girado, con clave, escaneado, vacío, dañado y muchas páginas) y saca de
cada página los renglones con su posición, como los da el lector del teléfono
(PDFKit `selectionsByLine` / PdfRenderer en Android 15+). Escribe:

  app/test/fixtures/pdf/<caso>.json   renglones por página + lo esperado
  (y los PDF en una carpeta temporal, que no se suben al repo)

Los tests de Dart (`lectura_pdf_fixtures_test.dart`) rearman el texto con
`reconstruirTexto`, lo clasifican y cuentan aciertos por tipo.

Uso:  python -I tools/pdf_prueba/generar_pdfs.py [carpeta_para_los_pdf]
"""

from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

import pymupdf as fitz  # PyMuPDF

RAIZ = Path(__file__).resolve().parents[2]
SALIDA = RAIZ / "app" / "test" / "fixtures" / "pdf"
A4 = (595, 842)


def _pagina(doc: fitz.Document, lineas: list[tuple[float, float, str]], *,
            tam: float = 10, giro: int = 0) -> None:
    p = doc.new_page(width=A4[0], height=A4[1])
    for x, y, t in lineas:
        p.insert_text((x, y), t, fontsize=tam, fontname="helv", rotate=giro)


def _tabla(filas: list[list[str]], xs: list[float], y0: float = 120,
           paso: float = 16) -> list[tuple[float, float, str]]:
    out = []
    for i, fila in enumerate(filas):
        for x, celda in zip(xs, fila):
            if celda:
                out.append((x, y0 + i * paso, celda))
    return out


def estado_cuenta(doc: fitz.Document) -> dict:
    cab = [(40, 50, "BANCO EJEMPLO S.A.A."), (40, 66, "ESTADO DE CUENTA - CUENTA DE AHORROS SOLES"),
           (40, 82, "Periodo: 01/11/2026 al 30/11/2026"), (40, 98, "SALDO ANTERIOR 1,500.00")]
    filas = [["FECHA", "DESCRIPCION", "CARGO/ABONO", "SALDO"],
             ["02/11", "PAGO SERVICIO LUZ", "120.50", "1,379.50"],
             ["05/11", "ABONO TRANSFERENCIA", "2,300.00", "3,679.50"],
             ["08/11", "COMPRA SUPERMERCADO EJEMPLO", "245.90", "3,433.60"],
             ["12/11", "RETIRO CAJERO", "200.00", "3,233.60"],
             ["15/11", "COMPRA FARMACIA EJEMPLO", "38.40", "3,195.20"],
             ["20/11", "DEVOLUCION COMPRA", "45.00", "3,240.20"],
             ["28/11", "PAGO TELEFONIA", "69.90", "3,170.30"]]
    _pagina(doc, cab + _tabla(filas, [40, 100, 380, 480]))
    return {"tipo": "movimientos", "movimientos": 7, "ingresos": 2,
            "montos": [120.50, 2300.00, 245.90, 200.00, 38.40, 45.00, 69.90]}


def tarjeta_dolares(doc: fitz.Document) -> dict:
    cab = [(40, 50, "TARJETA DE CREDITO EJEMPLO"), (40, 66, "ESTADO DE CUENTA EN DOLARES US$")]
    filas = [["F. CONSUMO", "F. PROCESO", "DESCRIPCION", "IMPORTE"],
             ["03 NOV", "04 NOV", "TIENDA ONLINE EJEMPLO", "59.99"],
             ["10 NOV", "11 NOV", "SUSCRIPCION DE PRUEBA", "12.00"],
             ["15 NOV", "16 NOV", "PAGO RECIBIDO GRACIAS", "100.00 CR"],
             ["21 NOV", "22 NOV", "AEROLINEA EJEMPLO", "320.45"]]
    _pagina(doc, cab + _tabla(filas, [40, 110, 180, 470], y0=100))
    return {"tipo": "movimientos", "movimientos": 4, "ingresos": 1, "dolares": True,
            "montos": [59.99, 12.00, 100.00, 320.45]}


def europeo(doc: fitz.Document) -> dict:
    cab = [(40, 50, "MOVIMIENTOS DE LA CUENTA"), (40, 66, "Extracto del mes")]
    filas = [["Fecha", "Concepto", "Importe"],
             ["01.10.2026", "Compra en tienda de prueba", "-1.234,50"],
             ["04.10.2026", "Abono de nomina", "3.100,00"],
             ["09.10.2026", "Recibo de agua", "-45,80"],
             ["18.10.2026", "Pago con tarjeta", "-89,99"]]
    _pagina(doc, cab + _tabla(filas, [40, 130, 450], y0=100))
    return {"tipo": "movimientos", "movimientos": 4, "ingresos": 1,
            "montos": [1234.50, 3100.00, 45.80, 89.99]}


def horario(doc: fitz.Document) -> dict:
    filas = [["Curso", "Dia", "Hora", "Aula"],
             ["Calculo I", "Lunes", "08:00 - 10:00", "A-101"],
             ["Fisica General", "Martes", "10:00 - 12:00", "B-203"],
             ["Programacion", "Miercoles", "14:00 - 16:00", "Lab 3"],
             ["Calculo I", "Jueves", "08:00 - 10:00", "A-101"],
             ["Comunicacion", "Viernes", "16:00 - 18:00", "C-305"]]
    _pagina(doc, [(40, 60, "HORARIO DE CLASES - CICLO 2027-1")] + _tabla(filas, [40, 200, 300, 420], y0=100))
    return {"tipo": "eventos"}


def cronograma(doc: fitz.Document) -> dict:
    lineas = [(40, 60, "CRONOGRAMA DEL CURSO"),
              (40, 90, "Practica calificada 1: 15/03/2027"),
              (40, 106, "Entrega del avance del proyecto: 29/03/2027"),
              (40, 122, "Examen parcial: 12/04/2027"),
              (40, 138, "Practica calificada 2: 03/05/2027"),
              (40, 154, "Examen final: 07/06/2027")]
    _pagina(doc, lineas)
    return {"tipo": "eventos"}


def tareas(doc: fitz.Document) -> dict:
    lineas = [(40, 60, "Pendientes de la semana"),
              (40, 90, "- Comprar utiles para el ciclo"),
              (40, 106, "- Llamar al tecnico de la lavadora"),
              (40, 122, "- Pagar la pension del gimnasio"),
              (40, 138, "- Revisar el informe del proyecto"),
              (40, 154, "- Enviar el CV a la convocatoria")]
    _pagina(doc, lineas)
    return {"tipo": "tareas"}


def boleta(doc: fitz.Document) -> dict:
    lineas = [(40, 50, "COMERCIAL EJEMPLO S.A.C."), (40, 66, "RUC 20100070970"),
              (40, 82, "BOLETA DE VENTA ELECTRONICA B001-000123"),
              (40, 98, "Fecha de emision: 14/11/2026"),
              (40, 130, "1 Producto de prueba"), (400, 130, "25.00"),
              (40, 146, "2 Otro producto"), (400, 146, "18.00"),
              (40, 178, "OP. GRAVADA"), (400, 178, "36.44"),
              (40, 194, "IGV 18%"), (400, 194, "6.56"),
              (40, 210, "IMPORTE TOTAL S/"), (400, 210, "43.00")]
    _pagina(doc, lineas)
    return {"tipo": "recibo", "monto": 43.00}


def apunte(doc: fitz.Document) -> dict:
    texto = ("La fotosintesis es el proceso por el cual las plantas convierten la luz "
             "en energia quimica. Ocurre en los cloroplastos y necesita agua, dioxido "
             "de carbono y luz. El resultado es glucosa y oxigeno.")
    lineas = [(40, 60, "Resumen de biologia")]
    palabras, renglon, y = texto.split(), "", 90
    for w in palabras:
        if len(renglon) + len(w) > 80:
            lineas.append((40, y, renglon.strip())); y += 14; renglon = ""
        renglon += w + " "
    lineas.append((40, y, renglon.strip()))
    _pagina(doc, lineas)
    return {"tipo": "apunte"}


def dos_columnas(doc: fitz.Document) -> dict:
    izq = ["Columna izquierda uno", "sigue la izquierda", "fin de la izquierda"]
    der = ["Columna derecha uno", "sigue la derecha", "fin de la derecha"]
    lineas = [(40, 60, "Boletin informativo de prueba")]
    for i, (a, b) in enumerate(zip(izq, der)):
        lineas += [(40, 100 + i * 14, a), (320, 100 + i * 14, b)]
    _pagina(doc, lineas)
    return {"tipo": "apunte", "renglon": "Columna izquierda uno   Columna derecha uno"}


def girado(doc: fitz.Document) -> dict:
    # Texto escrito de lado (como un PDF apaisado mal girado).
    p = doc.new_page(width=A4[0], height=A4[1])
    textos = ["Lista girada de pendientes", "- Pagar el recibo del agua",
              "- Comprar pan para el desayuno", "- Llamar a la oficina"]
    for i, t in enumerate(textos):
        p.insert_text((100 + i * 16, 100), t, fontsize=10, fontname="helv", rotate=270)
    return {"tipo": "tareas", "girado": True}


def muchas_paginas(doc: fitz.Document) -> dict:
    for n in range(1, 41):
        _pagina(doc, [(40, 60, f"Capitulo {n} del manual de prueba"),
                      (40, 80, "Texto de relleno para medir el limite de paginas.")])
    return {"tipo": "apunte", "paginas": 40}


def vacio(doc: fitz.Document) -> dict:
    doc.new_page(width=A4[0], height=A4[1])
    return {"tipo": "vacio"}


def escaneado(doc: fitz.Document) -> dict:
    # Una página con el estado de cuenta convertido a IMAGEN: sin texto.
    tmp = fitz.open()
    estado_cuenta(tmp)
    pix = tmp[0].get_pixmap(dpi=110)
    p = doc.new_page(width=A4[0], height=A4[1])
    p.insert_image(p.rect, pixmap=pix)
    return {"tipo": "escaneado"}


def mixto(doc: fitz.Document) -> dict:
    tareas(doc)
    escaneado(doc)
    return {"tipo": "tareas", "escaneadas": 1}


CASOS = {
    "estado_cuenta": estado_cuenta, "tarjeta_dolares": tarjeta_dolares,
    "europeo": europeo, "horario": horario, "cronograma": cronograma,
    "tareas": tareas, "boleta": boleta, "apunte": apunte,
    "dos_columnas": dos_columnas, "girado": girado,
    "muchas_paginas": muchas_paginas, "vacio": vacio, "escaneado": escaneado,
    "mixto": mixto,
}


def renglones(pagina: fitz.Page) -> list[list]:
    """Renglones con su caja (x, y desde arriba, ancho, alto), como PDFKit."""
    out = []
    for b in pagina.get_text("dict")["blocks"]:
        for linea in b.get("lines", []):
            t = "".join(s["text"] for s in linea["spans"]).strip()
            if not t:
                continue
            x0, y0, x1, y1 = linea["bbox"]
            out.append([t, round(x0, 1), round(y0, 1), round(x1 - x0, 1), round(y1 - y0, 1)])
    return out


def main() -> None:
    carpeta_pdf = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp(prefix="pdf_prueba_"))
    carpeta_pdf.mkdir(parents=True, exist_ok=True)
    SALIDA.mkdir(parents=True, exist_ok=True)
    for nombre, hacer in CASOS.items():
        doc = fitz.open()
        esperado = hacer(doc)
        ruta = carpeta_pdf / f"{nombre}.pdf"
        doc.save(ruta)
        leido = fitz.open(ruta)
        datos = {"caso": nombre, "esperado": esperado,
                 "paginas": [renglones(p) for p in leido]}
        (SALIDA / f"{nombre}.json").write_text(
            json.dumps(datos, ensure_ascii=False, indent=1), encoding="utf-8")

    # Con clave: el lector debe pedirla y abrir solo con la correcta.
    doc = fitz.open()
    tareas(doc)
    ruta = carpeta_pdf / "con_clave.pdf"
    doc.save(ruta, encryption=fitz.PDF_ENCRYPT_AES_256, user_pw="clave-de-prueba",
             owner_pw="dueno-de-prueba")
    c = fitz.open(ruta)
    assert c.needs_pass and not c.authenticate("mala") and c.authenticate("clave-de-prueba")

    # Dañado: un PDF cortado a la mitad no debe abrir.
    bueno = (carpeta_pdf / "tareas.pdf").read_bytes()
    (carpeta_pdf / "danado.pdf").write_bytes(bueno[: len(bueno) // 3])
    print(f"PDF en {carpeta_pdf}; JSON en {SALIDA}")


if __name__ == "__main__":
    main()
