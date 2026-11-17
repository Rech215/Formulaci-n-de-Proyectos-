import 'domain_exception.dart';

/// No hay conexión a internet o el dispositivo no pudo alcanzar el servidor.
class NetworkException extends DomainException {
  const NetworkException([
    super.message =
        'No hay conexión a internet. Revisa tu red e intenta de nuevo.',
  ]);
}

/// La operación tardó más de lo permitido (por ejemplo, la IA no respondió).
class TimeoutException extends DomainException {
  const TimeoutException([
    super.message =
        'La IA tardó demasiado en responder. Intenta con una foto más ligera.',
  ]);
}

/// El servidor respondió con un error de negocio o con datos inválidos.
///
/// [code] es el código del contrato (`LIMITE_DIARIO`, `PREMIUM_REQUERIDO`,
/// `IA_TIMEOUT`, ...) y [details] la información adicional que lo acompaña.
class ServerException extends DomainException {
  const ServerException(
    super.message, {
    this.code,
    this.statusCode,
    this.details,
  });

  final String? code;
  final int? statusCode;
  final Object? details;

  bool get esNoAutorizado => statusCode == 401 || code == 'NO_AUTORIZADO';

  bool get esLimiteDiario => code == 'LIMITE_DIARIO';

  bool get esPremiumRequerido => code == 'PREMIUM_REQUERIDO';

  bool get esTimeoutIA => code == 'IA_TIMEOUT';

  @override
  String toString() => message;
}
