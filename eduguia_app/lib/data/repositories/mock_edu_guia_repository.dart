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
/// Por defecto **siempre devuelve una guía válida**. Para probar el aviso de
/// "fuera de alcance" sin backend, pon `MOCK_FUERA_DE_ALCANCE=true` en
/// `eduguia_app/.env` ([simularFueraDeAlcance]): entonces la 2.ª foto de cada
/// tres (2.ª, 5.ª, 8.ª…) y cualquier foto con "fuera" en el nombre se tratan
/// como si fueran de otra materia. Así se ve también con el plan gratuito (la
/// 3.ª foto la frena el límite diario).
class MockEduGuiaRepository extends InMemoryEduGuiaRepository {
  MockEduGuiaRepository({
    this.latenciaRed = const Duration(milliseconds: 800),
    this.latenciaAnalisis = const Duration(seconds: 2),
    this.simularFueraDeAlcance = false,
  });

  final Duration latenciaRed;
  final Duration latenciaAnalisis;
  final bool simularFueraDeAlcance;
  int _fotosAnalizadas = 0;

  @override
  bool esFotoFueraDeAlcance(String imagenPath) =>
      simularFueraDeAlcance &&
      (super.esFotoFueraDeAlcance(imagenPath) || _fotosAnalizadas % 3 == 2);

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
