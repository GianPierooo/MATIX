import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api/matix_client.dart';
import 'error_amable.dart';

/// Mensaje único para cuando el teléfono no llega a Supabase (el mismo que
/// da [explicarError] para un fallo de red).
final kSinConexion = explicarError(const SocketException(''));

/// Mensaje genérico para un fallo que no sabemos explicar mejor.
final kFalloGenerico = explicarError(null);

/// True si [e] es un fallo de red (sin internet, DNS, tiempo agotado).
bool esErrorDeRed(Object e) =>
    e is SocketException ||
    e is TimeoutException ||
    e is HttpException ||
    e is http.ClientException ||
    e is AuthRetryableFetchException;

/// Texto para el usuario a partir de cualquier error.
///
/// Diferencia con [explicarError]: un [MatixApiException] hoy casi siempre
/// viene de Supabase ya traducido por `conErroresLegibles` ("Ya tienes 3
/// proyectos activos", "Eso ya no está en el hub", "no hay conexión"), así
/// que se muestra su mensaje tal cual en vez de "necesitaba el servidor".
String textoDeError(Object e) {
  if (e is MatixApiException) return e.message;
  if (esErrorDeRed(e)) return kSinConexion;
  return explicarError(e);
}
