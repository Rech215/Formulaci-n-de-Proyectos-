import '../entities/tarea.dart';

/// Copia local (caché) del historial de guías.
///
/// La fuente de verdad es el servidor (`GET /tareas`, solo Premium). Esta
/// copia solo sirve para mostrar el historial sin conexión. Nunca guarda la
/// foto ni su ruta. La implementación usa `shared_preferences` con JSON.
abstract class HistorialRepository {
  /// Devuelve las tareas guardadas del padre, de la más reciente a la más
  /// antigua. Nunca lanza por datos corruptos: los descarta.
  Future<List<Tarea>> obtener(String padreId);

  /// Guarda o reemplaza una tarea en el historial local.
  Future<void> guardar(String padreId, Tarea tarea);

  /// Elimina una tarea del historial local.
  Future<void> eliminar(String padreId, String tareaId);

  /// Borra todo el historial local del padre.
  Future<void> limpiar(String padreId);

  /// Sustituye la copia local por la lista que devolvió el servidor.
  Future<void> reemplazar(String padreId, List<Tarea> tareas);
}
