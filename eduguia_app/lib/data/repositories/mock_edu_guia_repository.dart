import '../../domain/entities/padre.dart';
import '../../domain/entities/tarea.dart';
import 'in_memory_edu_guia_repository.dart';

/// Repositorio simulado para trabajar sin backend (`USE_MOCKS=true`).
///
/// Respeta las mismas reglas que el servidor (credenciales, cupo diario,
/// historial solo Premium) y añade una latencia breve para que se vean los
/// estados de carga. No hay sesión ni datos persistentes entre aperturas.
class MockEduGuiaRepository extends InMemoryEduGuiaRepository {
  MockEduGuiaRepository({
    this.latenciaRed = const Duration(milliseconds: 800),
    this.latenciaAnalisis = const Duration(seconds: 2),
  });

  final Duration latenciaRed;
  final Duration latenciaAnalisis;

  @override
  Future<Padre> registrarPadre({
    required String nombre,
    required String correo,
    required String password,
  }) async {
    await Future<void>.delayed(latenciaRed);
    return super.registrarPadre(
      nombre: nombre,
      correo: correo,
      password: password,
    );
  }

  @override
  Future<Padre> iniciarSesion({
    required String correo,
    required String password,
  }) async {
    await Future<void>.delayed(latenciaRed);
    return super.iniciarSesion(correo: correo, password: password);
  }

  @override
  Future<Tarea> analizarTarea({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  }) async {
    await Future<void>.delayed(latenciaAnalisis);
    return super.analizarTarea(
      padreId: padreId,
      imagenPath: imagenPath,
      gradoEscolar: gradoEscolar,
    );
  }
}
