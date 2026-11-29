import 'package:eduguia_app/core/errors/network_exceptions.dart';
import 'package:eduguia_app/data/repositories/in_memory_edu_guia_repository.dart';
import 'package:eduguia_app/domain/usecases/edu_guia_use_cases.dart';
import 'package:eduguia_app/presentation/state/analysis_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late EduGuiaUseCases useCases;
  late AnalysisProvider analysisProvider;

  setUp(() {
    useCases = EduGuiaUseCases(InMemoryEduGuiaRepository());
    analysisProvider = AnalysisProvider(useCases: useCases);
  });

  test('estado inicial del analysis provider es inactivo', () {
    expect(analysisProvider.estado, EstadoAnalisis.inactivo);
    expect(analysisProvider.tareaActual, isNull);
    expect(analysisProvider.error, isNull);
  });

  test('analiza sin datos del niño y con el grado opcional', () async {
    final padre = await useCases.registrarPadre(
      nombre: 'Carlos',
      correo: 'carlos@mail.com',
      password: 'secreto123',
    );

    await analysisProvider.analizarTarea(
      padreId: padre.id,
      imagenPath: 'path/to/tarea.jpg',
      gradoEscolar: '3',
    );

    expect(analysisProvider.estado, EstadoAnalisis.completado);
    final tarea = analysisProvider.tareaActual!;
    expect(tarea.materia.isNotEmpty, isTrue);
    expect(tarea.gradoEscolar, '3');
    expect(tarea.preguntasGuia, isNotEmpty);
  });

  test('sin cupo termina en error LIMITE_DIARIO (no se queda cargando)', () async {
    final padre = await useCases.registrarPadre(
      nombre: 'Carlos',
      correo: 'cupo@mail.com',
      password: 'secreto123',
    );

    for (var i = 0; i < 2; i++) {
      await analysisProvider.analizarTarea(padreId: padre.id, imagenPath: '$i.jpg');
    }
    await analysisProvider.analizarTarea(padreId: padre.id, imagenPath: 'x.jpg');

    expect(analysisProvider.estado, EstadoAnalisis.error);
    final error = analysisProvider.errorExcepcion;
    expect(error, isA<ServerException>());
    expect((error! as ServerException).esLimiteDiario, isTrue);
    expect(analysisProvider.error, contains('2 análisis'));
  });

  test('reiniciar limpia el estado al valor inactivo', () async {
    final padre = await useCases.registrarPadre(
      nombre: 'Carlos',
      correo: 'carlos2@mail.com',
      password: 'secreto123',
    );

    await analysisProvider.analizarTarea(
      padreId: padre.id,
      imagenPath: 'path/to/tarea.jpg',
    );

    expect(analysisProvider.estado, EstadoAnalisis.completado);
    analysisProvider.reiniciar();
    expect(analysisProvider.estado, EstadoAnalisis.inactivo);
    expect(analysisProvider.tareaActual, isNull);
  });

  test('fuera de alcance: completa con el aviso y no gasta cupo', () async {
    final repo = InMemoryEduGuiaRepository();
    final provider = AnalysisProvider(useCases: EduGuiaUseCases(repo));
    final padre = await repo.registrarPadre(
      nombre: 'Carlos',
      correo: 'fuera@mail.com',
      password: 'secreto123',
    );

    await provider.analizarTarea(padreId: padre.id, imagenPath: 'fuera_de_alcance.jpg');

    expect(provider.estado, EstadoAnalisis.completado);
    expect(provider.tareaActual!.fueraDeAlcance, isTrue);
    expect(provider.tareaActual!.mensaje, contains('Matemáticas'));
    expect((await repo.obtenerResumenUso(padre.id)).usadosHoy, 0);
  });

  test('pasado el tope de fuera de alcance termina en LIMITE_FUERA_DE_ALCANCE', () async {
    final repo = InMemoryEduGuiaRepository(limiteFueraDeAlcance: 1);
    final provider = AnalysisProvider(useCases: EduGuiaUseCases(repo));
    final padre = await repo.registrarPadre(
      nombre: 'Carlos',
      correo: 'tope@mail.com',
      password: 'secreto123',
    );

    await provider.analizarTarea(padreId: padre.id, imagenPath: 'fuera1.jpg');
    await provider.analizarTarea(padreId: padre.id, imagenPath: 'fuera2.jpg');

    expect(provider.estado, EstadoAnalisis.error);
    expect(
      (provider.errorExcepcion! as ServerException).code,
      'LIMITE_FUERA_DE_ALCANCE',
    );
    expect((await repo.obtenerResumenUso(padre.id)).usadosHoy, 1);
  });
}
