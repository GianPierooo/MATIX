/// Traduce una excepción a una frase corta en español para mostrarla en
/// pantalla. Nunca enseña la traza ni el nombre técnico de la excepción
/// (PostgrestException, SocketException, ...): el detalle va al log, no al
/// usuario.
library;

import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../api/matix_client.dart';
import 'supabase/supabase_base.dart';

/// Frase amable para [e]. Ej.: `'No pude guardarlo. ${explicarError(e)}'`.
String explicarError(Object? e) {
  if (e == null) return 'Algo falló. Inténtalo otra vez.';
  if (e is SocketException || e is HandshakeException) {
    return 'Parece que no hay internet. Revisa tu conexión y vuelve a probar.';
  }
  if (e is TimeoutException) {
    return 'Tardó demasiado en responder. Vuelve a probar en un rato.';
  }
  if (e is SupabaseNoConfigurado) {
    return 'Esta versión no tiene la base de datos configurada.';
  }
  if (e is PostgrestException || e is AuthException || e is StorageException) {
    return 'La base de datos no respondió bien. Vuelve a probar en un rato.';
  }
  if (e is MatixApiException) {
    // statusCode 0 = el servidor (cerebro) no está. Los demás vienen de
    // Supabase ya traducidos (`conErroresLegibles`): "Ya tienes 3 proyectos
    // activos", "Eso ya no está en el hub", "No hay conexión"...
    return e.statusCode == 0
        ? 'Esta función necesitaba el servidor, que ya no está activo.'
        : e.message;
  }
  final texto = e.toString().toLowerCase();
  if (texto.contains('socketexception') ||
      texto.contains('failed host lookup') ||
      texto.contains('connection refused') ||
      texto.contains('network is unreachable') ||
      texto.contains('clientexception')) {
    return 'Parece que no hay internet. Revisa tu conexión y vuelve a probar.';
  }
  if (texto.contains('permission') || texto.contains('permiso')) {
    return 'Falta un permiso del teléfono. Revísalo en los ajustes de Android.';
  }
  return 'Algo falló. Inténtalo otra vez.';
}
