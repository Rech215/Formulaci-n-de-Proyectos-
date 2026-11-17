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
}
