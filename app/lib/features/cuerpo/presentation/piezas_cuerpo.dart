/// Piezas que comparten Entreno, Comida y Sueño dentro de Cuerpo: la
/// tarjeta protagonista, sus botones, las píldoras y las filas de avance.
library;

import 'package:flutter/material.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';

/// Degradados de la tarjeta protagonista (oscuros en los dos temas: el texto
/// siempre va en blanco).
const heroeEntreno = [Color(0xFF1A1630), Color(0xFF3A1D2B), Color(0xFF7A3216)];
const heroeComida = [Color(0xFF0B2530), Color(0xFF0E3F42), Color(0xFF12665C)];
const heroeCalma = [Color(0xFF171C2E), Color(0xFF232B45), Color(0xFF35406A)];
const heroeHecho = [Color(0xFF0C2620), Color(0xFF12402F), Color(0xFF1C6A47)];

const _tenueHeroe = Color(0xD9FFFFFF);

/// Aire al final de las listas de Cuerpo: lo que ocupa la barra del sistema
/// más un respiro, para que el último botón nunca quede tapado.
double finDeLista(BuildContext context) =>
    MediaQuery.viewPaddingOf(context).bottom + 32;

/// La acción de ahora: una sola por pestaña.
class HeroeCuerpo extends StatelessWidget {
  const HeroeCuerpo({
    super.key,
    required this.colores,
    required this.antetitulo,
    required this.titulo,
    this.motivo,
    this.children = const [],
  });
  final List<Color> colores;
  final String antetitulo;
  final String titulo;
  final String? motivo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: duracionMov(context, MovMatix.media),
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colores,
      ),
      border: MatixColors.esOscuro
          ? Border.all(color: const Color(0x1FFFFFFF))
          : null,
      boxShadow: MatixColors.esOscuro
          ? null
          : [
              BoxShadow(
                color: colores.first.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          antetitulo,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _tenueHeroe,
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          header: true,
          child: Text(
            titulo,
            style: const TextStyle(
              fontSize: 28,
              height: 1.12,
              letterSpacing: -0.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        if (motivo != null && motivo!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            motivo!,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.35,
              color: _tenueHeroe,
            ),
          ),
        ],
        ...children,
      ],
    ),
  );
}

/// Botón de la tarjeta protagonista: blanco (principal) o translúcido.
class BotonHeroe extends StatelessWidget {
  const BotonHeroe(
    this.texto, {
    super.key,
    required this.onTap,
    this.principal = true,
  });
  final String texto;
  final VoidCallback? onTap;
  final bool principal;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: principal ? Colors.white : const Color(0x2EFFFFFF),
      foregroundColor: principal ? const Color(0xFF1A1630) : Colors.white,
      disabledBackgroundColor: const Color(0x2EFFFFFF),
      disabledForegroundColor: _tenueHeroe,
      minimumSize: const Size.fromHeight(52),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
    ),
    onPressed: onTap,
    child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// Enlace discreto debajo del botón principal.
class EnlaceHeroe extends StatelessWidget {
  const EnlaceHeroe(this.texto, {super.key, required this.onTap});
  final String texto;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(44),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    onPressed: onTap,
    child: Text(texto),
  );
}

/// Píldora para ajustar con un toque.
class PildoraAjuste extends StatelessWidget {
  const PildoraAjuste(
    this.texto, {
    super.key,
    required this.activa,
    required this.color,
    required this.onTap,
  });
  final String texto;
  final bool activa;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: activa,
    child: Material(
      color: activa ? color : MatixColors.card,
      shape: StadiumBorder(
        side: BorderSide(color: activa ? color : MatixColors.hairline),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          Tacto.ligero();
          onTap();
        },
        child: Container(
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: activa ? FontWeight.w700 : FontWeight.w500,
              color: activa ? MatixColors.tintaSobre(color) : MatixColors.text,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Fila de píldoras que corre de borde a borde de la pantalla.
class FilaPildoras extends StatelessWidget {
  const FilaPildoras({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) => children[i],
    ),
  );
}

/// Tarjeta neutra de Cuerpo.
class TarjetaCuerpo extends StatelessWidget {
  const TarjetaCuerpo({
    super.key,
    this.titulo,
    this.derecha,
    required this.children,
  });
  final String? titulo;
  final Widget? derecha;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: MatixColors.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: MatixColors.hairline),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titulo != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    titulo!,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                ),
                ?derecha,
              ],
            ),
          ...children,
        ],
      ),
    ),
  );
}

/// "Proteína ▬▬▬──── 30 de 110 g".
class FilaAvance extends StatelessWidget {
  const FilaAvance({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.texto,
    required this.color,
  });
  final String etiqueta;
  final double valor;
  final String texto;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(
            etiqueta,
            maxLines: 1,
            style: TextStyle(fontSize: 13.5, color: MatixColors.text),
          ),
        ),
        Expanded(
          child: BarraAnimada(
            valor: valor.isFinite ? valor.clamp(0.0, 1.0) : 0,
            color: color,
            alto: 7,
            fondo: MatixColors.cardHi,
          ),
        ),
        Container(
          constraints: const BoxConstraints(minWidth: 84),
          padding: const EdgeInsets.only(left: 8),
          child: Text(
            texto,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              color: MatixColors.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Entrada discreta a otra pantalla.
class FilaAcceso extends StatelessWidget {
  const FilaAcceso({
    super.key,
    required this.icono,
    required this.titulo,
    this.detalle,
    required this.onTap,
  });
  final IconData icono;
  final String titulo;
  final String? detalle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        child: Row(
          children: [
            Icon(icono, size: 22, color: MatixColors.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                  if (detalle != null)
                    Text(
                      detalle!,
                      style: TextStyle(fontSize: 13, color: MatixColors.muted),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: MatixColors.muted),
          ],
        ),
      ),
    ),
  );
}
