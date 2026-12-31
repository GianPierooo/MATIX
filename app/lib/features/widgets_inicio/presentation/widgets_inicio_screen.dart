import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

import '../../../core/plataforma.dart';
import '../application/widgets_matix.dart' show kWidgetsIos;

/// Un widget de pantalla de inicio que se ofrece en la app.
class WidgetOfrecido {
  const WidgetOfrecido({
    required this.nombre,
    required this.para,
    required this.proveedor,
    required this.icono,
    this.imprescindible = false,
  });

  final String nombre;

  /// Qué hace, en una línea.
  final String para;

  /// Clase AppWidgetProvider de Android (`dev.matix.matix.<proveedor>`).
  final String proveedor;
  final IconData icono;
  final bool imprescindible;
}

/// Los widgets en el orden recomendado (docs/Widgets.md §6): primero los que
/// se usan todos los días.
const kWidgetsOfrecidos = [
  WidgetOfrecido(
    nombre: 'Siguiente',
    para:
        'Lo que toca ahora con cuenta regresiva. Hecho, Posponer y Siguiente.',
    proveedor: 'ProximoWidgetProvider',
    icono: Icons.timer_outlined,
    imprescindible: true,
  ),
  WidgetOfrecido(
    nombre: 'Calendario',
    para:
        'Tu mes con puntos por día y lo urgente con Hecho. Toca un día para verlo.',
    proveedor: 'CalendarioWidgetProvider',
    icono: Icons.calendar_month_outlined,
    imprescindible: true,
  ),
  WidgetOfrecido(
    nombre: 'Sueño',
    para: 'Me voy a dormir, Ya estoy despierto y a qué hora te dormiste.',
    proveedor: 'SuenoWidgetProvider',
    icono: Icons.bedtime_outlined,
    imprescindible: true,
  ),
  WidgetOfrecido(
    nombre: 'Hoy',
    para:
        'Tu día de un vistazo, con lo importante arriba y Hecho en cada tarea.',
    proveedor: 'HoyWidgetProvider',
    icono: Icons.today_outlined,
    imprescindible: true,
  ),
  WidgetOfrecido(
    nombre: 'Anotar',
    para: 'Una tarea, un gasto, agua o por voz en dos toques.',
    proveedor: 'AnotarWidgetProvider',
    icono: Icons.add_circle_outline,
  ),
  WidgetOfrecido(
    nombre: 'Plata',
    para: 'Cuánto puedes gastar hoy y tu próximo pago con Ya pagué.',
    proveedor: 'PlataWidgetProvider',
    icono: Icons.account_balance_wallet_outlined,
  ),
  WidgetOfrecido(
    nombre: 'Agua y comida',
    para: 'Tu agua y tu comida de hoy, con +1 vaso.',
    proveedor: 'AguaWidgetProvider',
    icono: Icons.water_drop_outlined,
  ),
  WidgetOfrecido(
    nombre: 'Entreno',
    para: 'Lo que toca entrenar hoy, tu racha y tu semana.',
    proveedor: 'EntrenoWidgetProvider',
    icono: Icons.fitness_center_outlined,
  ),
  WidgetOfrecido(
    nombre: 'Meta',
    para: 'Tu meta más atrasada, con Hoy sí.',
    proveedor: 'MetaWidgetProvider',
    icono: Icons.flag_outlined,
  ),
  WidgetOfrecido(
    nombre: 'Pregúntale a Matix',
    para: 'Una barra para escribirle o hablarle a Matix.',
    proveedor: 'PreguntaWidgetProvider',
    icono: Icons.chat_bubble_outline,
  ),
];

/// Ajustes > Widgets de inicio: cada widget con "Poner en inicio". En Android
/// pide al launcher que lo agregue (el launcher muestra su propia ventana para
/// confirmar). En el iPhone no se puede desde la app: se explica cómo.
class WidgetsInicioScreen extends StatefulWidget {
  const WidgetsInicioScreen({super.key});

  @override
  State<WidgetsInicioScreen> createState() => _WidgetsInicioScreenState();
}

class _WidgetsInicioScreenState extends State<WidgetsInicioScreen> {
  bool? _sePuede;

  @override
  void initState() {
    super.initState();
    if (esAndroid) {
      HomeWidget.isRequestPinWidgetSupported()
          .then((v) => mounted ? setState(() => _sePuede = v ?? false) : null)
          .catchError((Object _) {
            if (mounted) setState(() => _sePuede = false);
          });
    } else {
      _sePuede = false;
    }
  }

  Future<void> _poner(WidgetOfrecido w) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: 'dev.matix.matix.${w.proveedor}',
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Tu teléfono no me dejó ponerlo. Mantén presionada la pantalla de '
            'inicio, toca Widgets y busca Matix · ${w.nombre}.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final ayuda = esIos
        ? (kWidgetsIos
              ? 'En el iPhone: mantén presionada la pantalla de inicio, toca '
                    'Editar, Agregar widget y busca Matix.'
              : 'Los widgets del iPhone todavía están apagados: falta un paso '
                    'en la cuenta de Apple.')
        : _sePuede == false
        ? 'Tu launcher no deja ponerlos desde la app. Mantén presionada la '
              'pantalla de inicio, toca Widgets y busca Matix.'
        : 'Toca Poner y confirma en la ventana de tu teléfono. Después lo '
              'puedes mover y cambiar de tamaño.';
    return Scaffold(
      appBar: AppBar(title: const Text('Widgets de inicio')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(ayuda, style: t.textTheme.bodyMedium),
          ),
          for (final w in kWidgetsOfrecidos)
            ListTile(
              leading: Icon(w.icono),
              title: Text(
                w.imprescindible ? '${w.nombre} · recomendado' : w.nombre,
              ),
              subtitle: Text(w.para),
              trailing: esAndroid && _sePuede == true
                  ? FilledButton.tonal(
                      onPressed: () => _poner(w),
                      child: const Text('Poner'),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}
