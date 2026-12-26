import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/matix_client.dart';
import '../config.dart';
import '../core/undo_snackbar.dart';
import '../features/sueno/application/acciones_sueno.dart';
import '../features/avisos/avisos_locales.dart';
import '../features/autoupdate/data/update_service.dart';
import '../features/autoupdate/presentation/update_dialog.dart';
import '../features/autoupdate/providers/update_providers.dart';
import '../features/apuntes/presentation/apuntes_list_screen.dart';
import '../features/finanzas/presentation/finanzas_screen.dart';
import '../features/metas/presentation/mis_metas_screen.dart';
import '../features/vida/presentation/vida_screen.dart';
import '../features/matix/data/accion_dispositivo.dart';
import '../features/matix/presentation/dispositivo_confirmacion.dart';
import '../features/matix/presentation/matix_chat_screen.dart';
import '../features/matix/providers/dispositivo_providers.dart';
import '../features/matix/providers/asistente_providers.dart';
import '../features/matix/providers/navegacion_matix_provider.dart';
import '../features/mascota/presentation/mascota_burbuja.dart';
import '../features/mascota/providers/mascota_providers.dart';
import '../theme/matix_colors.dart';
import '../theme/matix_spacing.dart';
import 'ajustes_screen.dart';
import '../widgets/matix_personaje.dart';
import 'agenda_screen.dart';
import '../features/hoy/presentation/hoy_screen.dart';
import '../features/captura/presentation/captura_sheet.dart';
import 'pestana_provider.dart';
import 'universidad_screen.dart';
import '../core/universidad_activa.dart';
import '../features/universidad/application/universidad_interruptor.dart';
import '../core/error_amable.dart';
import '../core/movimiento.dart';
import '../widgets/animados.dart';

/// Cáscara principal: barra inferior fija + IndexedStack que preserva el
/// estado de cada sección al cambiar de pestaña.
///
/// Barra fija del rediseño (11-dic-2026):
///
///   Hoy · Agenda · [Matix] · Vida · Más
///
/// Matix al centro es el personaje (esfera violeta). Las áreas (Finanzas,
/// Nutrición, Proyectos, Apuntes) se abren desde Vida.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.client});

  final MatixClient client;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  bool _dialogoUpdateMostrado = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      limpiarAvisosSiUniversidadApagada(ref);
      ref.read(avisosLocalesProvider.notifier).iniciar();
      ref.read(accionesSuenoProvider).alVolver();
    });
    // Sin cerebro (Railway ya no existe) no hay nada que pinguear.
    if (MatixConfig.cerebroActivo) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pingCerebro());
    }
  }

  /// Abre la sección que pidió Matix desde el chat. Si está en la barra
  /// (la que eligió el usuario) es un cambio de pestaña; si no, se empuja
  /// como ruta, igual que cuando se abre desde Inicio.
  void _ir(int i) => ref.read(pestanaProvider.notifier).state = i;

  void _navegarMatix(SeccionMatix seccion) {
    void push(Widget w) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    switch (seccion) {
      case SeccionMatix.inicio:
        _ir(0);
      case SeccionMatix.tareas:
        ref.read(vistaAgendaProvider.notifier).state = VistaAgenda.hoy;
        _ir(1);
      case SeccionMatix.calendario:
        ref.read(vistaAgendaProvider.notifier).state = VistaAgenda.mes;
        _ir(1);
      case SeccionMatix.matix:
        _ir(2);
      case SeccionMatix.ajustes:
        _ir(4);
      case SeccionMatix.proyectos:
        // Proyectos vive dentro de Metas (Revision_Apartados §2).
        push(const MisMetasScreen());
      case SeccionMatix.finanzas:
        push(const FinanzasScreen());
      case SeccionMatix.apuntes:
        push(const ApuntesListScreen());
      case SeccionMatix.universidad:
        if (ref.read(universidadActivaProvider)) {
          push(const UniversidadScreen());
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Universidad está apagada. La activas en Más, Avanzado.',
              ),
            ),
          );
        }
    }
  }

  Future<void> _pingCerebro() async {
    try {
      final info = await widget.client.health();
      debugPrint('Cerebro OK: $info');
    } catch (e) {
      if (!mounted) return;
      mostrarAviso(
        context,
        'No se pudo contactar al cerebro. ${explicarError(e)}',
        accion: 'Reintentar',
        alTocar: _pingCerebro,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Escuchamos el resultado del chequeo de update. La primera vez
    // que llega "hay actualización", mostramos el diálogo. Después
    // queda un banner discreto persistente hasta que la instale o
    // cierre la sesión.
    ref.listen<AsyncValue<UpdateCheckResult>>(updateCheckProvider, (
      prev,
      next,
    ) {
      next.whenData((result) {
        if (result is HayActualizacion && !_dialogoUpdateMostrado) {
          _dialogoUpdateMostrado = true;
          // Microtarea para evitar mostrar el dialog durante el build.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            mostrarUpdateDialog(
              context,
              info: result.info,
              buildLocal: result.buildLocal,
            );
          });
        }
      });
    });
    // Forzamos el primer read del provider para que dispare el
    // chequeo. `watch` haría rebuild en cada cambio; con read solo
    // levantamos el FutureProvider la primera vez.
    ref.watch(updateCheckProvider);

    // Navegación pedida desde el chat de Matix ("llévame a Universidad").
    // One-shot: consumimos el objetivo y abrimos la sección tras el frame
    // (evita navegar en medio del build).
    ref.listen<SeccionMatix?>(objetivoNavegacionProvider, (_, next) {
      if (next == null) return;
      ref.read(objetivoNavegacionProvider.notifier).state = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navegarMatix(next);
      });
    });

    // Acción de teléfono propuesta por Matix (Capa 6 · Fase 1). Se atiende
    // aquí, en la cáscara, para que funcione venga del chat de texto O de
    // manos libres (voz): ambos usan el mismo `chatMatixProvider`, y HomeShell
    // sigue montado debajo de la pantalla de voz. Un solo listener evita el
    // doble disparo que habría con uno por pantalla. One-shot.
    ref.listen<AccionDispositivo?>(accionDispositivoProvider, (_, next) {
      if (next == null) return;
      ref.read(accionDispositivoProvider.notifier).state = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) manejarAccionDispositivo(context, ref, next);
      });
    });

    // Despedida al salir (dosificada): al intentar cerrar la app desde la raíz,
    // si toca, la mascota se despide un instante antes de cerrar. Si no toca
    // (silencio / muy seguido / apagada), cierra al toque, sin fricción.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final mostro = await ref
            .read(mascotaControllerProvider.notifier)
            .prepararDespedida();
        if (mostro)
          await Future<void>.delayed(const Duration(milliseconds: 1300));
        await SystemNavigator.pop();
      },
      child: Scaffold(
        // Permite que el círculo elevado de Matix "sobresalga" sobre el body
        // sin recortarse.
        extendBody: true,
        body: Stack(
          children: [
            PestanasPerezosas(
              indice: ref.watch(pestanaProvider),
              pestanas: const [
                HoyScreen(),
                AgendaScreen(),
                MatixChatScreen(),
                VidaScreen(),
                AjustesScreen(),
              ],
            ),
            // Burbuja de la mascota: flota sobre el contenido, encima de la
            // barra inferior. Si no hay mensaje, no ocupa ni intercepta nada.
            Positioned(
              left: 0,
              right: 0,
              // Encima de la barra y de la cabeza de Matix que sobresale.
              bottom:
                  MatixLayout.altoBarra(context) + MatixLayout.salienteMatix,
              child: const MascotaBurbuja(),
            ),
          ],
        ),
        bottomNavigationBar: _MatixBottomNav(
          currentIndex: ref.watch(pestanaProvider),
          chatDisponible: ref.watch(chatDisponibleProvider),
          onTap: _ir,
          onCapturar: () => abrirCaptura(context),
        ),
      ),
    );
  }
}

/// Banner debug-mode que muestra a qué cerebro apunta la app.
class ConfigBanner extends StatelessWidget {
  const ConfigBanner({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MatixConfig.env != 'dev') return child;
    return Banner(
      message: MatixConfig.env,
      location: BannerLocation.topEnd,
      child: child,
    );
  }
}

// ─── Bottom nav custom ──────────────────────────────────────────────────────

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.isCenter = false,
  });
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool isCenter;
}

/// La barra de abajo, sola, para medir su alto en pruebas (el espacio final
/// de las pestañas, [MatixLayout.alturaBarraNav], tiene que cubrirla).
@visibleForTesting
Widget barraNavegacionParaPrueba() => _MatixBottomNav(
  currentIndex: 0,
  onTap: (_) {},
  onCapturar: () {},
  chatDisponible: false,
);

class _MatixBottomNav extends StatelessWidget {
  const _MatixBottomNav({
    required this.currentIndex,
    required this.onTap,
    required this.onCapturar,
    required this.chatDisponible,
  });
  final int currentIndex;

  /// Mantener presionado el centro abre el chat (con IA o el asistente).
  final bool chatDisponible;
  final ValueChanged<int> onTap;

  /// Toque en Matix: la hoja de anotar. Mantener presionado abre el chat.
  final VoidCallback onCapturar;

  static const items = <_NavItem>[
    _NavItem(
      label: 'Hoy',
      icon: Icons.wb_sunny_outlined,
      activeIcon: Icons.wb_sunny,
    ),
    _NavItem(
      label: 'Agenda',
      icon: Icons.calendar_today_outlined,
      activeIcon: Icons.calendar_today,
    ),
    _NavItem(
      label: 'Matix',
      icon: Icons.auto_awesome,
      activeIcon: Icons.auto_awesome,
      isCenter: true,
    ),
    _NavItem(
      label: 'Vida',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
    ),
    _NavItem(
      label: 'Más',
      icon: Icons.more_horiz,
      activeIcon: Icons.more_horiz,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MatixColors.bg,
        border: Border(top: BorderSide(color: MatixColors.hairline, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: items[i].isCenter
                      ? _CenterTab(
                          active: i == currentIndex,
                          onTap: onCapturar,
                          // Con el chat apagado, el botón solo anota.
                          onLongPress: chatDisponible
                              ? () {
                                  Tacto.fuerte();
                                  onTap(i);
                                }
                              : null,
                        )
                      : _SideTab(
                          item: items[i],
                          active: i == currentIndex,
                          onTap: () {
                            if (i != currentIndex) Tacto.ligero();
                            onTap(i);
                          },
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideTab extends StatelessWidget {
  const _SideTab({
    required this.item,
    required this.active,
    required this.onTap,
  });
  final _NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? MatixColors.accent : MatixColors.muted;
    return InkResponse(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: duracionMov(context, MovMatix.corta),
              curve: MovMatix.curva,
              padding: active
                  ? const EdgeInsets.symmetric(horizontal: 14, vertical: 4)
                  : const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
              decoration: BoxDecoration(
                color: active
                    ? MatixColors.accent.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(
                active ? item.activeIcon : item.icon,
                size: 22,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: 0.1,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterTab extends StatelessWidget {
  const _CenterTab({
    required this.active,
    required this.onTap,
    this.onLongPress,
  });
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final mantener = onLongPress;
    return Semantics(
      button: true,
      label: mantener == null
          ? 'Matix: anotar algo'
          : 'Matix: anotar algo. Mantén presionado para conversar',
      child: InkResponse(
        onTap: onTap,
        onLongPress: mantener == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                mantener();
              },
        radius: 40,
        // El personaje sobresale ~24 px por encima de la barra.
        child: Transform.translate(
          offset: const Offset(0, -24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: MatixColors.purple.withValues(alpha: 0.30),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                // Respira suave: invita a anotar sin gritar.
                child: const Pulso(child: MatixPersonaje(size: 62)),
              ),
              const SizedBox(height: 2),
              Text(
                'Matix',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: active ? MatixColors.purple : MatixColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Las pestañas de la barra: cada una se construye la primera vez que se
/// abre (así su entrada escalonada se ve, no corre a escondidas al
/// arrancar), se conserva después como en un IndexedStack, y al cambiar
/// entra con un fundido corto. Las de atrás quedan sin tickers.
class PestanasPerezosas extends StatefulWidget {
  const PestanasPerezosas({
    super.key,
    required this.indice,
    required this.pestanas,
  });

  final int indice;
  final List<Widget> pestanas;

  @override
  State<PestanasPerezosas> createState() => _PestanasPerezosasState();
}

class _PestanasPerezosasState extends State<PestanasPerezosas>
    with SingleTickerProviderStateMixin {
  late final Set<int> _abiertas = {widget.indice};
  late final AnimationController _fundido = AnimationController(
    vsync: this,
    duration: MovMatix.corta,
    value: 1,
  );

  @override
  void didUpdateWidget(PestanasPerezosas old) {
    super.didUpdateWidget(old);
    if (old.indice != widget.indice) {
      _abiertas.add(widget.indice);
      if (!menosMovimiento(context)) _fundido.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fundido.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _fundido, curve: MovMatix.curva),
      child: IndexedStack(
        index: widget.indice,
        children: [
          for (var i = 0; i < widget.pestanas.length; i++)
            _abiertas.contains(i)
                ? TickerMode(
                    enabled: i == widget.indice,
                    child: widget.pestanas[i],
                  )
                : const SizedBox.shrink(),
        ],
      ),
    );
  }
}
