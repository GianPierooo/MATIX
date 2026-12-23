/// Lo que "Pregúntale a Matix" pinta debajo de una respuesta, además del
/// texto: tarjetas que se pueden tocar, chips para corregir lo dudoso y un
/// Deshacer (docs/Asistente_Sin_IA.md §6).
///
/// Es el contrato entre los comandos (el registro `ComandoMatix` que publica
/// SIN-IA, y hoy `MatixChatLocal`) y la pantalla: el comando arma estos datos
/// y la UI los dibuja igual para todos. Nada aquí sabe de Supabase ni de
/// widgets.
library;

import 'package:flutter/foundation.dart';

import '../../asistente/registro/comando_matix.dart';
import '../providers/navegacion_matix_provider.dart';

/// Una tarjeta tocable bajo la respuesta.
@immutable
sealed class TarjetaAsistente {
  const TarjetaAsistente({this.destino});

  /// Sección que abre al tocarla (null = no navega).
  final SeccionMatix? destino;
}

/// El evento que se creó, movió o encontró.
class TarjetaEvento extends TarjetaAsistente {
  const TarjetaEvento({
    required this.titulo,
    required this.inicio,
    this.id,
    this.fin,
    this.todoElDia = false,
    this.lugar,
    this.enGoogle = false,
    super.destino = SeccionMatix.calendario,
  });

  final String? id;
  final String titulo;

  /// Hora de pared de Lima (como la devuelve `fechas_es`).
  final DateTime inicio;
  final DateTime? fin;
  final bool todoElDia;
  final String? lugar;

  /// Ya quedó también en Google Calendar.
  final bool enGoogle;
}

/// Una lista corta: "lo de mañana", tus pendientes, gastos de la semana.
class TarjetaLista extends TarjetaAsistente {
  const TarjetaLista({
    required this.titulo,
    required this.items,
    this.vacio = 'No hay nada por aquí.',
    this.total,
    super.destino,
  });

  final String titulo;
  final List<ItemTarjeta> items;

  /// Lo que se dice cuando [items] está vacía.
  final String vacio;

  /// Cuántos hay en total si [items] solo muestra una parte.
  final int? total;

  int get resto => (total ?? items.length) - items.length;
}

/// Una fila de [TarjetaLista].
@immutable
class ItemTarjeta {
  const ItemTarjeta({
    required this.texto,
    this.detalle,
    this.atrasado = false,
    this.hecho = false,
  });

  final String texto;

  /// "hoy 5:00 p. m.", "S/ 15.00"...
  final String? detalle;
  final bool atrasado;
  final bool hecho;
}

/// Un gasto o ingreso anotado.
class TarjetaGasto extends TarjetaAsistente {
  const TarjetaGasto({
    required this.monto,
    required this.descripcion,
    this.id,
    this.categoria,
    this.cuenta,
    this.ingreso = false,
    this.moneda = 'S/',
    super.destino = SeccionMatix.finanzas,
  });

  final String? id;
  final double monto;
  final String descripcion;
  final String? categoria;
  final String? cuenta;
  final bool ingreso;
  final String moneda;

  String get montoTexto =>
      '${ingreso ? '+' : '-'}$moneda ${monto.toStringAsFixed(2)}';
}

/// Chip para corregir lo dudoso: se ve [etiqueta] ("5 a. m.") y al tocarlo
/// se manda [mensaje] como si Gian lo hubiera escrito ("mejor a las 5 am").
@immutable
class ChipCorreccion {
  const ChipCorreccion({required this.etiqueta, required this.mensaje});
  final String etiqueta;
  final String mensaje;
}

/// Cómo deshacer lo que hizo el turno. [ejecutar] devuelve la frase que se
/// muestra al terminar ("Listo, lo borré de tu agenda").
@immutable
class DeshacerAccion {
  const DeshacerAccion({
    required this.ejecutar,
    this.etiqueta = 'Deshacer',
    this.partes = const [],
  });
  final String etiqueta;

  /// Si el turno hizo varias cosas, cómo deshacer cada una por su lado.
  final List<DeshacerAccion> partes;
  final Future<String> Function() ejecutar;
}

/// Quita el llamado del inicio ("Oye Matix, ...", "Matix:") para que la
/// frase llegue limpia a los comandos. Si no queda nada, devuelve ''.
String quitarLlamado(String texto) {
  final limpio = texto.trimLeft().replaceFirst(
    RegExp(
      r'^(?:(?:oye|hey|ey|hola|ok|okey)\s*[,.]?\s+)?matix\b\s*[,.:;!]*\s*',
      caseSensitive: false,
    ),
    '',
  );
  return limpio.trim();
}

/// Un tema de ejemplos para la bienvenida.
typedef TemaEjemplos = ({String tema, List<String> frases});

/// Ejemplos de respaldo (cuando el chat no es el local con registro).
const ejemplosAsistente = <TemaEjemplos>[
  (
    tema: 'Agenda',
    frases: [
      'Qué tengo mañana',
      'Recuérdame pagar la luz el viernes a las 9am',
    ],
  ),
  (
    tema: 'Plata',
    frases: ['Gasté 15 en almuerzo con yape', 'Cuánto gasté este mes'],
  ),
  (
    tema: 'Tareas',
    frases: ['Mis pendientes', 'Completa la tarea pagar la luz'],
  ),
];

/// Nombre visible de cada dominio del registro, en el orden en que se
/// muestran. Los dominios internos ('charla', 'extension') no salen.
const _temaDeDominio = <String, String>{
  'agenda': 'Agenda',
  'tareas': 'Tareas',
  'plata': 'Plata',
  'comida': 'Comida',
  'apuntes': 'Apuntes',
};
const _dominiosOcultos = {'charla', 'extension'};

/// Los ejemplos de la bienvenida salen del registro `ComandoMatix`: cada área
/// que conecta sus comandos aparece sola, con sus frases. Solo comandos
/// seguros (nunca se invita a borrar con un toque) y sin frases de plantilla
/// ("restaura la tarea X"). Hasta [porTema] frases por tema.
List<TemaEjemplos> ejemplosDeRegistro(
  RegistroComandos registro, {
  int porTema = 2,
}) {
  final porDominio = <String, List<String>>{};
  final plantilla = RegExp(r'\bX\b');
  for (final c in registro.comandos) {
    if (c.riesgo != Riesgo.segura || _dominiosOcultos.contains(c.dominio)) {
      continue;
    }
    final lista = porDominio.putIfAbsent(c.dominio, () => []);
    for (final e in c.ejemplos) {
      if (lista.length >= porTema) break;
      if (plantilla.hasMatch(e) || lista.contains(e)) continue;
      lista.add(e);
    }
  }
  String tema(String d) =>
      _temaDeDominio[d] ?? '${d[0].toUpperCase()}${d.substring(1)}';
  final orden = [
    for (final d in _temaDeDominio.keys)
      if (porDominio.containsKey(d)) d,
    for (final d in porDominio.keys)
      if (!_temaDeDominio.containsKey(d)) d,
  ];
  return [
    for (final d in orden)
      if (porDominio[d]!.isNotEmpty)
        (
          tema: tema(d),
          frases: [
            for (final f in porDominio[d]!)
              '${f[0].toUpperCase()}${f.substring(1)}',
          ],
        ),
  ];
}
