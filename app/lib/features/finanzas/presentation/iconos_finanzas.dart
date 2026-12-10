import 'package:flutter/material.dart';

import '../domain/catalogo_finanzas.dart';

/// Clave de ícono de `fin_categorias.icono` → ícono de Material. Una clave
/// desconocida cae en "otros".
IconData iconoCategoria(String? clave) => switch (clave) {
      'comida' => Icons.restaurant_outlined,
      'transporte' => Icons.directions_bus_outlined,
      'casa' => Icons.home_outlined,
      'servicios' => Icons.bolt_outlined,
      'salud' => Icons.favorite_outline,
      'universidad' => Icons.school_outlined,
      'ocio' => Icons.celebration_outlined,
      'compras' => Icons.shopping_bag_outlined,
      'suscripciones' => Icons.autorenew,
      'personal' => Icons.face_outlined,
      'envios' => Icons.send_outlined,
      'sueldo' => Icons.work_outline,
      'extra' => Icons.handyman_outlined,
      'regalo' => Icons.card_giftcard_outlined,
      'reembolso' => Icons.replay_outlined,
      _ => Icons.category_outlined,
    };

/// Claves que se pueden elegir al crear una categoría nueva.
const List<String> clavesIconoCategoria = [
  'comida', 'transporte', 'casa', 'servicios', 'salud', 'universidad',
  'ocio', 'compras', 'suscripciones', 'personal', 'envios', 'sueldo',
  'extra', 'regalo', 'reembolso', 'otros',
];

IconData iconoCuenta(TipoCuenta tipo) => switch (tipo) {
      TipoCuenta.efectivo => Icons.payments_outlined,
      TipoCuenta.billetera => Icons.phone_iphone,
      TipoCuenta.banco => Icons.account_balance_outlined,
      TipoCuenta.tarjeta => Icons.credit_card,
    };
