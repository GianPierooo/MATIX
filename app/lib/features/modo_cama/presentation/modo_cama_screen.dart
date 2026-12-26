import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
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
import 'matix_vivo.dart';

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

  bool _precargado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Matix no puede faltar en el primer cuadro: sus imágenes van antes.
    if (_precargado) return;
    _precargado = true;
    for (final g in gestosCama) {
      unawaited(
        precacheImage(
          AssetImage(g.asset),
          context,
          onError: (_, _) {},
        ).catchError((Object _) {}),
      );
    }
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
            // Las sugerencias son para empezar: no se muestran mientras conversa.
            sugerencias: e.oscuro || e.activa ? const [] : sugerencias,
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
        final sug = sugerencias.isEmpty
            ? const SizedBox.shrink()
            : _Sugerencias(
                lista: sugerencias,
                alPedir: alPedir,
                letra: horizontal ? box.maxHeight * 0.05 : 15,
              );
        if (horizontal) {
          // Pensado para leerse a 2-2,5 m en un techo: todo grande.
          final h = box.maxHeight;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              h * 0.06,
              h * 0.05,
              h * 0.12,
              h * 0.05,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: _Reloj(
                    ahora: ahora,
                    primero: primero,
                    hora: h * 0.25,
                    letra: h * 0.075,
                  ),
                ),
                SizedBox(width: h * 0.04),
                _MatixConNombre(
                  fase: estado.fase,
                  size: h * 0.62,
                  letra: h * 0.055,
                ),
                SizedBox(width: h * 0.04),
                Expanded(
                  flex: 5,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      sug,
                      SizedBox(height: h * 0.04),
                      _Charla(
                        estado: estado,
                        mostrarPlata: mostrarPlata,
                        letra: h * 0.095,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final w = box.maxWidth;
        return Padding(
          padding: EdgeInsets.fromLTRB(w * 0.06, w * 0.1, w * 0.06, w * 0.06),
          child: Column(
            children: [
              sug,
              SizedBox(height: w * 0.04),
              _Reloj(
                ahora: ahora,
                primero: primero,
                hora: w * 0.22,
                letra: w * 0.055,
              ),
              const Spacer(),
              _MatixConNombre(
                fase: estado.fase,
                size: w * 0.64,
                letra: w * 0.045,
              ),
              SizedBox(height: w * 0.03),
              _Charla(
                estado: estado,
                mostrarPlata: mostrarPlata,
                letra: w * 0.07,
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}

class _MatixConNombre extends StatelessWidget {
  const _MatixConNombre({
    required this.fase,
    required this.size,
    required this.letra,
  });

  final FaseCama fase;
  final double size;
  final double letra;

  @override
  Widget build(BuildContext context) {
    final a = aspectoMatix(fase);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MatixVivo(fase: fase, size: size),
        Text(
          a.nombre,
          style: TextStyle(
            color: fase == FaseCama.reposo ? _tenue : a.halo,
            fontSize: letra,
            letterSpacing: 1,
          ),
        ),
      ],
    );
  }
}

class _Reloj extends StatelessWidget {
  const _Reloj({
    required this.ahora,
    required this.primero,
    required this.hora,
    required this.letra,
  });

  final DateTime ahora;
  final PrimeroManana? primero;
  final double hora;
  final double letra;

  @override
  Widget build(BuildContext context) {
    final h = horaGrande(ahora);
    final p = primero;
    final hp = p == null
        ? null
        : horaGrande(p.inicio.toUtc().subtract(const Duration(hours: 5)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                h.hora,
                style: TextStyle(
                  color: _ambar,
                  fontSize: hora,
                  fontWeight: FontWeight.w300,
                  height: 1,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                h.ampm,
                style: TextStyle(color: _tenue, fontSize: hora * 0.28),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          fechaCama(ahora),
          style: TextStyle(color: _tenue, fontSize: letra),
        ),
        if (p != null && hp != null) ...[
          SizedBox(height: letra * 0.6),
          Text(
            'Mañana ${hp.hora.replaceAll(':00', '')} ${hp.ampm}',
            style: TextStyle(color: _ambarSuave, fontSize: letra),
          ),
          // El título en una línea: si es largo, se achica en vez de partirse.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              p.titulo,
              maxLines: 1,
              style: TextStyle(color: _ambarSuave, fontSize: letra),
            ),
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
    required this.letra,
  });

  final EstadoCama estado;
  final bool mostrarPlata;
  final double letra;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    String plata(String t) => mostrarPlata ? t : ocultarPlata(t);
    final texto = plata(e.matix);
    // Las respuestas largas bajan un poco la letra en vez de cortarse.
    final tam = texto.length > 70 ? letra * 0.78 : letra;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (e.dijiste.isNotEmpty && e.activa)
          Text(
            plata(e.dijiste),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _tenue, fontSize: letra * 0.7),
          ),
        if (texto.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: letra * 0.3),
            child: Text(
              texto,
              textAlign: TextAlign.center,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _ambarSuave, fontSize: tam, height: 1.2),
            ),
          ),
      ],
    );
  }
}

class _Sugerencias extends StatelessWidget {
  const _Sugerencias({
    required this.lista,
    required this.alPedir,
    required this.letra,
  });

  final List<Habito> lista;
  final void Function(String) alPedir;
  final double letra;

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
            child: Text(
              h.texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: letra),
            ),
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
    final sonando = ref.watch(ambienteCamaSonandoProvider);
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
            if (ambientes.isNotEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Sonido para dormir', style: s),
                ),
              ),
            for (final a in ambientes)
              ListTile(
                leading: Icon(
                  sonando == a.clave
                      ? Icons.graphic_eq
                      : Icons.music_note_outlined,
                  color: sonando == a.clave ? _ambar : _tenue,
                ),
                title: Text(a.nombre, style: t),
                subtitle: Text(a.detalle, style: s),
                selected: sonando == a.clave,
                onTap: a.tocar,
              ),
            if (sonando != null)
              ListTile(
                leading: const Icon(Icons.volume_off_outlined, color: _tenue),
                title: const Text('Apagar el sonido', style: t),
                onTap: () => ref.read(detenerAmbienteCamaProvider)(),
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
