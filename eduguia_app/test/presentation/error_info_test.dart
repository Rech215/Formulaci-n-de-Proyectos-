import 'package:eduguia_app/core/errors/domain_exception.dart';
import 'package:eduguia_app/core/errors/network_exceptions.dart';
import 'package:eduguia_app/presentation/widgets/error_info.dart';
import 'package:flutter_test/flutter_test.dart';

ServerException servidor(String code, {int? status}) =>
    ServerException('Mensaje del servidor.', code: code, statusCode: status);

void main() {
  test('LIMITE_DIARIO invita a Premium al gratuito y al historial al Premium', () {
    final gratuito = infoDeError(servidor('LIMITE_DIARIO', status: 429));
    expect(gratuito.titulo, contains('gratis'));
    expect(gratuito.mensaje, contains('medianoche'));
    expect(gratuito.acciones, contains(AccionError.premium));

    final premium = infoDeError(servidor('LIMITE_DIARIO'), esPremium: true);
    expect(premium.acciones, isNot(contains(AccionError.premium)));
    expect(premium.acciones, contains(AccionError.historial));
  });

  test('LIMITE_FUERA_DE_ALCANCE sugiere otra foto', () {
    final info = infoDeError(servidor('LIMITE_FUERA_DE_ALCANCE', status: 429));
    expect(info.titulo, contains('matemáticas'));
    expect(info.acciones.first, AccionError.nuevaFoto);
  });

  test('PREMIUM_REQUERIDO lleva a Premium', () {
    expect(
      infoDeError(servidor('PREMIUM_REQUERIDO', status: 403)).acciones.first,
      AccionError.premium,
    );
  });

  test('IA_TIMEOUT y el timeout local se explican igual y permiten reintentar', () {
    for (final error in <DomainException>[
      servidor('IA_TIMEOUT', status: 504),
      const TimeoutException(),
    ]) {
      final info = infoDeError(error);
      expect(info.titulo, 'La IA tardó demasiado');
      expect(info.acciones, <AccionError>[AccionError.reintentar]);
    }
  });

  test('los 502 de la IA muestran "No pudimos preparar la guía"', () {
    for (final code in <String>[
      'IA_NO_DISPONIBLE',
      'RESPUESTA_IA_INVALIDA',
      'RESPUESTA_IA_NO_PERMITIDA',
    ]) {
      expect(infoDeError(servidor(code, status: 502)).titulo, 'No pudimos preparar la guía');
    }
  });

  test('sin conexión, sesión expirada, foto inválida y errores desconocidos', () {
    expect(infoDeError(const NetworkException()).titulo, 'Sin conexión');
    expect(
      infoDeError(servidor('NO_AUTORIZADO', status: 401)).acciones,
      <AccionError>[AccionError.iniciarSesion],
    );
    expect(infoDeError(servidor('FORMATO_IMAGEN_INVALIDO', status: 415)).titulo, 'Revisa la foto');
    expect(infoDeError(servidor('OTRO', status: 500)).titulo, contains('nuestro lado'));
    expect(infoDeError(const DomainException('x')).titulo, 'Algo salió mal');
    expect(infoDeError(null).mensaje, isNotEmpty);
  });
}
