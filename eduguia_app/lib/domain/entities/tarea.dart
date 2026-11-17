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

List<String> _textos(dynamic valor) {
  if (valor is! List) return const <String>[];
  return List<String>.unmodifiable(
    valor.map((item) => item.toString().trim()).where((t) => t.isNotEmpty),
  );
}

String _texto(dynamic valor) => valor is String ? valor.trim() : '';

/// Sección "para el papá" de la guía.
class ParaElPapa {
  const ParaElPapa({
    this.queEstaAprendiendo = '',
    this.comoLoEnsenaLaEscuela = '',
    this.erroresComunes = const <String>[],
  });

  final String queEstaAprendiendo;
  final String comoLoEnsenaLaEscuela;
  final List<String> erroresComunes;

  Map<String, dynamic> toJson() => {
        'queEstaAprendiendo': queEstaAprendiendo,
        'comoLoEnsenaLaEscuela': comoLoEnsenaLaEscuela,
        'erroresComunes': erroresComunes,
      };

  factory ParaElPapa.fromJson(Map<String, dynamic> json) => ParaElPapa(
        queEstaAprendiendo: _texto(json['queEstaAprendiendo']),
        comoLoEnsenaLaEscuela: _texto(json['comoLoEnsenaLaEscuela']),
        erroresComunes: _textos(json['erroresComunes']),
      );
}

/// Ejercicio parecido (con otros números) resuelto paso a paso.
class EjemploParecido {
  const EjemploParecido({
    this.planteamiento = '',
    this.pasos = const <String>[],
  });

  final String planteamiento;
  final List<String> pasos;

  Map<String, dynamic> toJson() => {
        'planteamiento': planteamiento,
        'pasos': pasos,
      };

  factory EjemploParecido.fromJson(Map<String, dynamic> json) =>
      EjemploParecido(
        planteamiento: _texto(json['planteamiento']),
        pasos: _textos(json['pasos']),
      );
}

/// Un ejercicio de la foto: qué pide, pistas y preguntas guía (sin respuesta).
class EjercicioGuia {
  const EjercicioGuia({
    this.queSePide = '',
    this.pistas = const <String>[],
    this.preguntasGuia = const <String>[],
  });

  final String queSePide;
  final List<String> pistas;
  final List<String> preguntasGuia;

  Map<String, dynamic> toJson() => {
        'queSePide': queSePide,
        'pistas': pistas,
        'preguntasGuia': preguntasGuia,
      };

  factory EjercicioGuia.fromJson(Map<String, dynamic> json) => EjercicioGuia(
        queSePide: _texto(json['queSePide']),
        pistas: _textos(json['pistas']),
        preguntasGuia: _textos(json['preguntasGuia']),
      );
}

/// Guía pedagógica de una tarea analizada (contrato de `backend/openapi.yaml`).
///
/// Privacidad: no contiene la foto (ni su ruta) ni datos del niño.
/// Si [fueraDeAlcance] es true, la guía no se guardó y solo se muestra
/// [mensaje].
class Tarea {
  const Tarea._({
    required this.id,
    required this.estado,
    required this.fechaCreacion,
    required this.gradoEscolar,
    required this.fueraDeAlcance,
    required this.mensaje,
    required this.materia,
    required this.tema,
    required this.gradoEstimado,
    required this.paraElPapa,
    required this.ejemploParecido,
    required this.ejercicios,
    required this.paraElNino,
  });

  factory Tarea({
    required String id,
    EstadoTarea estado = EstadoTarea.completada,
    DateTime? fechaCreacion,
    String? gradoEscolar,
    bool fueraDeAlcance = false,
    String mensaje = '',
    String materia = '',
    String tema = '',
    String gradoEstimado = '',
    ParaElPapa paraElPapa = const ParaElPapa(),
    EjemploParecido ejemploParecido = const EjemploParecido(),
    List<EjercicioGuia> ejercicios = const <EjercicioGuia>[],
    String paraElNino = '',
  }) {
    final idLimpio = id.trim();
    if (idLimpio.isEmpty && !fueraDeAlcance) {
      throw const DomainException('La tarea debe tener un identificador.');
    }
    final grado = gradoEscolar?.trim();

    return Tarea._(
      id: idLimpio,
      estado: estado,
      fechaCreacion: fechaCreacion ?? DateTime.now(),
      gradoEscolar: grado == null || grado.isEmpty ? null : grado,
      fueraDeAlcance: fueraDeAlcance,
      mensaje: mensaje.trim(),
      materia: materia.trim(),
      tema: tema.trim(),
      gradoEstimado: gradoEstimado.trim(),
      paraElPapa: paraElPapa,
      ejemploParecido: ejemploParecido,
      ejercicios: List<EjercicioGuia>.unmodifiable(ejercicios),
      paraElNino: paraElNino.trim(),
    );
  }

  final String id;
  final EstadoTarea estado;
  final DateTime fechaCreacion;

  /// Grado de primaria que eligió el papá ("1" a "6"), si lo indicó.
  final String? gradoEscolar;
  final bool fueraDeAlcance;
  final String mensaje;
  final String materia;
  final String tema;
  final String gradoEstimado;
  final ParaElPapa paraElPapa;
  final EjemploParecido ejemploParecido;
  final List<EjercicioGuia> ejercicios;
  final String paraElNino;

  String? get gradoTexto =>
      gradoEscolar == null ? null : '$gradoEscolar° de primaria';

  /// Alias usados por las pantallas existentes.
  String get temaDetectado => tema;

  String get metodoSep => paraElPapa.comoLoEnsenaLaEscuela;

  List<String> get preguntasGuia => List<String>.unmodifiable(
        ejercicios.expand((ejercicio) => ejercicio.preguntasGuia),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'estado': estado.value,
        'fechaCreacion': fechaCreacion.toIso8601String(),
        'gradoEscolar': gradoEscolar,
        'fueraDeAlcance': fueraDeAlcance,
        'mensaje': mensaje,
        'materia': materia,
        'tema': tema,
        'gradoEstimado': gradoEstimado,
        'paraElPapa': paraElPapa.toJson(),
        'ejemploParecido': ejemploParecido.toJson(),
        'ejercicios': ejercicios.map((e) => e.toJson()).toList(growable: false),
        'paraElNino': paraElNino,
      };

  factory Tarea.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> mapa(dynamic valor) =>
        valor is Map ? Map<String, dynamic>.from(valor) : <String, dynamic>{};

    // Compatibilidad con guías guardadas antes (método SEP + 3 preguntas).
    final metodoAnterior = _texto(json['metodoSEP']);
    final preguntasAnteriores = _textos(json['preguntasGuia']);
    final paraElPapa = json['paraElPapa'] is Map
        ? ParaElPapa.fromJson(mapa(json['paraElPapa']))
        : ParaElPapa(comoLoEnsenaLaEscuela: metodoAnterior);
    final ejercicios = json['ejercicios'] is List
        ? (json['ejercicios'] as List)
            .map((item) => EjercicioGuia.fromJson(mapa(item)))
            .toList(growable: false)
        : preguntasAnteriores.isEmpty
            ? const <EjercicioGuia>[]
            : <EjercicioGuia>[EjercicioGuia(preguntasGuia: preguntasAnteriores)];

    return Tarea(
      id: json['id'] as String? ?? '',
      estado: EstadoTarea.fromValue(json['estado'] as String?),
      fechaCreacion: DateTime.tryParse(json['fechaCreacion'] as String? ?? ''),
      gradoEscolar: json['gradoEscolar'] as String?,
      fueraDeAlcance: json['fueraDeAlcance'] == true,
      mensaje: _texto(json['mensaje']),
      materia: _texto(json['materia']),
      tema: _texto(json['tema']).isNotEmpty
          ? _texto(json['tema'])
          : _texto(json['temaDetectado']),
      gradoEstimado: _texto(json['gradoEstimado']),
      paraElPapa: paraElPapa,
      ejemploParecido: EjemploParecido.fromJson(mapa(json['ejemploParecido'])),
      ejercicios: ejercicios,
      paraElNino: _texto(json['paraElNino']),
    );
  }
}
