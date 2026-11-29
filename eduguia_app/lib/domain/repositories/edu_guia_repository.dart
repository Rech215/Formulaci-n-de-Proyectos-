import '../entities/padre.dart';
import '../entities/resumen_uso.dart';
import '../entities/suscripcion.dart';
import '../entities/tarea.dart';

/// Contrato de acceso a datos de EduGuía.
///
/// Implementaciones: [ApiEduGuiaRepository] (backend Node.js) y
/// [MockEduGuiaRepository] (en memoria, solo con `USE_MOCKS=true`).
///
/// Errores esperados (como [ServerException] con `code`):
/// - `LIMITE_DIARIO` (429) al analizar sin cupo.
/// - `PREMIUM_REQUERIDO` (403) al pedir el historial con plan gratuito.
/// - `NO_AUTORIZADO` (401) si la sesión expiró.
abstract class BaseEduGuiaRepository {
  Future<Padre> registrarPadre({
    required String nombre,
    required String correo,
    required String password,
  });

  Future<Padre> iniciarSesion({
    required String correo,
    required String password,
  });

  /// Devuelve el padre si hay una sesión guardada y vigente.
  Future<Padre?> restaurarSesion();

  Future<void> cerrarSesion();

  Future<Padre> obtenerPadre(String padreId);

  /// Analiza la foto de la tarea. [gradoEscolar] es "1" a "6" u opcional.
  Future<Tarea> analizarTarea({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  });

  /// Historial de guías (solo Premium).
  Future<List<Tarea>> obtenerTareasPorPadre(String padreId);

  Future<Tarea> obtenerTarea(String tareaId);

  /// Borra una guía del historial (solo su dueño). Devuelve cuántas borró.
  Future<int> eliminarTarea(String tareaId);

  /// Borra todo el historial del papá. Devuelve cuántas guías borró.
  Future<int> eliminarHistorial(String padreId);

  Future<Suscripcion> obtenerSuscripcion(String padreId);

  Future<Suscripcion> validarSuscripcion();

  Future<Suscripcion> actualizarPlan(String padreId, TipoPlan nuevoPlan);

  Future<Suscripcion> cancelarSuscripcion(String padreId);

  Future<ResumenUso> obtenerResumenUso(String padreId);
}

/// Alias retrocompatible para el contrato del repositorio.
typedef EduGuiaRepository = BaseEduGuiaRepository;
