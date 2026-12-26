/// Rearma los renglones de una página a partir de pedazos de texto con su
/// posición (los del OCR de ML Kit o los del texto de un PDF). Puro.
///
/// El orden en que llegan los pedazos no es el de lectura: ML Kit agrupa por
/// bloques (en una boleta o un estado de cuenta, la columna de fechas sale
/// entera antes que la de montos) y un PDF entrega el texto en el orden en que
/// se dibujó. Aquí se ordenan por altura y luego de izquierda a derecha, de
/// modo que cada fila de una tabla vuelve a quedar en un solo renglón.
library;

import 'dart:math' as math;

/// Un pedazo de texto y su caja, en cualquier unidad (píxeles o puntos), con
/// el origen arriba a la izquierda.
class Fragmento {
  const Fragmento(this.texto, this.x, this.y, this.ancho, this.alto);

  final String texto;
  final double x;
  final double y;
  final double ancho;
  final double alto;

  double get centroY => y + alto / 2;
  double get derecha => x + ancho;
}

/// Giro dominante de la página (0, 90, 180 o 270 grados, horario) según
/// hacia dónde avanza la lectura en cada renglón: el vector que va de la
/// primera palabra a la última. Hacia la derecha es 0; hacia abajo, 90;
/// hacia la izquierda, 180; hacia arriba, 270. Gana la dirección con más
/// votos; sin vectores, 0.
int giroDominante(Iterable<(double, double)> direcciones) {
  final votos = [0, 0, 0, 0];
  for (final (dx, dy) in direcciones) {
    if (dx == 0 && dy == 0) continue;
    if (dx.abs() >= dy.abs()) {
      votos[dx > 0 ? 0 : 2]++;
    } else {
      votos[dy > 0 ? 1 : 3]++;
    }
  }
  var mejor = 0;
  for (var i = 1; i < 4; i++) {
    if (votos[i] > votos[mejor]) mejor = i;
  }
  return mejor * 90;
}

/// Lleva los fragmentos de una página girada [giro] grados a la página
/// derecha, para poder agruparlos en renglones.
List<Fragmento> enderezar(List<Fragmento> fs, int giro) {
  if (giro % 360 == 0) return fs;
  return [
    for (final f in fs)
      switch (giro % 360) {
        // Texto girado 90° horario: lo que se lee de arriba abajo.
        90 => Fragmento(f.texto, f.y, -f.derecha, f.alto, f.ancho),
        180 => Fragmento(f.texto, -f.derecha, -(f.y + f.alto), f.ancho, f.alto),
        _ => Fragmento(f.texto, -(f.y + f.alto), f.x, f.alto, f.ancho),
      },
  ];
}

/// Agrupa en renglones los fragmentos que comparten altura (se solapan en
/// más de la mitad de la más baja) y los une de izquierda a derecha. Entre
/// columnas separadas deja tres espacios, para que una tabla siga
/// leyéndose por columnas.
String reconstruirTexto(List<Fragmento> fragmentos) {
  final fs = [
    for (final f in fragmentos)
      if (f.texto.trim().isNotEmpty && f.alto > 0) f,
  ]..sort((a, b) => a.centroY.compareTo(b.centroY));
  if (fs.isEmpty) return '';

  final renglones = <List<Fragmento>>[];
  for (final f in fs) {
    final ultimo = renglones.isEmpty ? null : renglones.last;
    if (ultimo != null && _mismoRenglon(ultimo, f)) {
      ultimo.add(f);
    } else {
      renglones.add([f]);
    }
  }

  final out = StringBuffer();
  for (final r in renglones) {
    r.sort((a, b) => a.x.compareTo(b.x));
    final b = StringBuffer();
    Fragmento? previo;
    for (final f in r) {
      if (previo != null) {
        final hueco = f.x - previo.derecha;
        final letra = math.max(previo.alto, f.alto) * 0.5;
        b.write(hueco > letra * 3 ? '   ' : ' ');
      }
      b.write(f.texto.trim());
      previo = f;
    }
    out.writeln(b.toString());
  }
  return out.toString().trimRight();
}

bool _mismoRenglon(List<Fragmento> renglon, Fragmento f) {
  final arriba = renglon.map((e) => e.y).reduce(math.min);
  final abajo = renglon.map((e) => e.y + e.alto).reduce(math.max);
  final solape = math.min(abajo, f.y + f.alto) - math.max(arriba, f.y);
  final menor = math.min(abajo - arriba, f.alto);
  return solape > menor * 0.5;
}

/// El texto de una página de PDF a partir de sus renglones con posición.
/// Si casi todos vienen de lado (cajas altas y angostas: texto girado), la
/// posición no ayuda a ordenar y se respeta el orden en que los da el PDF,
/// un renglón por línea; si no, se rearman las filas con [reconstruirTexto].
String textoDePagina(List<Fragmento> fragmentos) {
  final largos = fragmentos.where((f) => f.texto.trim().length >= 3).toList();
  final deLado = largos.where((f) => f.alto > f.ancho * 2).length;
  if (largos.isNotEmpty && deLado * 2 > largos.length) {
    return fragmentos
        .map((f) => f.texto.trim())
        .where((t) => t.isNotEmpty)
        .join('\n');
  }
  return reconstruirTexto(fragmentos);
}

/// ¿El texto sacado de un PDF se puede usar tal cual? No, si viene casi
/// vacío, lleno de símbolos de reemplazo o de códigos `(cid:12)` (fuentes
/// sin mapa de caracteres): entonces la página se lee con el OCR.
bool textoUsable(String texto) {
  final t = texto.trim();
  if (t.length < 15) return false;
  final raros = RegExp(r'[\uFFFD\u0000-\u0008]|\(cid:\d+\)').allMatches(t).length;
  if (raros * 20 > t.length) return false;
  final sinEspacios = t.replaceAll(RegExp(r'\s'), '');
  if (sinEspacios.isEmpty) return false;
  final utiles = RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñü0-9]').allMatches(sinEspacios).length;
  return utiles / sinEspacios.length >= 0.6;
}
