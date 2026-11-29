/// Caché local del contador de análisis del día.
///
/// La fuente de verdad es el servidor (`GET /resumen`); este valor solo se
/// usa para mostrar el contador mientras no hay conexión.
abstract class ScanQuotaRepository {
  /// Devuelve cuántos escaneos lleva el padre en el día actual.
  Future<int> obtenerUsadosHoy(String padreId);

  /// Registra un escaneo y devuelve el total acumulado del día.
  Future<int> registrarEscaneo(String padreId);

  /// Reinicia el contador del padre para el día actual.
  Future<void> reiniciar(String padreId);

  /// Guarda el valor que informó el servidor para el día actual.
  Future<void> guardarUsadosHoy(String padreId, int usados);
}
