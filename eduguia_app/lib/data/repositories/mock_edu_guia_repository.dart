import '../../domain/entities/padre.dart';
import '../../domain/entities/tarea.dart';
import 'in_memory_edu_guia_repository.dart';

/// Repositorio simulado para trabajar sin backend (`USE_MOCKS=true`).
///
/// Respeta las mismas reglas que el servidor (credenciales, cupo diario,
/// historial solo Premium, tope de fuera de alcance) y añade una latencia
/// breve para que se vean los estados de carga. No hay sesión ni datos
/// persistentes entre aperturas.
///
/// Para probar el aviso de "fuera de alcance" sin backend, la 3.ª foto de
/// cada sesión simulada (y cualquier foto con "fuera" en el nombre) se trata
/// como si fuera de otra materia.
class MockEduGuiaRepository extends InMemoryEduGuiaRepository {
  MockEduGuiaRepository({
    this.latenciaRed = const Duration(milliseconds: 800),
    this.latenciaAnalisis = const Duration(seconds: 2),
  });

  final Duration latenciaRed;
  final Duration latenciaAnalisis;
  int _fotosAnalizadas = 0;

  @override
  bool esFotoFueraDeAlcance(String imagenPath) =>
      super.esFotoFueraDeAlcance(imagenPath) || _fotosAnalizadas % 3 == 0;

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
    _fotosAnalizadas++;
    return super.analizarTarea(
      padreId: padreId,
      imagenPath: imagenPath,
      gradoEscolar: gradoEscolar,
    );
  }
}
