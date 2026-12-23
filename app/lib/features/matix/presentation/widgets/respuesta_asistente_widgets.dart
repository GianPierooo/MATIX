/// Piezas de "Pregúntale a Matix" (asistente sin IA): las tarjetas tocables
/// bajo cada respuesta, los chips para corregir, el Deshacer, la pantalla de
/// bienvenida y el aviso de sin internet. Usan las animaciones compartidas
/// (`Aparecer`, `TarjetaMatix`, `Tacto`) y respetan "menos movimiento".
library;

import 'package:matix/core/formatos.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/comandos/fechas_es.dart' as fechas;
import '../../../../core/hub_refresh.dart';
import '../../../../core/movimiento.dart';
import '../../../../theme/area_colors.dart';
import '../../../../theme/matix_colors.dart';
import '../../../../widgets/matix_animado.dart';
import '../../../../widgets/matix_personaje.dart';
import '../../../../widgets/tarjeta_matix.dart';
import '../../../tareas/domain/ordenes_tareas.dart' show fraseFecha;
import '../../domain/respuesta_asistente.dart';
import '../../providers/navegacion_matix_provider.dart';

/// Ancho máximo de lo que cuelga de una respuesta (igual que las burbujas).
double _anchoMax(BuildContext context) =>
    MediaQuery.sizeOf(context).width * 0.82;

void _irA(WidgetRef ref, SeccionMatix? destino) {
  if (destino == null) return;
  Tacto.ligero();
  ref.read(objetivoNavegacionProvider.notifier).state = destino;
}

// ─── Tarjetas ──────────────────────────────────────────────────────────────

/// Las tarjetas de un turno, una debajo de otra, entrando escalonadas.
class TarjetasRespuesta extends StatelessWidget {
  const TarjetasRespuesta({super.key, required this.tarjetas});
  final List<TarjetaAsistente> tarjetas;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _anchoMax(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in tarjetas.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Aparecer(
                  orden: i + 1,
                  child: switch (t) {
                    TarjetaEvento() => TarjetaEventoAsistente(tarjeta: t),
                    TarjetaLista() => TarjetaListaAsistente(tarjeta: t),
                    TarjetaGasto() => TarjetaGastoAsistente(tarjeta: t),
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Encabezado chico de una tarjeta: ícono del área + rótulo.
class _Rotulo extends StatelessWidget {
  const _Rotulo({required this.icono, required this.texto, required this.area});
  final IconData icono;
  final String texto;
  final AreaMatix area;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icono, size: 16, color: area.fg),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: area.fg,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    );
  }
}

Widget? _flecha(SeccionMatix? destino) => destino == null
    ? null
    : Icon(Icons.chevron_right_rounded, size: 20, color: MatixColors.muted);

class TarjetaEventoAsistente extends ConsumerWidget {
  const TarjetaEventoAsistente({super.key, required this.tarjeta});
  final TarjetaEvento tarjeta;

  String _cuando() {
    final t = tarjeta;
    final ahora = fechas.ahoraLima();
    if (t.todoElDia) {
      final f = fraseFecha(t.inicio, ahora);
      return '${f.split(' a la').first} · todo el día';
    }
    var s = fraseFecha(t.inicio, ahora);
    final fin = t.fin;
    if (fin != null) {
      final h12 = fin.hour % 12 == 0 ? 12 : fin.hour % 12;
      final mm = fin.minute == 0
          ? ''
          : ':${fin.minute.toString().padLeft(2, '0')}';
      s = '$s, hasta las $h12$mm ${sufijoMatix(fin.hour)}';
    }
    return s;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = tarjeta;
    final flecha = _flecha(t.destino);
    return Semantics(
      button: t.destino != null,
      label: 'Evento ${t.titulo}, ${_cuando()}',
      excludeSemantics: true,
      child: TarjetaMatix(
        area: AreaMatix.agenda,
        padding: const EdgeInsets.all(14),
        onTap: t.destino == null ? null : () => _irA(ref, t.destino),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Rotulo(
                    icono: Icons.event_rounded,
                    texto: t.enGoogle ? 'EVENTO · EN GOOGLE' : 'EVENTO',
                    area: AreaMatix.agenda,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.titulo,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _cuando(),
                    style: TextStyle(fontSize: 13.5, color: MatixColors.muted),
                  ),
                  if ((t.lugar ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        t.lugar!,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ?flecha,
          ],
        ),
      ),
    );
  }
}

class TarjetaListaAsistente extends ConsumerWidget {
  const TarjetaListaAsistente({super.key, required this.tarjeta});
  final TarjetaLista tarjeta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = tarjeta;
    final area = t.destino == SeccionMatix.finanzas
        ? AreaMatix.finanzas
        : t.destino == SeccionMatix.calendario
        ? AreaMatix.agenda
        : AreaMatix.tareas;
    return TarjetaMatix(
      area: area,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      onTap: t.destino == null ? null : () => _irA(ref, t.destino),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _Rotulo(
                  icono: Icons.checklist_rounded,
                  texto: t.titulo.toUpperCase(),
                  area: area,
                ),
              ),
              ?_flecha(t.destino),
            ],
          ),
          const SizedBox(height: 6),
          if (t.items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                t.vacio,
                style: TextStyle(fontSize: 14, color: MatixColors.muted),
              ),
            ),
          for (final it in t.items) _FilaItem(item: it),
          if (t.resto > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Text(
                'y ${t.resto} más',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: area.fg,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilaItem extends StatelessWidget {
  const _FilaItem({required this.item});
  final ItemTarjeta item;

  @override
  Widget build(BuildContext context) {
    final color = item.atrasado ? MatixColors.red : MatixColors.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              item.hecho
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: item.hecho ? MatixColors.green : color,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.texto,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: MatixColors.text,
                    decoration: item.hecho ? TextDecoration.lineThrough : null,
                  ),
                ),
                if ((item.detalle ?? '').isNotEmpty || item.atrasado)
                  Text(
                    [
                      if (item.atrasado) 'Atrasada',
                      if ((item.detalle ?? '').isNotEmpty) item.detalle!,
                    ].join(' · '),
                    style: TextStyle(fontSize: 12.5, color: color),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TarjetaGastoAsistente extends ConsumerWidget {
  const TarjetaGastoAsistente({super.key, required this.tarjeta});
  final TarjetaGasto tarjeta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = tarjeta;
    final detalle = [
      if ((t.categoria ?? '').isNotEmpty) t.categoria!,
      if ((t.cuenta ?? '').isNotEmpty) t.cuenta!,
    ].join(' · ');
    return Semantics(
      button: t.destino != null,
      label:
          '${t.ingreso ? 'Ingreso' : 'Gasto'} ${t.descripcion}, ${t.montoTexto}',
      excludeSemantics: true,
      child: TarjetaMatix(
        area: AreaMatix.finanzas,
        padding: const EdgeInsets.all(14),
        onTap: t.destino == null ? null : () => _irA(ref, t.destino),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Rotulo(
                    icono: t.ingreso
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    texto: t.ingreso ? 'INGRESO' : 'GASTO',
                    area: AreaMatix.finanzas,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.descripcion,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                  if (detalle.isNotEmpty)
                    Text(
                      detalle,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: MatixColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              t.montoTexto,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: t.ingreso ? MatixColors.green : MatixColors.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            ?_flecha(t.destino),
          ],
        ),
      ),
    );
  }
}

// ─── Corregir y deshacer ─────────────────────────────────────────────────

/// Chips para corregir lo dudoso ("5 a. m.", "Cambiar día"). Tocar uno lo
/// manda como el siguiente mensaje.
class ChipsCorreccion extends StatelessWidget {
  const ChipsCorreccion({
    super.key,
    required this.chips,
    required this.onTocar,
    this.enabled = true,
  });

  final List<ChipCorreccion> chips;
  final ValueChanged<String> onTocar;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final area = AreaMatix.matix;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (i, c) in chips.indexed)
              Aparecer(
                orden: i + 1,
                child: ActionChip(
                  avatar: Icon(Icons.edit_outlined, size: 15, color: area.fg),
                  label: Text(c.etiqueta),
                  onPressed: enabled
                      ? () {
                          Tacto.ligero();
                          onTocar(c.mensaje);
                        }
                      : null,
                  backgroundColor: area.bg,
                  labelStyle: TextStyle(
                    color: area.fg,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Botón Deshacer de un turno. Al tocarlo corre la acción una sola vez y
/// muestra lo que pasó.
/// Si el turno guardó varias cosas, un Deshacer por cada una y otro para
/// todas; si fue una sola, el de siempre.
class BotonesDeshacer extends StatelessWidget {
  const BotonesDeshacer({super.key, required this.accion});
  final DeshacerAccion accion;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final p in accion.partes) BotonDeshacer(accion: p),
      BotonDeshacer(accion: accion),
    ],
  );
}

class BotonDeshacer extends ConsumerStatefulWidget {
  const BotonDeshacer({super.key, required this.accion});
  final DeshacerAccion accion;

  @override
  ConsumerState<BotonDeshacer> createState() => _BotonDeshacerState();
}

class _BotonDeshacerState extends ConsumerState<BotonDeshacer> {
  bool _trabajando = false;
  String? _resultado;

  Future<void> _deshacer() async {
    if (_trabajando || _resultado != null) return;
    setState(() => _trabajando = true);
    try {
      final r = await widget.accion.ejecutar();
      Tacto.exito();
      invalidarHub(ref);
      if (mounted) setState(() => _resultado = r);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No pude deshacerlo. Prueba otra vez.')),
        );
      }
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _resultado;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: AnimatedSwitcher(
          duration: duracionMov(context, MovMatix.corta),
          child: r != null
              ? Row(
                  key: const ValueKey('hecho'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.undo_rounded,
                      size: 16,
                      color: MatixColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        r.isEmpty ? 'Ya estaba deshecho.' : r,
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                  ],
                )
              : TextButton.icon(
                  key: const ValueKey('boton'),
                  onPressed: _trabajando ? null : _deshacer,
                  icon: _trabajando
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.undo_rounded, size: 18),
                  label: Text(
                    widget.accion.etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: MatixColors.hairline,
                    foregroundColor: MatixColors.text,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Carita de Matix pensando junto a una respuesta que no entendió: deja
/// claro que no es un error, es que no captó la frase.
class MarcaNoEntendi extends StatelessWidget {
  const MarcaNoEntendi({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 6),
      child: const MatixPersonaje(
        gesto: GestoMatix.piensa,
        size: 30,
        semanticLabel: 'Matix no entendió',
      ),
    );
  }
}

// ─── Bienvenida ──────────────────────────────────────────────────────────

/// Pantalla vacía de "Pregúntale a Matix": la mascota, qué sabe hacer y
/// ejemplos por tema que se mandan con un toque.
class BienvenidaAsistente extends StatelessWidget {
  const BienvenidaAsistente({
    super.key,
    required this.onTocar,
    this.temas = ejemplosAsistente,
    this.temasOcultos = const {},
  });

  final ValueChanged<String> onTocar;

  /// Ejemplos por tema (del registro de comandos; ver `ejemplosDeRegistro`).
  final List<TemaEjemplos> temas;

  /// Temas que no se muestran (por ejemplo "Plata" si Finanzas está oculta).
  final Set<String> temasOcultos;

  @override
  Widget build(BuildContext context) {
    final area = AreaMatix.matix;
    final visibles = [
      for (final e in temas)
        if (!temasOcultos.contains(e.tema)) e,
    ];
    var orden = 2;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
      children: [
        // Al abrir Pregúntale a Matix, Matix saluda una vez y queda quieto.
        const Aparecer(
          child: Center(
            child: MatixAnimado(estado: EstadoMatix.saluda, size: 84),
          ),
        ),
        const SizedBox(height: 14),
        Aparecer(
          orden: 1,
          child: Column(
            children: [
              Text(
                '¿En qué te ayudo?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: MatixColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Escríbeme o toca el micrófono. Puedo agendar, anotar gastos '
                'y decirte qué tienes pendiente. Todo pasa en tu teléfono.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14.5, color: MatixColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        for (final tema in visibles) ...[
          Aparecer(
            orden: orden++,
            child: Text(
              tema.tema.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: MatixColors.muted,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Aparecer(
            orden: orden++,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in tema.frases)
                  ActionChip(
                    label: Text(f),
                    onPressed: () {
                      Tacto.ligero();
                      onTocar(f);
                    },
                    backgroundColor: area.bg,
                    labelStyle: TextStyle(
                      color: area.fg,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

// ─── Sin internet ────────────────────────────────────────────────────────

/// Aviso calmado (no rojo) cuando no hay internet: qué pasó y qué hacer.
class SinRedInline extends StatelessWidget {
  const SinRedInline({
    super.key,
    required this.onReintentar,
    required this.onDescartar,
  });

  final VoidCallback onReintentar;
  final VoidCallback onDescartar;

  @override
  Widget build(BuildContext context) {
    return Aparecer(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: MatixColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.wifi_off_rounded,
                  size: 20,
                  color: MatixColors.muted,
                ),
                const SizedBox(width: 8),
                Text(
                  'Estás sin internet',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'No pude guardarlo. Tu frase sigue en el cuadro: reintenta '
              'cuando vuelva la señal.',
              style: TextStyle(fontSize: 14, color: MatixColors.muted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilledButton.tonal(
                  onPressed: onReintentar,
                  child: const Text('Reintentar'),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: onDescartar, child: const Text('Déjalo')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Muestra [child] solo si sigue montado después de [demora]: así el
/// "pensando" no parpadea cuando la respuesta llega al toque.
class Demorado extends StatefulWidget {
  const Demorado({
    super.key,
    required this.child,
    this.demora = const Duration(milliseconds: 280),
  });

  final Widget child;
  final Duration demora;

  @override
  State<Demorado> createState() => _DemoradoState();
}

class _DemoradoState extends State<Demorado> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.demora, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _visible ? 1 : 0,
    duration: duracionMov(context, MovMatix.corta),
    child: widget.child,
  );
}
