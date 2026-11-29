import '../../core/errors/domain_exception.dart';
import '../../core/errors/network_exceptions.dart';
import '../../domain/entities/padre.dart';
import '../../domain/entities/resumen_uso.dart';
import '../../domain/entities/suscripcion.dart';
import '../../domain/entities/tarea.dart';
import '../../domain/repositories/edu_guia_repository.dart';

/// Repositorio en memoria que imita las reglas del backend:
/// contraseña de 8 caracteres, cupo diario 2/10 controlado aquí (no en la
/// pantalla) e historial solo para Premium. Útil para pruebas y para usar la
/// app sin servidor (`USE_MOCKS=true`). Nada se conserva al cerrar la app.
class InMemoryEduGuiaRepository implements BaseEduGuiaRepository {
  InMemoryEduGuiaRepository({
    DateTime Function()? ahora,
    this.limiteFueraDeAlcance = 5,
  }) : _ahora = ahora ?? DateTime.now;

  static const int passwordMinimo = 8;

  /// Fotos fuera de alcance por día que no gastan cupo (igual que el backend).
  final int limiteFueraDeAlcance;

  final DateTime Function() _ahora;
  final Map<String, Padre> _padres = <String, Padre>{};
  final Map<String, Tarea> _tareas = <String, Tarea>{};
  final Map<String, String> _duenoTarea = <String, String>{};
  final Map<String, Suscripcion> _suscripciones = <String, Suscripcion>{};
  final Map<String, String> _passwords = <String, String>{};
  final Map<String, int> _usosPorDia = <String, int>{};
  final Map<String, int> _fueraDeAlcancePorDia = <String, int>{};
  int _contadorId = 0;
  String? _sesionActiva;

  String _generarId(String prefijo) {
    _contadorId++;
    return '${prefijo}_${DateTime.now().microsecondsSinceEpoch}_$_contadorId';
  }

  String get _diaActual {
    final hoy = _ahora();
    return '${hoy.year}-${hoy.month}-${hoy.day}';
  }

  DateTime get _reiniciaEn {
    final hoy = _ahora();
    return DateTime(hoy.year, hoy.month, hoy.day + 1);
  }

  int _usadosHoy(String padreId) => _usosPorDia['$padreId|$_diaActual'] ?? 0;

  int _fueraDeAlcanceHoy(String padreId) =>
      _fueraDeAlcancePorDia['$padreId|$_diaActual'] ?? 0;

  /// Decide si la foto simulada está fuera de alcance. Por defecto, cuando el
  /// nombre del archivo contiene "fuera" (útil en pruebas).
  bool esFotoFueraDeAlcance(String imagenPath) =>
      imagenPath.toLowerCase().contains('fuera');

  @override
  Future<Padre> registrarPadre({
    required String nombre,
    required String correo,
    required String password,
  }) async {
    final correoNormalizado = correo.trim().toLowerCase();
    if (password.length < passwordMinimo) {
      throw const ServerException(
        'La contraseña debe tener al menos 8 caracteres.',
        code: 'DATOS_INVALIDOS',
        statusCode: 422,
      );
    }
    if (buscarPadrePorCorreo(correoNormalizado) != null) {
      throw const ServerException(
        'Ya existe una cuenta con ese correo. Inicia sesión o usa otro correo.',
        code: 'CORREO_DUPLICADO',
        statusCode: 409,
      );
    }

    final padreId = _generarId('padre');
    final padre = Padre(id: padreId, nombre: nombre, correo: correo);
    _padres[padreId] = padre;
    _passwords[correoNormalizado] = password;
    _suscripciones[padreId] = Suscripcion(
      id: _generarId('sub'),
      padreId: padreId,
    );
    _sesionActiva = padreId;
    return padre;
  }

  @override
  Future<Padre> iniciarSesion({
    required String correo,
    required String password,
  }) async {
    final correoNormalizado = correo.trim().toLowerCase();
    final padre = buscarPadrePorCorreo(correoNormalizado);

    if (padre == null || _passwords[correoNormalizado] != password) {
      throw const ServerException(
        'El correo o la contraseña no son correctos.',
        code: 'NO_AUTORIZADO',
        statusCode: 401,
      );
    }

    _sesionActiva = padre.id;
    return padre;
  }

  @override
  Future<Padre?> restaurarSesion() async {
    final padreId = _sesionActiva;
    if (padreId == null) return null;
    return _padres[padreId];
  }

  @override
  Future<void> cerrarSesion() async {
    _sesionActiva = null;
  }

  @override
  Future<Padre> obtenerPadre(String padreId) async => _buscarPadre(padreId);

  @override
  Future<Tarea> analizarTarea({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  }) async {
    _buscarPadre(padreId);
    final suscripcion = _buscarSuscripcion(padreId);
    final usados = _usadosHoy(padreId);

    if (usados >= suscripcion.limiteDiario) {
      throw ServerException(
        suscripcion.esPremium
            ? 'Ya usaste tus ${suscripcion.limiteDiario} análisis de hoy. '
                'Tu cupo se renueva mañana.'
            : 'Ya usaste tus ${suscripcion.limiteDiario} análisis gratis de '
                'hoy. Vuelve mañana o pásate a Premium para tener 10 al día '
                'y sin anuncios.',
        code: 'LIMITE_DIARIO',
        statusCode: 429,
        details: <String, dynamic>{
          'usadosHoy': usados,
          'limite': suscripcion.limiteDiario,
          'reiniciaEn': _reiniciaEn.toIso8601String(),
        },
      );
    }

    if (esFotoFueraDeAlcance(imagenPath)) {
      final fuera = _fueraDeAlcanceHoy(padreId);
      if (fuera >= limiteFueraDeAlcance) {
        // Igual que el servidor: pasado el tope, cuenta como análisis.
        _usosPorDia['$padreId|$_diaActual'] = usados + 1;
        throw ServerException(
          'Hoy ya revisamos $limiteFueraDeAlcance fotos que no eran de '
          'Matemáticas o Razonamiento lógico de primaria. Para cuidar el '
          'servicio, esta se contó como uno de tus análisis del día. Intenta '
          'con una foto de la tarea de matemáticas de tu hijo.',
          code: 'LIMITE_FUERA_DE_ALCANCE',
          statusCode: 429,
          details: <String, dynamic>{
            'fueraDeAlcanceHoy': fuera,
            'limite': limiteFueraDeAlcance,
            'reiniciaEn': _reiniciaEn.toIso8601String(),
            'contadoComoAnalisis': true,
          },
        );
      }
      _fueraDeAlcancePorDia['$padreId|$_diaActual'] = fuera + 1;
      return Tarea(
        id: '',
        fueraDeAlcance: true,
        gradoEscolar: gradoEscolar,
        materia: 'Español',
        mensaje: 'Esta foto parece ser de Español. Por ahora EduGuía solo '
            'ayuda con tareas de Matemáticas y Razonamiento lógico de 1° a '
            '6° de primaria. Intenta con otra foto: no se descontó de tus '
            'análisis de hoy.',
        fechaCreacion: _ahora(),
      );
    }

    _usosPorDia['$padreId|$_diaActual'] = usados + 1;

    final tarea = guiaDeEjemplo(
      id: _generarId('tarea'),
      gradoEscolar: gradoEscolar,
      fecha: _ahora(),
    );
    _tareas[tarea.id] = tarea;
    _duenoTarea[tarea.id] = padreId;
    return tarea;
  }

  @override
  Future<List<Tarea>> obtenerTareasPorPadre(String padreId) async {
    _buscarPadre(padreId);
    _exigirPremium(padreId);
    final tareas = _tareas.values
        .where((tarea) => _duenoTarea[tarea.id] == padreId)
        .toList(growable: false);
    tareas.sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion));
    return tareas;
  }

  @override
  Future<Tarea> obtenerTarea(String tareaId) async {
    final padreId = _sesionActiva;
    if (padreId != null) _exigirPremium(padreId);
    final tarea = _tareas[tareaId];
    if (tarea == null || _duenoTarea[tareaId] != padreId) {
      throw const ServerException(
        'No encontramos esa guía en tu historial.',
        code: 'NO_ENCONTRADO',
        statusCode: 404,
      );
    }
    return tarea;
  }

  @override
  Future<int> eliminarTarea(String tareaId) async {
    final padreId = _sesionActiva;
    if (padreId == null || _duenoTarea[tareaId] != padreId) {
      throw const ServerException(
        'No encontramos esa guía en tu historial.',
        code: 'NO_ENCONTRADO',
        statusCode: 404,
      );
    }
    _tareas.remove(tareaId);
    _duenoTarea.remove(tareaId);
    return 1;
  }

  @override
  Future<int> eliminarHistorial(String padreId) async {
    final ids = _duenoTarea.entries
        .where((entrada) => entrada.value == padreId)
        .map((entrada) => entrada.key)
        .toList(growable: false);
    for (final id in ids) {
      _tareas.remove(id);
      _duenoTarea.remove(id);
    }
    return ids.length;
  }

  @override
  Future<Suscripcion> obtenerSuscripcion(String padreId) async {
    return _buscarSuscripcion(padreId).copyWith(
      usadosHoy: _usadosHoy(padreId),
      reiniciaEn: _reiniciaEn,
    );
  }

  @override
  Future<Suscripcion> validarSuscripcion() async {
    final padreId = _sesionActiva;
    if (padreId == null) {
      throw const DomainException('No hay una sesión activa.');
    }
    return obtenerSuscripcion(padreId);
  }

  @override
  Future<Suscripcion> actualizarPlan(String padreId, TipoPlan nuevoPlan) async {
    final padre = _buscarPadre(padreId);
    final actualizada = _buscarSuscripcion(padreId).actualizarPlan(nuevoPlan);
    _suscripciones[padreId] = actualizada;
    _padres[padreId] = padre.actualizarPlan(nuevoPlan);
    return obtenerSuscripcion(padreId);
  }

  @override
  Future<Suscripcion> cancelarSuscripcion(String padreId) async {
    final padre = _buscarPadre(padreId);
    _suscripciones[padreId] = _buscarSuscripcion(padreId).cancelar();
    _padres[padreId] = padre.actualizarPlan(TipoPlan.gratuito);
    return obtenerSuscripcion(padreId);
  }

  @override
  Future<ResumenUso> obtenerResumenUso(String padreId) async {
    final padre = _buscarPadre(padreId);
    final suscripcion = await obtenerSuscripcion(padreId);
    return ResumenUso(
      nombrePadre: padre.nombre,
      plan: suscripcion.tipoPlan,
      usadosHoy: suscripcion.usadosHoy,
      limiteDiario: suscripcion.limiteDiario,
      restantes: suscripcion.restantesHoy,
      reiniciaEn: _reiniciaEn,
      totalGuias: _duenoTarea.values.where((id) => id == padreId).length,
      fueraDeAlcanceHoy: _fueraDeAlcanceHoy(padreId),
      limiteFueraDeAlcance: limiteFueraDeAlcance,
    );
  }

  /// Guía de ejemplo con el mismo formato que devuelve el backend.
  static Tarea guiaDeEjemplo({
    required String id,
    String? gradoEscolar,
    DateTime? fecha,
  }) {
    return Tarea(
      id: id,
      gradoEscolar: gradoEscolar,
      fechaCreacion: fecha,
      mensaje: 'Aquí tienes una guía para acompañar a tu hijo con sus '
          'fracciones.',
      materia: 'Matemáticas',
      tema: 'Fracciones equivalentes',
      gradoEstimado: '${gradoEscolar ?? '4'}° de primaria',
      paraElPapa: const ParaElPapa(
        queEstaAprendiendo: 'Está aprendiendo que dos fracciones distintas '
            'pueden representar la misma cantidad.',
        comoLoEnsenaLaEscuela: 'La SEP parte de material concreto y '
            'representaciones gráficas (tiras, círculos) antes de llegar a '
            'la regla de multiplicar numerador y denominador.',
        erroresComunes: <String>[
          'Pensar que una fracción es mayor porque sus números son más '
              'grandes.',
          'Cambiar solo el numerador o solo el denominador.',
        ],
      ),
      ejemploParecido: const EjemploParecido(
        planteamiento: '¿Es 2/3 igual a 4/6?',
        pasos: <String>[
          'Dibuja dos tiras del mismo tamaño.',
          'Divide una en 3 partes y colorea 2; divide la otra en 6 y colorea 4.',
          'Las partes coloreadas miden lo mismo: 2/3 y 4/6 son equivalentes.',
        ],
      ),
      ejercicios: const <EjercicioGuia>[
        EjercicioGuia(
          queSePide: 'Encontrar una fracción equivalente a la que aparece en '
              'el primer ejercicio.',
          pistas: <String>[
            'Dibuja la fracción en una tira de papel.',
            'Divide cada parte a la mitad y vuelve a contar.',
          ],
          preguntasGuia: <String>[
            '¿Qué representa cada parte de la tira?',
            '¿Qué pasa con las partes coloreadas si divides cada una a la '
                'mitad?',
            '¿Cómo puedes comprobar que las dos fracciones miden lo mismo?',
          ],
        ),
      ],
      paraElNino: '¡Vas muy bien! Dibuja, compara y descubre tú mismo la '
          'respuesta.',
    );
  }

  /// Busca un padre por correo sin lanzar excepción.
  Padre? buscarPadrePorCorreo(String correo) {
    final correoNormalizado = correo.trim().toLowerCase();
    for (final padre in _padres.values) {
      if (padre.correo == correoNormalizado) return padre;
    }
    return null;
  }

  void _exigirPremium(String padreId) {
    if (!_buscarSuscripcion(padreId).esPremium) {
      throw const ServerException(
        'El historial de guías es parte del plan Premium.',
        code: 'PREMIUM_REQUERIDO',
        statusCode: 403,
      );
    }
  }

  Padre _buscarPadre(String padreId) {
    final padre = _padres[padreId];
    if (padre == null) {
      throw const ServerException(
        'Tu sesión no es válida. Vuelve a iniciar sesión.',
        code: 'NO_AUTORIZADO',
        statusCode: 401,
      );
    }
    return padre;
  }

  Suscripcion _buscarSuscripcion(String padreId) {
    final suscripcion = _suscripciones[padreId];
    if (suscripcion == null) {
      throw DomainException(
        'Suscripción para el padre "$padreId" no encontrada.',
      );
    }
    return suscripcion;
  }
}
