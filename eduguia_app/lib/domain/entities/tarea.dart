import '../../core/errors/domain_exception.dart';

enum EstadoTarea {
  completada('COMPLETADA'),
  error('ERROR');

  const EstadoTarea(this.value);

  final String value;

  static EstadoTarea fromValue(String? value) {
    return EstadoTarea.values.firstWhere(
      (estado) => estado.value == value,
      orElse: () => EstadoTarea.completada,
    );
  }
}

/// Guía pedagógica de una tarea analizada.
///
/// Privacidad: no contiene la foto (ni su ruta) ni datos del niño.
class Tarea {
  const Tarea._({
    required this.id,
    required this.estado,
    required this.gradoEscolar,
    required this.materia,
    required this.temaDetectado,
    required this.metodoSep,
    required this.preguntasGuia,
    required this.fechaCreacion,
  });

  factory Tarea({
    required String id,
    EstadoTarea estado = EstadoTarea.completada,
    String? gradoEscolar,
    String materia = '',
    String temaDetectado = '',
    String metodoSep = '',
    List<String> preguntasGuia = const <String>[],
    DateTime? fechaCreacion,
  }) {
    final idLimpio = id.trim();
    if (idLimpio.isEmpty) {
      throw const DomainException('La tarea debe tener un identificador.');
    }
    final grado = gradoEscolar?.trim();

    return Tarea._(
      id: idLimpio,
      estado: estado,
      gradoEscolar: grado == null || grado.isEmpty ? null : grado,
      materia: materia.trim(),
      temaDetectado: temaDetectado.trim(),
      metodoSep: metodoSep.trim(),
      preguntasGuia: List<String>.unmodifiable(
        preguntasGuia.map((p) => p.trim()).where((p) => p.isNotEmpty),
      ),
      fechaCreacion: fechaCreacion ?? DateTime.now(),
    );
  }

  final String id;
  final EstadoTarea estado;

  /// Grado de primaria que eligió el papá ("1" a "6"), si lo indicó.
  final String? gradoEscolar;
  final String materia;
  final String temaDetectado;
  final String metodoSep;
  final List<String> preguntasGuia;
  final DateTime fechaCreacion;

  String? get gradoTexto =>
      gradoEscolar == null ? null : '$gradoEscolar° de primaria';

  Map<String, dynamic> toJson() => {
        'id': id,
        'estado': estado.value,
        'gradoEscolar': gradoEscolar,
        'materia': materia,
        'temaDetectado': temaDetectado,
        'metodoSEP': metodoSep,
        'preguntasGuia': preguntasGuia,
        'fechaCreacion': fechaCreacion.toIso8601String(),
      };

  factory Tarea.fromJson(Map<String, dynamic> json) {
    final preguntas =
        json['preguntasGuia'] as List<dynamic>? ?? const <dynamic>[];
    return Tarea(
      id: json['id'] as String? ?? '',
      estado: EstadoTarea.fromValue(json['estado'] as String?),
      gradoEscolar: json['gradoEscolar'] as String?,
      materia: json['materia'] as String? ?? '',
      temaDetectado: json['temaDetectado'] as String? ?? '',
      metodoSep: json['metodoSEP'] as String? ?? '',
      preguntasGuia: preguntas.map((item) => item.toString()).toList(),
      fechaCreacion: DateTime.tryParse(json['fechaCreacion'] as String? ?? ''),
    );
  }
}
