import 'dart:async' as async;
import 'dart:io' as io;

import 'package:http/http.dart' as http;

import '../../core/errors/domain_exception.dart';
import '../../core/errors/network_exceptions.dart';

/// Traduce errores crudos de `http`/`dart:async` a excepciones de dominio
/// entendibles por la capa de presentación.
class HttpExceptionHandler {
  const HttpExceptionHandler({
    this.timeout = const Duration(seconds: 60),
    this.timeoutMessage,
    this.networkMessage,
  });

  final Duration timeout;
  final String? timeoutMessage;
  final String? networkMessage;

  Future<T> ejecutar<T>(
    Future<T> Function() accion, {
    Duration? timeout,
    String? timeoutMessage,
    String? networkMessage,
  }) async {
    final mensajeTimeout = timeoutMessage ?? this.timeoutMessage;
    final mensajeRed = networkMessage ?? this.networkMessage;

    try {
      return await accion().timeout(timeout ?? this.timeout);
    } on async.TimeoutException {
      throw TimeoutException(
        mensajeTimeout ??
            'La IA tardó demasiado en responder. '
                'Intenta con una foto más ligera.',
      );
    } on http.ClientException {
      throw NetworkException(
        mensajeRed ??
            'No pudimos conectar con el servidor de EduGuía. '
                'Revisa tu internet e intenta de nuevo.',
      );
    } on io.SocketException {
      throw NetworkException(
        mensajeRed ??
            'No pudimos conectar con el servidor de EduGuía. '
                'Revisa tu internet e intenta de nuevo.',
      );
    } on io.HandshakeException {
      throw const NetworkException(
        'No pudimos establecer una conexión segura con EduGuía. '
        'Revisa tu red e intenta de nuevo.',
      );
    } on DomainException {
      rethrow;
    } catch (_) {
      // Un error inesperado (por ejemplo, datos con formato inválido) no es
      // un problema de conexión: no se le dice al papá que revise su internet.
      throw const ServerException(
        'Algo salió mal al leer la respuesta. Intenta de nuevo.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }
}
