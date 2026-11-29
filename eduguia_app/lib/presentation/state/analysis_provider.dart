import 'package:flutter/foundation.dart';

import '../../core/errors/domain_exception.dart';
import '../../domain/entities/tarea.dart';
import '../../domain/usecases/edu_guia_use_cases.dart';

enum EstadoAnalisis { inactivo, analizando, completado, error }

/// Estado del análisis de una foto.
///
/// Nunca se queda en `analizando`: la llamada HTTP tiene un tiempo máximo y
/// cualquier error termina en el estado `error` con un mensaje claro.
class AnalysisProvider extends ChangeNotifier {
  AnalysisProvider({required EduGuiaUseCases useCases}) : _useCases = useCases;

  final EduGuiaUseCases _useCases;

  EstadoAnalisis _estado = EstadoAnalisis.inactivo;
  Tarea? _tareaActual;
  String? _error;
  DomainException? _errorExcepcion;

  EstadoAnalisis get estado => _estado;
  Tarea? get tareaActual => _tareaActual;
  String? get error => _error;
  DomainException? get errorExcepcion => _errorExcepcion;

  Future<void> analizarTarea({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  }) async {
    _estado = EstadoAnalisis.analizando;
    _error = null;
    _errorExcepcion = null;
    _tareaActual = null;
    notifyListeners();

    try {
      final tarea = await _useCases.analizarTarea(
        padreId: padreId,
        imagenPath: imagenPath,
        gradoEscolar: gradoEscolar,
      );

      _tareaActual = tarea;
      _estado = EstadoAnalisis.completado;
    } on DomainException catch (error) {
      _errorExcepcion = error;
      _error = error.message;
      _estado = EstadoAnalisis.error;
    } catch (_) {
      const error = DomainException(
        'Ocurrió un error inesperado al analizar la tarea. Intenta de nuevo.',
      );
      _errorExcepcion = error;
      _error = error.message;
      _estado = EstadoAnalisis.error;
    } finally {
      notifyListeners();
    }
  }

  void mostrarTarea(Tarea tarea) {
    _tareaActual = tarea;
    _error = null;
    _errorExcepcion = null;
    _estado = EstadoAnalisis.completado;
    notifyListeners();
  }

  void reiniciar() {
    _estado = EstadoAnalisis.inactivo;
    _tareaActual = null;
    _error = null;
    _errorExcepcion = null;
    notifyListeners();
  }

  void limpiarError() {
    if (_error == null) return;
    _error = null;
    _errorExcepcion = null;
    notifyListeners();
  }
}
