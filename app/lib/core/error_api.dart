/// Error de una operación con los datos (Supabase), con un código al estilo
/// HTTP para que la UI decida qué decir: 404 ya no está, 409 conflicto,
/// 503 sin conexión. `message` ya viene listo para mostrarse.
class MatixApiException implements Exception {
  MatixApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;
  @override
  String toString() => 'MatixApiException($statusCode): $message';
}
