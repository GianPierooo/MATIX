import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../../sueno/domain/recuperar_sueno.dart' show PrimeroManana;
import '../application/ambientes_cama.dart';
import '../application/conversacion_cama.dart';
import '../application/puertos_cama.dart';
import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/motor.dart';
import '../data/lo_aprendido_cama.dart';
import '../domain/aprendizaje_cama.dart';
import '../domain/frases_cama.dart';
import '../domain/guias_cama.dart';
import '../domain/pantalla_cama.dart';
import '../domain/sueno_cama.dart';
import '../../aprender/presentation/lo_que_sabe_screen.dart';
import 'matix_vivo.dart';
import 'paisaje_noche.dart';

/// Tonos cálidos sobre negro puro: no encandilan de noche.
const _ambar = Color(0xFFFFB067);
const _ambarSuave = Color(0xFFE8A86A);
const _tenue = Color(0xFF9C7A58);

/// La hora de Lima "de pared" (se cambia en las pruebas).
final relojCamaProvider = Provider<DateTime Function()>((_) => ahoraLima);

/// Hasta 3 cosas que sueles pedir a esta hora.
final sugerenciasCamaProvider = Provider.autoDispose<List<Habito>>((ref) {
  final l = ref.watch(loAprendidoCamaProvider).valueOrNull ?? const [];
  return sugerenciasCama(
    l,
    ref.watch(memoriaAprenderProvider),
    ref.watch(relojCamaProvider)(),
  );
});

/// La hora de dormir de esta noche y la alarma de mañana (de los puertos,
/// así las pruebas las cambian).
final suenoCamaProvider = FutureProvider.autoDispose<SuenoCama>((ref) async {
  try {
    return await (ref.watch(puertosCamaProvider).sueno?.call() ??
        Future.value(const SuenoCama()));
  } catch (_) {
    return const SuenoCama();
  }
});

/// Pantalla encendida y sin barras mientras el modo está abierto.
abstract class PantallaCama {
  Future<void> encender();
  Future<void> soltar();
}

class PantallaTelefono implements PantallaCama {
  const PantallaTelefono();

  @override
  Future<void> encender() async {
    try {
      await WakelockPlus.enable();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {}
  }

  @override
  Future<void> soltar() async {
    try {
      await WakelockPlus.disable();
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    } catch (_) {}
  }
}

final pantallaCamaProvider = Provider<PantallaCama>(
  (_) => const PantallaTelefono(),
);

/// Lo primero que se ofrece pasada la hora de dormir.
const kSugerenciaDormir = 'me voy a dormir';

void abrirModoCama(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => const ModoCamaScreen(),
  ),
);

/// Modo cama: negro puro, letras grandes, Matix grande, la hora y lo primero
/// de mañana. Toda la pantalla es un botón: un toque y conversas por turnos.
/// Hora, Matix y texto tienen su lugar fijo en todas las fases.
class ModoCamaScreen extends ConsumerStatefulWidget {
  const ModoCamaScreen({super.key});

  @override
  ConsumerState<ModoCamaScreen> createState() => _ModoCamaScreenState();
}

class _ModoCamaScreenState extends ConsumerState<ModoCamaScreen>
    with WidgetsBindingObserver {
  Timer? _minuto;
  Timer? _atenuar;
  Timer? _soltar;
  Timer? _salir;
  DateTime _ultimoToque = DateTime.now();
  bool _atenuado = false;

  /// La pantalla quedó libre para apagarse sola.
  bool _suelta = false;

  /// Se hizo atrás una vez: otra vez en [kSalirDosVeces] y sale.
  bool _avisoSalir = false;

  late final PantallaCama _pantalla = ref.read(pantallaCamaProvider);

  /// Escuchar la conversación la mantiene viva mientras la pantalla esté.
  late final ProviderSubscription<ConversacionCama> _sub = ref.listenManual(
    conversacionCamaProvider,
    (_, _) {},
  );
  ConversacionCama get _c => _sub.read();

  DateTime get _ahora => ref.read(relojCamaProvider)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_pantalla.encender());
    _minuto = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      // Quedó abierto de un día a otro: la hora de dormir, la alarma y lo
      // primero que viene se leen otra vez.
      final ahora = limaAInstante(_ahora);
      final p = ref.read(primeroMananaCamaProvider).valueOrNull;
      if (ref.read(suenoCamaProvider).valueOrNull?.vieja(ahora) ?? false) {
        ref.invalidate(suenoCamaProvider);
        ref.invalidate(primeroMananaCamaProvider);
      } else if (p != null && p.inicio.isBefore(ahora)) {
        ref.invalidate(primeroMananaCamaProvider);
      }
      if (!_suelta) setState(() {});
    });
    _c.estado.addListener(_alCambiar);
    _programar();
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
    WidgetsBinding.instance.removeObserver(this);
    _c.estado.removeListener(_alCambiar);
    _sub.close();
    _minuto?.cancel();
    _atenuar?.cancel();
    _soltar?.cancel();
    _salir?.cancel();
    unawaited(_pantalla.soltar());
    super.dispose();
  }

  /// Llamada, alarma o salir de la app: se calla y suelta el micrófono. La
  /// alarma siempre gana; al volver queda en reposo, sin escuchar solo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_c.cortar());
  }

  /// Al pasar a dormido (o salir de él) cambia cuándo se suelta la pantalla.
  void _alCambiar() => _programar();

  void _programar() {
    _atenuar?.cancel();
    _soltar?.cancel();
    final e = _c.estado.value;
    if (e.activa) return;
    _atenuar = Timer(kAtenuarTras, () {
      if (mounted) setState(() => _atenuado = true);
    });
    _soltar = Timer(soltarTras(dormido: e.oscuro), () {
      if (!mounted) return;
      setState(() => _suelta = true);
      unawaited(_pantalla.soltar());
    });
  }

  /// true si el toque solo despertó la pantalla.
  bool _despertar() {
    final dormida = _atenuado || _suelta || _c.estado.value.oscuro;
    _ultimoToque = DateTime.now();
    if (_suelta) unawaited(_pantalla.encender());
    if (dormida) {
      setState(() {
        _atenuado = false;
        _suelta = false;
      });
      _c.despertar();
    }
    _programar();
    return dormida;
  }

  void _toque() {
    if (_despertar()) return;
    unawaited(_c.tocar());
  }

  void _pedir(String frase) {
    _despertar();
    unawaited(_c.pedir(frase));
  }

  /// Atrás una vez avisa; dos veces seguidas sale.
  void _atras() {
    if (_avisoSalir) {
      Navigator.of(context).pop();
      return;
    }
    _despertar();
    setState(() => _avisoSalir = true);
    _salir?.cancel();
    _salir = Timer(kSalirDosVeces, () {
      if (mounted) setState(() => _avisoSalir = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsCamaProvider).valueOrNull ?? const PrefsCama();
    final primero = ref.watch(primeroMananaCamaProvider).valueOrNull;
    final sueno = ref.watch(suenoCamaProvider).valueOrNull;
    final aprendidas = ref.watch(sugerenciasCamaProvider);
    final ahora = _ahora;
    final mover = desplazamientoCama(ahora.minute);
    final instante = limaAInstante(ahora);
    final vieja = sueno?.vieja(instante) ?? false;
    final dormir = vieja ? null : sueno?.horaDormir;
    final alarma = vieja ? null : sueno?.alarma;
    final momento = momentoCama(
      ahora: instante,
      hora: ahora.hour,
      yaDormia: _c.yaDormia,
      dormir: dormir,
      alarma: alarma,
    );
    final sugerencias = ofrecerCama(
      momento,
      yaDormia: _c.yaDormia,
      aprendidas: [for (final h in aprendidas) h.texto],
    );
    final sonido = ref.watch(ambienteCamaSonandoProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (pop, _) {
        if (!pop) _atras();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: ValueListenableBuilder<EstadoCama>(
          valueListenable: _c.estado,
          builder: (context, e, _) {
            final brillo = _suelta
                ? 0.0
                : brilloCama(
                    dormido: e.oscuro,
                    conversando: e.activa,
                    guia: e.fase == FaseCama.guia,
                    madrugada: momento == MomentoCama.madrugada,
                    sinTocar: _atenuado
                        ? kAtenuarTras
                        : DateTime.now().difference(_ultimoToque),
                  );
            final quieto = !e.activa && (_atenuado || _suelta || e.oscuro);
            Widget contenido = _Contenido(
              estado: e,
              ahora: ahora,
              primero: primero,
              alarma: alarma,
              saludo: saludoCama(momento, dormir: dormir, ahora: instante),
              // Las sugerencias son para empezar: no mientras conversa.
              sugerencias: e.oscuro || e.activa ? const [] : sugerencias,
              mostrarPlata: prefs.mostrarPlata,
              quieto: quieto,
              aviso: _avisoSalir ? kAvisoSalir : null,
              alPedir: _pedir,
            );
            if (prefs.paisaje) {
              contenido = Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  // Un poco más grande: al moverse no deja ver el borde.
                  Positioned.fill(
                    left: -kRadioMovimiento,
                    right: -kRadioMovimiento,
                    bottom: -kRadioMovimiento,
                    child: PaisajeNoche(
                      avance: avanceNoche(ahora),
                      sonido: sonido,
                      quieto: quieto,
                    ),
                  ),
                  contenido,
                ],
              );
            }
            contenido = Transform.translate(offset: mover, child: contenido);
            if (prefs.espejo) {
              contenido = Transform.flip(flipX: true, child: contenido);
            }
            if (prefs.girar) {
              contenido = RotatedBox(quarterTurns: 2, child: contenido);
            }
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toque,
              child: Semantics(
                button: true,
                label: 'Toca para hablar con Matix',
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedOpacity(
                        opacity: brillo,
                        duration: const Duration(milliseconds: 900),
                        child: SafeArea(child: contenido),
                      ),
                    ),
                    if (!e.oscuro && !_suelta)
                      SafeArea(
                        child: Align(
                          alignment: Alignment.topRight,
                          child: _BotonAjustes(
                            tenue: brillo < 1,
                            alMantener: () {
                              _despertar();
                              unawaited(_ajustes(context));
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _ajustes(BuildContext context) async {
    await _c.cortar();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF15110D),
      builder: (_) => const _AjustesCama(),
    );
  }
}

/// Los ajustes se abren manteniendo el dedo: un toque casual en la esquina
/// conversa como en el resto de la pantalla.
class _BotonAjustes extends StatelessWidget {
  const _BotonAjustes({required this.tenue, required this.alMantener});

  final bool tenue;
  final VoidCallback alMantener;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Mantén para ajustes',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: alMantener,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Opacity(
            opacity: tenue ? 0.2 : 0.5,
            child: const Icon(Icons.tune, color: _tenue, size: 22),
          ),
        ),
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({
    required this.estado,
    required this.ahora,
    required this.primero,
    required this.alarma,
    required this.saludo,
    required this.sugerencias,
    required this.mostrarPlata,
    required this.quieto,
    required this.aviso,
    required this.alPedir,
  });

  final EstadoCama estado;
  final DateTime ahora;
  final PrimeroManana? primero;
  final DateTime? alarma;

  /// Lo que se lee en reposo en vez de la ayuda de siempre.
  final String? saludo;
  final List<String> sugerencias;
  final bool mostrarPlata;
  final bool quieto;
  final String? aviso;
  final void Function(String) alPedir;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final horizontal = box.maxWidth > box.maxHeight;
        final sinMovimiento =
            MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        Widget sug(double letra) => _Sugerencias(
          lista: sugerencias,
          alPedir: alPedir,
          letra: letra,
          sinMovimiento: sinMovimiento,
        );
        Widget charla(double letra) => _Charla(
          estado: saludo != null && !estado.activa && estado.matix == kAyudaCama
              ? estado.copyWith(matix: saludo)
              : estado,
          mostrarPlata: mostrarPlata,
          letra: letra,
          aviso: aviso,
          sinMovimiento: sinMovimiento,
        );
        if (horizontal) {
          // Pensado para leerse a 2-2,5 m en un techo: todo grande. Cada cosa
          // en su columna y su alto fijo.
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
                  // En pantallas menos alargadas se achica en vez de
                  // desbordarse.
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _Reloj(
                        ahora: ahora,
                        primero: primero,
                        alarma: alarma,
                        hora: h * 0.25,
                        letra: h * 0.075,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: h * 0.04),
                _MatixConNombre(
                  fase: estado.fase,
                  inhala: estado.inhala,
                  size: (h * 0.62).clamp(0.0, box.maxWidth * 0.34).toDouble(),
                  letra: h * 0.055,
                  quieto: quieto,
                ),
                SizedBox(width: h * 0.04),
                Expanded(
                  flex: 5,
                  child: Column(
                    children: [
                      SizedBox(height: h * 0.24, child: sug(h * 0.05)),
                      Expanded(child: charla(h * 0.095)),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final w = box.maxWidth;
        final h = box.maxHeight;
        final matix = (w * 0.64).clamp(0.0, h * 0.3).toDouble();
        return Padding(
          padding: EdgeInsets.fromLTRB(w * 0.06, h * 0.05, w * 0.06, h * 0.03),
          child: Column(
            children: [
              SizedBox(
                height: h * 0.27,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _Reloj(
                      ahora: ahora,
                      primero: primero,
                      alarma: alarma,
                      hora: w * 0.22,
                      letra: w * 0.055,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: h * 0.36,
                child: Center(
                  child: _MatixConNombre(
                    fase: estado.fase,
                    inhala: estado.inhala,
                    size: matix,
                    letra: w * 0.045,
                    quieto: quieto,
                  ),
                ),
              ),
              SizedBox(height: h * 0.1, child: sug(15)),
              Expanded(child: charla(w * 0.07)),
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
    required this.inhala,
    required this.size,
    required this.letra,
    required this.quieto,
  });

  final FaseCama fase;
  final bool? inhala;
  final double size;
  final double letra;
  final bool quieto;

  @override
  Widget build(BuildContext context) {
    final a = aspectoMatix(fase);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MatixVivo(fase: fase, size: size, quieto: quieto, inhala: inhala),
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
    required this.alarma,
    required this.hora,
    required this.letra,
  });

  final DateTime ahora;
  final PrimeroManana? primero;
  final DateTime? alarma;
  final double hora;
  final double letra;

  @override
  Widget build(BuildContext context) {
    final h = horaGrande(ahora);
    final p = primero;
    final hp = p == null
        ? null
        : horaGrande(p.inicio.toUtc().subtract(const Duration(hours: 5)));
    final esHoy =
        p != null &&
        p.inicio.toUtc().subtract(const Duration(hours: 5)).day == ahora.day;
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
                  fontWeight: FontWeight.w400,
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
            '${esHoy ? 'Hoy' : 'Mañana'} ${hp.hora.replaceAll(':00', '')} ${hp.ampm}',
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
        if (alarma != null) ...[
          SizedBox(height: letra * 0.3),
          Text(
            'Alarma ${horaCorta(alarma!)}',
            style: TextStyle(color: _tenue, fontSize: letra * 0.8),
          ),
        ],
      ],
    );
  }
}

/// Lo que oyó y lo que dice Matix, siempre en el mismo lugar (arriba de su
/// espacio): cambiar de fase no mueve nada.
class _Charla extends StatelessWidget {
  const _Charla({
    required this.estado,
    required this.mostrarPlata,
    required this.letra,
    required this.aviso,
    required this.sinMovimiento,
  });

  final EstadoCama estado;
  final bool mostrarPlata;
  final double letra;
  final String? aviso;
  final bool sinMovimiento;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    String plata(String t) => mostrarPlata ? t : ocultarPlata(t);
    // Mientras hablas se ve en grande lo que va entendiendo.
    final enVivo = e.fase == FaseCama.escuchando && e.dijiste.isNotEmpty;
    final texto = aviso ?? plata(enVivo ? e.dijiste : e.matix);
    final oido = !enVivo && e.dijiste.isNotEmpty && e.activa
        ? plata(e.dijiste)
        : '';
    return Column(
      children: [
        SizedBox(
          height: letra * 1.1,
          child: Text(
            oido,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _tenue, fontSize: letra * 0.7),
          ),
        ),
        SizedBox(height: letra * 0.2),
        Expanded(
          child: AnimatedSwitcher(
            duration: sinMovimiento
                ? Duration.zero
                : const Duration(milliseconds: 250),
            layoutBuilder: (actual, previos) => Stack(
              alignment: Alignment.topCenter,
              children: [...previos, ?actual],
            ),
            child: LayoutBuilder(
              // En vivo cambia a cada palabra: sin fundir cada vez.
              key: ValueKey(enVivo ? 'en vivo' : texto),
              builder: (context, c) {
                // Las respuestas largas bajan la letra hasta entrar enteras
                // en vez de cortarse (medido, no por cantidad de letras).
                final tam = letraQueEntra(
                  texto,
                  letra,
                  c.maxWidth,
                  c.maxHeight,
                  MediaQuery.textScalerOf(context),
                  DefaultTextStyle.of(context).style,
                );
                return Text(
                  texto,
                  textAlign: TextAlign.center,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _ambarSuave,
                    fontSize: tam,
                    height: 1.2,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Su propio espacio, reservado aunque no haya sugerencias: aparecer o no
/// aparecer no empuja nada.
class _Sugerencias extends StatelessWidget {
  const _Sugerencias({
    required this.lista,
    required this.alPedir,
    required this.letra,
    required this.sinMovimiento,
  });

  final List<String> lista;
  final void Function(String) alPedir;
  final double letra;
  final bool sinMovimiento;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: lista.isEmpty ? 0 : 1,
      duration: sinMovimiento
          ? Duration.zero
          : const Duration(milliseconds: 300),
      // Si no entran en su espacio se achican: nunca salen cortadas.
      child: LayoutBuilder(
        builder: (context, c) => FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final t in lista)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _ambarSuave,
                      side: const BorderSide(color: _tenue),
                      shape: const StadiumBorder(),
                      // Dos filas tienen que entrar enteras en su espacio.
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => alPedir(t),
                    child: Text(
                      t,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: letra),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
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
              title: const Text('Cielo de noche', style: t),
              subtitle: const Text(
                'Estrellas, luna y lo que suena, muy tenue.',
                style: s,
              ),
              value: prefs.paisaje,
              onChanged: (v) => g(prefs.copyWith(paisaje: v)),
            ),
            Consumer(
              builder: (context, ref, _) {
                final m = ref.watch(memoriaAprenderProvider);
                return SwitchListTile(
                  title: const Text('Aprender de lo que me pides', style: t),
                  subtitle: Text(
                    m.pausaTotal
                        ? 'Está todo en pausa en Lo que Matix sabe de ti.'
                        : 'Solo en este teléfono, para sugerirte lo de siempre.',
                    style: s,
                  ),
                  value: !m.estaPausada(AreaAprender.sueno),
                  onChanged: m.pausaTotal
                      ? null
                      : (v) => ref
                            .read(memoriaAprenderProvider.notifier)
                            .pausar(AreaAprender.sueno, !v),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.psychology_outlined, color: _tenue),
              title: const Text('Lo que Matix sabe de ti', style: t),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const LoQueSabeScreen(),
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

/// El tamaño de letra más grande (desde [letra], bajando de a 8 %, nunca menos
/// de la mitad) con el que [texto] entra entero en [ancho] x [alto]. Puro.
double letraQueEntra(
  String texto,
  double letra,
  double ancho,
  double alto,
  TextScaler escala,
  TextStyle base,
) {
  if (!ancho.isFinite || !alto.isFinite) return letra;
  var tam = letra;
  while (tam > letra * 0.5) {
    final tp = TextPainter(
      text: TextSpan(
        text: texto,
        style: base.copyWith(fontSize: tam, height: 1.2),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: escala,
    )..layout(maxWidth: ancho);
    final entra = tp.height <= alto;
    tp.dispose();
    if (entra) break;
    tam *= 0.92;
  }
  return tam;
}
