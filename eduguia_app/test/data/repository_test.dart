import 'package:eduguia_app/core/errors/network_exceptions.dart';
import 'package:eduguia_app/data/repositories/in_memory_edu_guia_repository.dart';
import 'package:eduguia_app/data/repositories/mock_edu_guia_repository.dart';
import 'package:eduguia_app/domain/entities/suscripcion.dart';
import 'package:flutter_test/flutter_test.dart';

/// El repositorio en memoria (que usan los mocks) debe respetar las mismas
/// reglas que el backend.
void main() {
  late InMemoryEduGuiaRepository repo;

  setUp(() => repo = InMemoryEduGuiaRepository());

  test('registra solo con datos del papá y evita correos duplicados', () async {
    final padre = await repo.registrarPadre(
      nombre: 'Laura',
      correo: 'laura@mail.com',
      password: 'secreto123',
    );
    final suscripcion = await repo.obtenerSuscripcion(padre.id);
    expect(suscripcion.tipoPlan, TipoPlan.gratuito);
    expect(suscripcion.limiteDiario, 2);

    expect(
      () => repo.registrarPadre(
        nombre: 'Otra',
        correo: 'LAURA@mail.com',
        password: 'secreto123',
      ),
      throwsA(
        isA<ServerException>().having((e) => e.code, 'code', 'CORREO_DUPLICADO'),
      ),
    );
  });

  test('exige contraseña de 8 caracteres y credenciales correctas', () async {
    expect(
      () => repo.registrarPadre(nombre: 'Ana', correo: 'ana@mail.com', password: '1234567'),
      throwsA(isA<ServerException>()),
    );

    await repo.registrarPadre(nombre: 'Ana', correo: 'ana@mail.com', password: '12345678');
    expect(
      () => repo.iniciarSesion(correo: 'ana@mail.com', password: 'otra-clave'),
      throwsA(isA<ServerException>().having((e) => e.esNoAutorizado, '401', isTrue)),
    );
    final padre = await repo.iniciarSesion(correo: 'ana@mail.com', password: '12345678');
    expect(padre.correo, 'ana@mail.com');
  });

  test('gratuito: el 3er análisis del día responde LIMITE_DIARIO', () async {
    final padre = await repo.registrarPadre(
      nombre: 'Laura',
      correo: 'cupo@mail.com',
      password: 'secreto123',
    );

    await repo.analizarTarea(padreId: padre.id, imagenPath: 'a.jpg');
    await repo.analizarTarea(padreId: padre.id, imagenPath: 'b.jpg', gradoEscolar: '2');

    expect(
      () => repo.analizarTarea(padreId: padre.id, imagenPath: 'c.jpg'),
      throwsA(
        isA<ServerException>()
            .having((e) => e.esLimiteDiario, 'LIMITE_DIARIO', isTrue)
            .having((e) => (e.details! as Map)['limite'], 'limite', 2),
      ),
    );

    final resumen = await repo.obtenerResumenUso(padre.id);
    expect(resumen.usadosHoy, 2);
    expect(resumen.restantes, 0);
  });

  test('premium: 10 análisis al día', () async {
    final padre = await repo.registrarPadre(
      nombre: 'Laura',
      correo: 'premium@mail.com',
      password: 'secreto123',
    );
    await repo.actualizarPlan(padre.id, TipoPlan.premium);

    for (var i = 0; i < 10; i++) {
      await repo.analizarTarea(padreId: padre.id, imagenPath: '$i.jpg');
    }
    expect(
      () => repo.analizarTarea(padreId: padre.id, imagenPath: 'x.jpg'),
      throwsA(isA<ServerException>().having((e) => e.esLimiteDiario, 'límite', isTrue)),
    );
  });

  test('el historial es solo para Premium', () async {
    final padre = await repo.registrarPadre(
      nombre: 'Laura',
      correo: 'historial@mail.com',
      password: 'secreto123',
    );
    await repo.analizarTarea(padreId: padre.id, imagenPath: 'a.jpg');

    expect(
      () => repo.obtenerTareasPorPadre(padre.id),
      throwsA(isA<ServerException>().having((e) => e.esPremiumRequerido, '403', isTrue)),
    );

    await repo.actualizarPlan(padre.id, TipoPlan.premium);
    expect(await repo.obtenerTareasPorPadre(padre.id), hasLength(1));

    await repo.cancelarSuscripcion(padre.id);
    expect(
      () => repo.obtenerTareasPorPadre(padre.id),
      throwsA(isA<ServerException>()),
    );
  });

  test('borra una guía o todo el historial del dueño', () async {
    final padre = await repo.registrarPadre(
      nombre: 'Laura',
      correo: 'borrar@mail.com',
      password: 'secreto123',
    );
    await repo.actualizarPlan(padre.id, TipoPlan.premium);
    final primera = await repo.analizarTarea(padreId: padre.id, imagenPath: 'a.jpg');
    await repo.analizarTarea(padreId: padre.id, imagenPath: 'b.jpg');

    expect(await repo.eliminarTarea(primera.id), 1);
    expect(() => repo.eliminarTarea(primera.id), throwsA(isA<ServerException>()));
    expect(await repo.eliminarHistorial(padre.id), 1);
    expect(await repo.obtenerTareasPorPadre(padre.id), isEmpty);
  });

  test('el mock por defecto siempre devuelve una guía válida', () async {
    final mock = MockEduGuiaRepository(
      latenciaRed: Duration.zero,
      latenciaAnalisis: Duration.zero,
    );
    final padre = await mock.registrarPadre(
      nombre: 'Laura',
      correo: 'valida@mail.com',
      password: 'secreto123',
    );
    await mock.actualizarPlan(padre.id, TipoPlan.premium);

    final resultados = <bool>[
      for (final foto in <String>['a.jpg', 'b.jpg', 'c.jpg', 'fuera.jpg'])
        (await mock.analizarTarea(padreId: padre.id, imagenPath: foto)).fueraDeAlcance,
    ];
    expect(resultados, everyElement(isFalse));
    expect((await mock.obtenerResumenUso(padre.id)).usadosHoy, 4);
  });

  test('con MOCK_FUERA_DE_ALCANCE el mock simula la 2.ª foto fuera de alcance', () async {
    final mock = MockEduGuiaRepository(
      latenciaRed: Duration.zero,
      latenciaAnalisis: Duration.zero,
      simularFueraDeAlcance: true,
    );
    final padre = await mock.registrarPadre(
      nombre: 'Laura',
      correo: 'mock@mail.com',
      password: 'secreto123',
    );
    await mock.actualizarPlan(padre.id, TipoPlan.premium);

    final resultados = <bool>[
      for (var i = 0; i < 3; i++)
        (await mock.analizarTarea(padreId: padre.id, imagenPath: 'foto.jpg')).fueraDeAlcance,
    ];
    expect(resultados, <bool>[false, true, false]);
    expect((await mock.obtenerResumenUso(padre.id)).usadosHoy, 2);
  });
}
