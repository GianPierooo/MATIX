import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../widgets/matix_personaje.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../sueno/application/recuperar_sueno.dart' show primeroDe;
import '../../sueno/domain/recuperar_sueno.dart' show PrimeroManana;
import '../application/ambientes_cama.dart';
import '../application/conversacion_cama.dart';
import '../application/puertos_cama.dart';
import '../data/lo_aprendido_cama.dart';
import '../domain/aprendizaje_cama.dart';
import '../domain/frases_cama.dart';
import '../domain/pantalla_cama.dart';
import 'lo_aprendido_screen.dart';

/// Tonos cálidos sobre negro puro: no encandilan de noche.
const _ambar = Color(0xFFFFB067);
const _ambarSuave = Color(0xFFE8A86A);
const _tenue = Color(0xFF9C7A58);

/// Lo primero de mañana (evento con hora), o null.
final primeroMananaCamaProvider = FutureProvider.autoDispose<PrimeroManana?>((
  ref,
) async {
  try {
    final eventos = await ref.watch(eventosProvider.future);
    final p = ahoraLima();
    final manana = DateTime(p.year, p.month, p.day + 1);
    return primeroDe(eventosDelDia(eventos, manana));
  } catch (_) {
    return null;
  }
});

/// La hora de Lima "de pared" (se cambia en las pruebas).
final relojCamaProvider = Provider<DateTime Function()>((_) => ahoraLima);

/// Hasta 3 cosas que sueles pedir a esta hora.
final sugerenciasCamaProvider = Provider.autoDispose<List<Habito>>((ref) {
  final prefs = ref.watch(prefsCamaProvider).valueOrNull;
  if (prefs != null && !prefs.aprender) return const [];
  final l = ref.watch(loAprendidoCamaProvider).valueOrNull ?? const [];
  return sugerenciasCama(l, ref.watch(relojCamaProvider)());
});

void abrirModoCama(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => const ModoCamaScreen(),
  ),
);

/// Modo cama: negro puro, letras grandes, Matix tenue, la hora y lo primero
/// de mañana. Un toque en cualquier parte y conversas por turnos.
class ModoCamaScreen extends ConsumerStatefulWidget {
  const ModoCamaScreen({super.key});

  @override
  ConsumerState<ModoCamaScreen> createState() => _ModoCamaScreenState();
}

class _ModoCamaScreenState extends ConsumerState<ModoCamaScreen> {
  Timer? _minuto;
  Timer? _atenuar;
  DateTime _ultimoToque = DateTime.now();
  bool _atenuado = false;

  DateTime get _ahora => ref.read(relojCamaProvider)();

  @override
  void initState() {
    super.initState();
    _pantalla(true);
    _minuto = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    _programarAtenuar();
  }

  @override
  void dispose() {
    _minuto?.cancel();
    _atenuar?.cancel();
    _pantalla(false);
    super.dispose();
  }

  /// Pantalla encendida y sin barras solo mientras el modo está abierto.
  void _pantalla(bool abierto) {
    unawaited(
      (abierto ? WakelockPlus.enable() : WakelockPlus.disable()).catchError(
        (Object _) {},
      ),
    );
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        abierto ? SystemUiMode.immersiveSticky : SystemUiMode.manual,
        overlays: abierto ? null : SystemUiOverlay.values,
      ).catchError((Object _) {}),
    );
  }

  void _programarAtenuar() {
    _atenuar?.cancel();
    _atenuar = Timer(kAtenuarTras, () {
      if (mounted) setState(() => _atenuado = true);
    });
  }

  /// true si el toque solo despertó la pantalla.
  bool _despertar(ConversacionCama c) {
    final dormida = _atenuado || c.estado.value.oscuro;
    _ultimoToque = DateTime.now();
    _programarAtenuar();
    if (dormida) {
      setState(() => _atenuado = false);
      c.despertar();
    }
    return dormida;
  }

  void _toque(ConversacionCama c) {
    if (_despertar(c)) return;
    unawaited(c.tocar());
  }

  void _pedir(ConversacionCama c, String frase) {
    _despertar(c);
    unawaited(c.pedir(frase));
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(conversacionCamaProvider);
    final prefs = ref.watch(prefsCamaProvider).valueOrNull ?? const PrefsCama();
    final primero = ref.watch(primeroMananaCamaProvider).valueOrNull;
    final sugerencias = ref.watch(sugerenciasCamaProvider);
    final ahora = _ahora;
    final mover = desplazamientoCama(ahora.minute);

    return Scaffold(
      backgroundColor: Colors.black,
      body: ValueListenableBuilder<EstadoCama>(
        valueListenable: c.estado,
        builder: (context, e, _) {
          final brillo = brilloCama(
            dormido: e.oscuro,
            conversando: e.activa,
            sinTocar: _atenuado
                ? kAtenuarTras
                : DateTime.now().difference(_ultimoToque),
          );
          Widget contenido = _Contenido(
            estado: e,
            ahora: ahora,
            primero: primero,
            sugerencias: e.oscuro ? const [] : sugerencias,
            mostrarPlata: prefs.mostrarPlata,
            alPedir: (f) => _pedir(c, f),
          );
          contenido = Transform.translate(offset: mover, child: contenido);
          if (prefs.espejo) {
            contenido = Transform.flip(flipX: true, child: contenido);
          }
          if (prefs.girar) {
            contenido = RotatedBox(quarterTurns: 2, child: contenido);
          }
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toque(c),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedOpacity(
                    opacity: brillo,
                    duration: const Duration(milliseconds: 900),
                    child: SafeArea(child: contenido),
                  ),
                ),
                if (!e.oscuro)
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Opacity(
                        opacity: brillo < 1 ? 0.25 : 0.6,
                        child: IconButton(
                          tooltip: 'Ajustes del Modo cama',
                          icon: const Icon(Icons.tune, color: _tenue),
                          onPressed: () {
                            _despertar(c);
                            unawaited(_ajustes(context, c));
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _ajustes(BuildContext context, ConversacionCama c) async {
    await c.cortar();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF15110D),
      builder: (_) => const _AjustesCama(),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({
    required this.estado,
    required this.ahora,
    required this.primero,
    required this.sugerencias,
    required this.mostrarPlata,
    required this.alPedir,
  });

  final EstadoCama estado;
  final DateTime ahora;
  final PrimeroManana? primero;
  final List<Habito> sugerencias;
  final bool mostrarPlata;
  final void Function(String) alPedir;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final horizontal = box.maxWidth > box.maxHeight;
        final corto = horizontal ? box.maxHeight : box.maxWidth;
        final reloj = _Reloj(ahora: ahora, primero: primero, tam: corto);
        final charla = _Charla(
          estado: estado,
          mostrarPlata: mostrarPlata,
          tam: corto,
        );
        final sug = sugerencias.isEmpty
            ? const SizedBox.shrink()
            : _Sugerencias(lista: sugerencias, alPedir: alPedir);
        if (horizontal) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(32, 20, 56, 20),
            child: Row(
              children: [
                Expanded(flex: 5, child: Center(child: reloj)),
                const SizedBox(width: 24),
                Expanded(
                  flex: 6,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [sug, const SizedBox(height: 12), charla],
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
          child: Column(
            children: [
              sug,
              const Spacer(),
              reloj,
              const Spacer(),
              charla,
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}

class _Reloj extends StatelessWidget {
  const _Reloj({required this.ahora, required this.primero, required this.tam});

  final DateTime ahora;
  final PrimeroManana? primero;
  final double tam;

  @override
  Widget build(BuildContext context) {
    final h = horaGrande(ahora);
    final p = primero;
    final String? manana;
    if (p == null) {
      manana = null;
    } else {
      final hp = horaGrande(
        p.inicio.toUtc().subtract(const Duration(hours: 5)),
      );
      manana =
          'Mañana ${hp.hora.replaceAll(':00', '')} ${hp.ampm} · ${p.titulo}';
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                h.hora,
                style: TextStyle(
                  color: _ambar,
                  fontSize: tam * 0.26,
                  fontWeight: FontWeight.w300,
                  height: 1,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                h.ampm,
                style: TextStyle(color: _tenue, fontSize: tam * 0.07),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          fechaCama(ahora),
          style: TextStyle(color: _tenue, fontSize: tam * 0.055),
        ),
        if (manana != null) ...[
          const SizedBox(height: 14),
          Text(
            manana,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _ambarSuave, fontSize: tam * 0.055),
          ),
        ],
      ],
    );
  }
}

class _Charla extends StatelessWidget {
  const _Charla({
    required this.estado,
    required this.mostrarPlata,
    required this.tam,
  });

  final EstadoCama estado;
  final bool mostrarPlata;
  final double tam;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    final fase = switch (e.fase) {
      FaseCama.escuchando => 'Te escucho...',
      FaseCama.pensando => 'Un momento...',
      FaseCama.hablando || FaseCama.reposo => null,
    };
    String plata(String t) => mostrarPlata ? t : ocultarPlata(t);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: e.activa ? 0.7 : 0.35,
          child: MatixPersonaje(
            size: tam * 0.16,
            gesto: switch (e.fase) {
              FaseCama.escuchando => GestoMatix.sorpresa,
              FaseCama.pensando => GestoMatix.piensa,
              FaseCama.hablando => GestoMatix.normal,
              FaseCama.reposo => GestoMatix.duerme,
            },
          ),
        ),
        const SizedBox(height: 12),
        if (fase != null)
          Text(
            fase,
            style: TextStyle(color: _tenue, fontSize: tam * 0.05),
          ),
        if (e.dijiste.isNotEmpty && e.activa)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              plata(e.dijiste),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _tenue, fontSize: tam * 0.05),
            ),
          ),
        if (e.matix.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              plata(e.matix),
              textAlign: TextAlign.center,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _ambarSuave,
                fontSize: tam * 0.068,
                height: 1.25,
              ),
            ),
          ),
      ],
    );
  }
}

class _Sugerencias extends StatelessWidget {
  const _Sugerencias({required this.lista, required this.alPedir});

  final List<Habito> lista;
  final void Function(String) alPedir;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final h in lista)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: _ambarSuave,
              side: const BorderSide(color: _tenue),
              shape: const StadiumBorder(),
            ),
            onPressed: () => alPedir(h.texto),
            child: Text(h.texto, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
    );
  }
}

class _AjustesCama extends ConsumerWidget {
  const _AjustesCama();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsCamaProvider).valueOrNull ?? const PrefsCama();
    final ambientes = ref.watch(ambientesCamaProvider);
    Future<void> g(PrefsCama p) =>
        ref.read(prefsCamaProvider.notifier).guardar(p);
    const t = TextStyle(color: _ambarSuave);
    const s = TextStyle(color: _tenue);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: const Text('Espejo', style: t),
              subtitle: const Text(
                'Para proyectar en el techo: la imagen al revés.',
                style: s,
              ),
              value: prefs.espejo,
              onChanged: (v) => g(prefs.copyWith(espejo: v)),
            ),
            SwitchListTile(
              title: const Text('Girar 180°', style: t),
              value: prefs.girar,
              onChanged: (v) => g(prefs.copyWith(girar: v)),
            ),
            SwitchListTile(
              title: const Text('Mostrar la plata', style: t),
              subtitle: const Text(
                'Apagado, los montos se ven como S/ •••.',
                style: s,
              ),
              value: prefs.mostrarPlata,
              onChanged: (v) => g(prefs.copyWith(mostrarPlata: v)),
            ),
            SwitchListTile(
              title: const Text('Aprender de lo que me pides', style: t),
              subtitle: const Text(
                'Solo en este teléfono, para sugerirte lo de siempre.',
                style: s,
              ),
              value: prefs.aprender,
              onChanged: (v) => g(prefs.copyWith(aprender: v)),
            ),
            ListTile(
              leading: const Icon(Icons.psychology_outlined, color: _tenue),
              title: const Text('Lo que aprendí de ti', style: t),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const LoAprendidoScreen(),
                ),
              ),
            ),
            for (final a in ambientes)
              ListTile(
                leading: const Icon(Icons.graphic_eq, color: _tenue),
                title: Text(a.nombre, style: t),
                onTap: a.tocar,
              ),
            ListTile(
              leading: const Icon(Icons.close, color: _tenue),
              title: const Text('Salir del Modo cama', style: t),
              onTap: () {
                Navigator.of(context)
                  ..pop()
                  ..pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}
