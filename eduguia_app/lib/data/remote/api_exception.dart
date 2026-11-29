import '../../core/errors/network_exceptions.dart';

/// Error devuelto por la API HTTP de EduGuía con el formato
/// `{ error: { code, message, details } }`.
///
/// Extiende [ServerException] para que la capa de presentación trate igual
/// los errores del backend real y los del repositorio simulado.
class ApiException extends ServerException {
  const ApiException(
    super.message, {
    super.code = 'ERROR_API',
    super.statusCode,
    super.details,
  });

  int? get status => statusCode;

  @override
  String toString() => message;
}
