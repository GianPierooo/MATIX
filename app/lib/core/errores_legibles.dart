import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api/matix_client.dart';

/// Mensaje único para cuando el teléfono no llega a Supabase.
const kSinConexion =
    'No hay conexión. Revisa tu internet e inténtalo de nuevo.';

/// Mensaje genérico para un fallo que no sabemos explicar mejor. Nunca se
/// muestra el texto crudo de la excepción (trae nombres de clases y hosts).
const kFalloGenerico = 'Algo falló. Inténtalo de nuevo.';

/// True si [e] es un fallo de red (sin internet, DNS, tiempo agotado).
bool esErrorDeRed(Object e) =>
    e is SocketException ||
    e is TimeoutException ||
    e is HttpException ||
    e is http.ClientException ||
    e is AuthRetryableFetchException;

/// Texto para el usuario a partir de cualquier error: el mensaje legible
/// de [MatixApiException], "no hay conexión" si es de red, o uno genérico.
String textoDeError(Object e) {
  if (e is MatixApiException) return e.message;
  if (esErrorDeRed(e)) return kSinConexion;
  return kFalloGenerico;
}
