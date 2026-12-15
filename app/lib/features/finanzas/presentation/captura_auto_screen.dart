import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart' show Tacto;
import '../../../core/plataforma.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../domain/captura_auto.dart';
import '../providers/captura_auto_providers.dart';
import '../providers/movimientos_providers.dart';
import 'bandeja_capturas_screen.dart' show BandejaCapturasScreen, elegirCuenta;
import 'reglas_captura_screen.dart';

/// "Que tus gastos entren solos": las dos vías (avisos del Android y correo),
/// el modo de guardado, a qué cuenta va cada fuente y lo que no se capta.
class CapturaAutoScreen extends ConsumerStatefulWidget {
  const CapturaAutoScreen({super.key});

  @override
  ConsumerState<CapturaAutoScreen> createState() => _CapturaAutoScreenState();
}

class _CapturaAutoScreenState extends ConsumerState<CapturaAutoScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Al volver de Ajustes de Android, el estado del permiso cambió.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) ref.invalidate(estadoLectorProvider);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(configCapturaProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Que tus gastos entren solos')),
      body: config.when(
        loading: () => const Esqueleto(filas: 4, alto: 96),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar la captura automática. Revisa tu internet.',
          onReintentar: () => ref.invalidate(configCapturaProvider),
        ),
        data: (cfg) => ListView(
          padding: const EdgeInsets.fromLTRB(
            MatixSpacing.xl,
            MatixSpacing.l,
            MatixSpacing.xl,
            48,
          ),
          children: [
            Text(
              'Tus yapeos, plineos y compras con tarjeta se anotan solos, sin '
              'IA y sin que nadie más lea tu correo.',
              style: TextStyle(color: MatixColors.muted, height: 1.4),
            ),
            const SizedBox(height: MatixSpacing.l),
            _Modo(modo: cfg.modo),
            const SizedBox(height: MatixSpacing.l),
            if (esAndroid) ...[
              const _ViaAvisos(),
              const SizedBox(height: MatixSpacing.l),
            ],
            _ViaCorreo(config: cfg),
            const SizedBox(height: MatixSpacing.l),
            const _Fuentes(),
            const SizedBox(height: MatixSpacing.l),
            _Alias(config: cfg),
            const SizedBox(height: MatixSpacing.l),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.rule),
              title: const Text('Reglas por palabra'),
              subtitle: const Text('"Si el comercio dice X, va a Y"'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ReglasCapturaScreen()),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.inbox_outlined),
              title: const Text('Lo que entró solo'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const BandejaCapturasScreen(),
                ),
              ),
            ),
            const SizedBox(height: MatixSpacing.l),
            const _QueCapta(),
          ],
        ),
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.children, this.icono});
  final String titulo;
  final IconData? icono;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(MatixSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icono != null) ...[
                Icon(icono, size: 20, color: MatixColors.accent),
                const SizedBox(width: MatixSpacing.m),
              ],
              Expanded(
                child: Text(
                  titulo,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: MatixColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MatixSpacing.m),
          ...children,
        ],
      ),
    ),
  );
}

class _Modo extends ConsumerWidget {
  const _Modo({required this.modo});
  final ModoCaptura modo;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Seccion(
    titulo: 'Cuando llega un movimiento',
    icono: Icons.tune,
    children: [
      SegmentedButton<ModoCaptura>(
        segments: const [
          ButtonSegment(
            value: ModoCaptura.revisar,
            label: Text('Revisar antes'),
          ),
          ButtonSegment(
            value: ModoCaptura.instante,
            label: Text('Guardar al instante'),
          ),
        ],
        selected: {modo},
        onSelectionChanged: (s) async {
          Tacto.ligero();
          await ref.read(capturaAutoRepoProvider).fijarModo(s.first);
          ref.invalidate(configCapturaProvider);
        },
      ),
      const SizedBox(height: MatixSpacing.s),
      Text(
        modo == ModoCaptura.revisar
            ? 'Todo te espera en "Por revisar" hasta que le des Guardar.'
            : 'Se guarda solo. Lo que no tenga categoría te espera en '
                  '"Sin categoría".',
        style: TextStyle(fontSize: 13, color: MatixColors.muted),
      ),
    ],
  );
}

class _ViaAvisos extends ConsumerWidget {
  const _ViaAvisos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activo = ref.watch(lectorActivoProvider).valueOrNull ?? false;
    final estado = ref.watch(estadoLectorProvider).valueOrNull;
    final lector = ref.read(lectorAvisosProvider);
    final ahora = ahoraLima();
    return _Seccion(
      titulo: 'Avisos de Yape y tus bancos',
      icono: Icons.notifications_active_outlined,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: activo,
          title: const Text('Leer los avisos de Yape y los bancos'),
          subtitle: const Text(
            'Capta lo que te yapean y los yapeos chicos, que no llegan al '
            'correo. Solo mira Yape, BCP, Interbank, BBVA, Scotiabank, Sip y '
            'agora, y solo avisos con un monto en soles. Borra los códigos de '
            'seguridad antes de guardar.',
          ),
          onChanged: (v) async {
            Tacto.ligero();
            await fijarLectorActivo(ref, v);
          },
        ),
        if (activo && estado != null) ...[
          const Divider(),
          _Paso(
            hecho: estado.acceso,
            texto: 'Darle acceso a tus avisos',
            ayuda:
                'Busca Matix en la lista, prende el interruptor y toca '
                'Permitir.',
            accion: estado.acceso ? null : 'Dar acceso',
            onAccion: lector.abrirAcceso,
          ),
          _Paso(
            hecho: estado.bateria,
            texto: 'Que Android no lo apague',
            ayuda:
                'En el Honor: elige "Sin restricciones". Si no, el '
                'teléfono apaga el lector para ahorrar batería.',
            accion: estado.bateria ? null : 'Quitar ahorro',
            onAccion: lector.pedirBateria,
          ),
          const SizedBox(height: MatixSpacing.s),
          Text(
            textoSaludLector(estado, ahora),
            style: TextStyle(
              color: estado.acceso ? MatixColors.text : MatixColors.amber,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (sugerirBateria(estado, ahora) && estado.ultimoAviso != null)
            Text(
              'Hace días que no llega nada. Si sí usaste Yape, quita el '
              'ahorro de batería.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
          if (!estado.acceso && estado.ultimoAviso != null)
            TextButton(
              onPressed: lector.reconectar,
              child: const Text('Reconectar el lector'),
            ),
        ],
      ],
    );
  }
}

class _Paso extends StatelessWidget {
  const _Paso({
    required this.hecho,
    required this.texto,
    required this.ayuda,
    this.accion,
    this.onAccion,
  });
  final bool hecho;
  final String texto;
  final String ayuda;
  final String? accion;
  final Future<void> Function()? onAccion;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      hecho ? Icons.check_circle : Icons.radio_button_unchecked,
      color: hecho ? MatixColors.green : MatixColors.muted,
    ),
    title: Text(texto),
    subtitle: hecho ? null : Text(ayuda),
    trailing: accion == null
        ? null
        : FilledButton.tonal(
            onPressed: () {
              Tacto.ligero();
              onAccion?.call();
            },
            child: Text(accion!),
          ),
  );
}

class _ViaCorreo extends StatelessWidget {
  const _ViaCorreo({required this.config});
  final ConfigCaptura config;

  @override
  Widget build(BuildContext context) {
    final conectado = config.ultimoLatidoCorreo != null;
    return _Seccion(
      titulo: 'Correos de tus bancos',
      icono: Icons.mail_outline,
      children: [
        Text(
          textoSaludCorreo(config, ahoraLima()),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: conectado ? MatixColors.text : MatixColors.muted,
          ),
        ),
        const SizedBox(height: MatixSpacing.s),
        Text(
          conectado
              ? 'Un script en tu Gmail revisa cada 5 minutos los correos de '
                    'BCP, Interbank, Sip y agora. Funciona con el teléfono '
                    'apagado y también en el iPhone.'
              : 'Se conecta una sola vez desde la PC: pega el script de '
                    'tools/apps-script en script.google.com siguiendo el '
                    'LEEME (5 minutos). Importa tus últimos 30 días.',
          style: TextStyle(fontSize: 13, color: MatixColors.muted, height: 1.4),
        ),
      ],
    );
  }
}

class _Fuentes extends ConsumerWidget {
  const _Fuentes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fuentes = ref.watch(fuentesCapturaProvider).valueOrNull ?? const {};
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const [];
    String nombre(String? id) =>
        cuentas.where((c) => c.id == id).firstOrNull?.nombre ?? 'Sin cuenta';
    return _Seccion(
      titulo: 'A qué cuenta va cada uno',
      icono: Icons.account_balance_outlined,
      children: [
        Text(
          'Así el saldo de cada cuenta se cuadra solo.',
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
        for (final f in fuentesCaptura.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(f.value),
            trailing: Text(
              nombre(fuentes[f.key]),
              style: TextStyle(
                color: fuentes[f.key] == null
                    ? MatixColors.muted
                    : MatixColors.accent,
              ),
            ),
            onTap: () async {
              Tacto.ligero();
              final id = await elegirCuenta(
                context,
                ref,
                titulo: '¿A qué cuenta va ${f.value}?',
              );
              if (id == null) return;
              await ref.read(capturaAutoRepoProvider).fijarFuente(f.key, id);
              ref.invalidate(fuentesCapturaProvider);
            },
          ),
      ],
    );
  }
}

class _Alias extends ConsumerWidget {
  const _Alias({required this.config});
  final ConfigCaptura config;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Seccion(
    titulo: 'Tu nombre en los bancos',
    icono: Icons.badge_outlined,
    children: [
      Text(
        'Si un yapeo va a alguien con este nombre, es plata que pasas entre '
        'tus cuentas: entra como transferencia y no como gasto.',
        style: TextStyle(fontSize: 13, color: MatixColors.muted, height: 1.4),
      ),
      const SizedBox(height: MatixSpacing.s),
      Wrap(
        spacing: MatixSpacing.s,
        children: [
          for (final a in config.aliasDueno)
            InputChip(
              label: Text(a),
              onDeleted: () => _guardar(ref, [
                for (final x in config.aliasDueno)
                  if (x != a) x,
              ]),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 16),
            label: const Text('Agregar'),
            onPressed: () async {
              final ctrl = TextEditingController();
              final nuevo = await showDialog<String>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Tu nombre como sale en el banco'),
                  content: TextField(
                    controller: ctrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Por ejemplo: Juan Pérez',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, ctrl.text),
                      child: const Text('Agregar'),
                    ),
                  ],
                ),
              );
              if (nuevo == null || nuevo.trim().isEmpty) return;
              await _guardar(ref, [...config.aliasDueno, nuevo.trim()]);
            },
          ),
        ],
      ),
    ],
  );

  Future<void> _guardar(WidgetRef ref, List<String> alias) async {
    await ref.read(capturaAutoRepoProvider).fijarAlias(alias);
    ref.invalidate(configCapturaProvider);
  }
}

class _QueCapta extends StatelessWidget {
  const _QueCapta();

  @override
  Widget build(BuildContext context) {
    final filas = [
      ('Compra con tarjeta BCP o Sip', 'Sí', 'Si el banco avisa'),
      ('Yapeo que envías desde BCP', 'Desde tu mínimo', 'Sí'),
      ('Yapeo que te envían', 'No', 'Sí'),
      ('Plin que envías', 'Sí', 'Sí'),
      ('Plin que te envían', 'No', 'Sí'),
      ('Wardadito, pago de tarjeta', 'Sí', 'Depende'),
    ];
    TextStyle base = TextStyle(fontSize: 13, color: MatixColors.text);
    TextStyle cab = base.copyWith(fontWeight: FontWeight.w700);
    return _Seccion(
      titulo: 'Qué capta cada vía',
      icono: Icons.info_outline,
      children: [
        Table(
          columnWidths: const {0: FlexColumnWidth(2.2)},
          children: [
            TableRow(
              children: [
                Text('Movimiento', style: cab),
                Text('Correo', style: cab),
                Text(esIos ? 'Avisos (solo Android)' : 'Avisos', style: cab),
              ],
            ),
            for (final f in filas)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(f.$1, style: base),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(f.$2, style: base),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(f.$3, style: base),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: MatixSpacing.s),
        Text(
          'Lo que pagas en efectivo y lo que te depositan en el banco no '
          'llega por ninguna vía: anótalo a mano.',
          style: TextStyle(fontSize: 13, color: MatixColors.muted, height: 1.4),
        ),
      ],
    );
  }
}

/// Tarjeta de Plata: lo pendiente de la captura automática, o la invitación
/// a prenderla si aún no está conectada. Nada si todo está al día.
class TarjetaCapturas extends ConsumerWidget {
  const TarjetaCapturas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(pendientesCapturaProvider);
    final cfg = ref.watch(configCapturaProvider).valueOrNull;
    final lector = ref.watch(lectorActivoProvider).valueOrNull ?? false;
    final porRevisar = p.porRevisar.length;
    final sinCat = p.sinCategoria.length;
    final raros = p.noEntendido.length;
    final String titulo;
    final IconData icono;
    final Widget destino;
    if (porRevisar + sinCat + raros > 0) {
      titulo = [
        if (porRevisar > 0) '$porRevisar por revisar',
        if (sinCat > 0) '$sinCat sin categoría',
        if (raros > 0) '$raros sin entender',
      ].join(' · ');
      icono = Icons.inbox_outlined;
      destino = BandejaCapturasScreen(
        pestana: porRevisar > 0 ? 0 : (sinCat > 0 ? 1 : 2),
      );
    } else if (cfg != null && cfg.ultimoLatidoCorreo == null && !lector) {
      titulo = 'Que tus yapeos y compras se anoten solos';
      icono = Icons.auto_awesome_outlined;
      destino = const CapturaAutoScreen();
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: MatixSpacing.m),
      child: Card(
        child: ListTile(
          leading: Icon(icono, color: MatixColors.accent),
          title: Text(
            titulo,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Tacto.ligero();
            Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => destino));
          },
        ),
      ),
    );
  }
}
