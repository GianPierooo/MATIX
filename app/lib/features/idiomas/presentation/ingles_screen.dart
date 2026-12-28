import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../widgets/tarjeta_matix.dart';
import '../../metas/domain/meta.dart';
import '../../metas/domain/ritmo_metas.dart';
import '../../metas/presentation/detalle_meta_screen.dart';
import '../../metas/providers/metas_providers.dart';
import '../application/ingles_providers.dart';
import '../data/idiomas_repository.dart';
import '../domain/frases_ingles.dart';
import '../domain/repaso.dart';
import 'escuchar_screen.dart';
import 'frases_screen.dart';
import 'minuto_screen.dart';
import 'repaso_screen.dart';
import 'repite_screen.dart';

void _ir(BuildContext context, Widget w) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

/// Inglés en 60 días: lo de hoy a un toque y, debajo, las otras prácticas.
class InglesScreen extends ConsumerWidget {
  const InglesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meta = ref.watch(metaInglesProvider);
    final tarjetas = ref.watch(tarjetasInglesProvider);
    void refrescar() {
      ref.invalidate(metasProvider);
      ref.invalidate(tarjetasInglesProvider);
      ref.invalidate(practicasInglesProvider);
    }

    final Widget cuerpo;
    if ((meta.hasError && !meta.hasValue) ||
        (tarjetas.hasError && !tarjetas.hasValue)) {
      cuerpo = EstadoError(
        texto:
            'No pude cargar tu inglés. '
            '${explicarError(meta.error ?? tarjetas.error)}',
        onReintentar: refrescar,
      );
    } else if (!meta.hasValue || !tarjetas.hasValue) {
      cuerpo = const Padding(
        padding: EdgeInsets.all(20),
        child: Esqueleto(filas: 4, alto: 96),
      );
    } else if (meta.value == null) {
      cuerpo = const _Empezar();
    } else {
      cuerpo = RefrescoMatix(
        onRefresh: () async => refrescar(),
        child: _Panel(meta: meta.value!, tarjetas: tarjetas.value!),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inglés'),
        actions: [
          if (meta.valueOrNull case final mc?)
            IconButton(
              tooltip: 'Tu meta',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () =>
                  _ir(context, DetalleMetaScreen(metaId: mc.meta.id)),
            ),
        ],
      ),
      body: cuerpo,
    );
  }
}

class _Panel extends ConsumerWidget {
  const _Panel({required this.meta, required this.tarjetas});
  final MetaCompleta meta;
  final List<Tarjeta> tarjetas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyMetas();
    final sesion = sesionDeHoy(tarjetas, hoy);
    final ritmo = calcularRitmo(meta, hoy);
    final practicas =
        ref.watch(practicasInglesProvider).valueOrNull ?? const [];
    final minutos = practicas
        .where((p) => p.tipo == TipoPractica.minuto)
        .toList();
    final vistas = tarjetas.where((t) => !t.esNueva).length;
    final aprendidas = tarjetas.where((t) => t.aprendida).length;
    final repetibles = paraRepetir(tarjetas);
    final dia = diaDelPlan(meta.meta.inicio, hoy);
    final diasMinuto = minutos.isEmpty
        ? null
        : hoy.difference(minutos.first.dia).inDays;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Aparecer(
          child: _Hoy(
            dia: dia,
            hecho: ritmo.hechoHoy,
            sesion: sesion,
            linea: ritmo.linea,
            avance: vistas / kFrasesIngles.length,
          ),
        ),
        const SizedBox(height: 12),
        Aparecer(
          orden: 1,
          child: Row(
            children: [
              Expanded(child: _Dato('$vistas', 'frases vistas')),
              const SizedBox(width: 12),
              Expanded(child: _Dato('$aprendidas', 'ya te las sabes')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Aparecer(
          orden: 2,
          child: _Opcion(
            icono: Icons.record_voice_over_outlined,
            titulo: 'Repite conmigo',
            detalle: repetibles.isEmpty
                ? 'Se abre con tus primeras frases'
                : 'Escucha, repite y mira qué se entendió',
            onTap: repetibles.isEmpty
                ? null
                : () => _ir(context, RepiteScreen(frases: repetibles)),
          ),
        ),
        Aparecer(
          orden: 3,
          child: _Opcion(
            icono: Icons.mic_none,
            titulo: 'Tu minuto',
            detalle: switch (diasMinuto) {
              null => 'Graba el primero: será tu día 1 para comparar',
              >= 7 => 'Ya toca el de esta semana',
              0 => 'Grabado hoy. ${minutos.length} en total',
              _ => 'El siguiente, en ${7 - diasMinuto} días',
            },
            resalta: diasMinuto == null || diasMinuto >= 7,
            onTap: () => _ir(context, const MinutoScreen()),
          ),
        ),
        Aparecer(
          orden: 4,
          child: _Opcion(
            icono: Icons.headphones_outlined,
            titulo: 'Qué escuchar',
            detalle: 'Tus videos y podcasts, y cuánto entendiste',
            onTap: () => _ir(context, const EscucharScreen()),
          ),
        ),
        Aparecer(
          orden: 5,
          child: _Opcion(
            icono: Icons.format_quote_outlined,
            titulo: 'Tus frases',
            detalle: 'Agrega las que tú dirías de verdad',
            onTap: () => _ir(context, const FrasesScreen()),
          ),
        ),
      ],
    );
  }
}

/// Las que ya vio, empezando por las que más le cuestan. Pura.
List<Tarjeta> paraRepetir(List<Tarjeta> t) {
  final l = t.where((x) => !x.esNueva).toList()
    ..sort((a, b) {
      final c = a.nivel.compareTo(b.nivel);
      return c != 0 ? c : b.fallos.compareTo(a.fallos);
    });
  return l.take(8).toList();
}

class _Hoy extends StatelessWidget {
  const _Hoy({
    required this.dia,
    required this.hecho,
    required this.sesion,
    required this.linea,
    required this.avance,
  });
  final int dia;
  final bool hecho;
  final List<Tarjeta> sesion;
  final String linea;
  final double avance;

  @override
  Widget build(BuildContext context) {
    const blanco = Colors.white;
    final suave = blanco.withValues(alpha: 0.85);
    final hay = sesion.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [MatixColors.moradoFuerte, Color(0xFF8E7CF0)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dia <= kDiasPlan ? 'Día $dia de $kDiasPlan' : 'Día $dia',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: blanco,
            ),
          ),
          const SizedBox(height: 4),
          Text(linea, style: TextStyle(fontSize: 14, color: suave)),
          const SizedBox(height: 14),
          BarraAnimada(
            valor: avance,
            color: blanco,
            fondo: blanco.withValues(alpha: 0.25),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: blanco,
                foregroundColor: MatixColors.moradoFuerte,
                disabledBackgroundColor: blanco.withValues(alpha: 0.25),
                disabledForegroundColor: blanco,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: hay
                  ? () => _ir(context, RepasoScreen(frases: sesion))
                  : null,
              child: Text(
                !hay
                    ? 'Listo por hoy'
                    : hecho
                    ? 'Seguir con ${sesion.length} más'
                    : 'Empezar, unos ${minutosDe(sesion.length)} min',
              ),
            ),
          ),
          if (hay && !hecho && sesion.length > kMinimoFrases)
            Center(
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: blanco),
                onPressed: () => _ir(
                  context,
                  RepasoScreen(frases: sesion.take(kMinimoFrases).toList()),
                ),
                child: const Text(
                  'Día pesado: solo $kMinimoFrases frases, también cuenta',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.numero, this.texto);
  final String numero;
  final String texto;

  @override
  Widget build(BuildContext context) => TarjetaMatix(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          numero,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: MatixColors.text,
          ),
        ),
        Text(texto, style: TextStyle(fontSize: 13, color: MatixColors.muted)),
      ],
    ),
  );
}

class _Opcion extends StatelessWidget {
  const _Opcion({
    required this.icono,
    required this.titulo,
    required this.detalle,
    this.onTap,
    this.resalta = false,
  });
  final IconData icono;
  final String titulo;
  final String detalle;
  final VoidCallback? onTap;
  final bool resalta;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Opacity(
      opacity: onTap == null ? 0.6 : 1,
      child: TarjetaMatix(
        onTap: onTap,
        child: Row(
          children: [
            IconoArea(AreaMatix.matix, icono: icono),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detalle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: resalta ? FontWeight.w700 : FontWeight.w400,
                      color: resalta ? AreaMatix.matix.fg : MatixColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right, color: MatixColors.muted),
          ],
        ),
      ),
    ),
  );
}

/// A qué se pega la práctica y a qué hora avisa si no la hizo.
const _momentos = [
  ('Desayunar', 'desayunar', 7 * 60 + 30),
  ('Almorzar', 'almorzar', 14 * 60 + 30),
  ('Terminar de trabajar', 'terminar de trabajar', 18 * 60 + 30),
  ('Cenar', 'cenar', 20 * 60 + 30),
];

/// Primera vez: después de qué lo hará y para qué lo quiere.
class _Empezar extends ConsumerStatefulWidget {
  const _Empezar();

  @override
  ConsumerState<_Empezar> createState() => _EmpezarState();
}

class _EmpezarState extends ConsumerState<_Empezar> {
  int _momento = 0;
  final _porque = TextEditingController();
  bool _guardando = false;

  @override
  void dispose() {
    _porque.dispose();
    super.dispose();
  }

  Future<void> _empezar() async {
    setState(() => _guardando = true);
    final m = _momentos[_momento];
    try {
      await empezarIngles(
        ref,
        despuesDe: m.$2,
        avisoMinuto: m.$3,
        porque: _porque.text,
      );
      Tacto.exito();
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude empezar. ${explicarError(e)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final titulo = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: MatixColors.text,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Text(
          'En 60 días, 10 minutos hablando de tu vida',
          style: TextStyle(
            fontSize: 24,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: MatixColors.text,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Cada día, 5 frases nuevas que sí vas a usar y las que ya toca '
          'repasar. Las dices en voz alta, las escuchas y las repites. Una vez '
          'por semana te grabas un minuto para oír cuánto avanzaste.',
          style: TextStyle(
            fontSize: 15,
            height: 1.45,
            color: MatixColors.muted,
          ),
        ),
        const SizedBox(height: 24),
        Text('¿Después de qué lo harás?', style: titulo),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (i, m) in _momentos.indexed)
              ChoiceChip(
                label: Text(m.$1),
                selected: _momento == i,
                onSelected: (_) => setState(() => _momento = i),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('¿Para qué lo quieres?', style: titulo),
        const SizedBox(height: 10),
        TextField(
          controller: _porque,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(
            hintText: 'Te lo recuerdo cuando cueste (opcional)',
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _guardando ? null : _empezar,
            child: Text(_guardando ? 'Guardando…' : 'Empezar hoy'),
          ),
        ),
      ],
    );
  }
}
