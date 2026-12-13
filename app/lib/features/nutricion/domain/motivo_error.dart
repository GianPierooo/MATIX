/// El motivo de un fallo en palabras de persona, para los mensajes de
/// Nutrición ("No pude registrar." y luego el motivo).
///
/// Sin internet, Supabase lanza `ClientException`/`SocketException` con un
/// texto técnico largo ("Failed host lookup: ..."); eso no se le muestra al
/// usuario. Los errores de la base se resumen con su código, que sí sirve
/// para reportarlo.
String motivoError(Object e) {
  final t = e.toString();
  const red = [
    'SocketException',
    'ClientException',
    'Failed host lookup',
    'Connection closed',
    'Connection refused',
    'Connection reset',
    'Network is unreachable',
    'TimeoutException',
    'HandshakeException',
  ];
  if (red.any(t.contains)) {
    return 'Parece que no hay internet. Revisa tu conexión e inténtalo de '
        'nuevo.';
  }
  final codigo = RegExp(r'code: (\w+)').firstMatch(t)?.group(1);
  if (t.contains('PostgrestException') && codigo != null) {
    return 'La base respondió con un error (código $codigo). Inténtalo de '
        'nuevo en un rato.';
  }
  return 'Algo falló. Inténtalo de nuevo en un rato.';
}
