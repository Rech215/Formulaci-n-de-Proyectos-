import '../../domain/entities/padre.dart';
import '../../domain/entities/resumen_uso.dart';
import '../../domain/entities/suscripcion.dart';
import '../../domain/entities/tarea.dart';
import '../../domain/repositories/edu_guia_repository.dart';
import '../remote/api_client.dart';
import '../remote/api_exception.dart';

/// Repositorio contra el backend Node.js (ver `backend/openapi.yaml`).
class ApiEduGuiaRepository implements BaseEduGuiaRepository {
  ApiEduGuiaRepository({
    required ApiClient apiClient,
    Duration analysisTimeout = const Duration(seconds: 120),
  })  : _api = apiClient,
        _analysisTimeout = analysisTimeout;

  final ApiClient _api;
  final Duration _analysisTimeout;

  @override
  Future<Padre> registrarPadre({
    required String nombre,
    required String correo,
    required String password,
  }) async {
    final datos = await _api.postJson(
      '/auth/registro',
      body: <String, dynamic>{
        'nombre': nombre,
        'correo': correo,
        'password': password,
      },
    );

    await _guardarToken(datos);
    return _padreDesde(datos['padre']);
  }

  @override
  Future<Padre> iniciarSesion({
    required String correo,
    required String password,
  }) async {
    final datos = await _api.postJson(
      '/auth/login',
      body: <String, dynamic>{'correo': correo, 'password': password},
    );

    await _guardarToken(datos);
    return _padreDesde(datos['padre']);
  }

  @override
  Future<Padre?> restaurarSesion() async {
    if (!await _api.tieneToken()) return null;

    try {
      final datos = await _api.getJson('/auth/perfil');
      return _padreDesde(datos['padre']);
    } on ApiException catch (error) {
      if (error.esNoAutorizado) {
        await _api.cerrarSesion();
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> cerrarSesion() => _api.cerrarSesion();

  @override
  Future<Padre> obtenerPadre(String padreId) async {
    final datos = await _api.getJson('/auth/perfil');
    return _padreDesde(datos['padre']);
  }

  @override
  Future<Tarea> analizarTarea({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  }) async {
    final datos = await _api.postMultipart(
      '/tareas/analizar',
      fields: <String, String>{
        if (gradoEscolar != null && gradoEscolar.isNotEmpty)
          'gradoEscolar': gradoEscolar,
      },
      filePath: imagenPath,
      timeout: _analysisTimeout,
    );

    return _tareaDesde(datos['tarea']);
  }

  @override
  Future<List<Tarea>> obtenerTareasPorPadre(String padreId) async {
    final datos = await _api.getJson('/tareas?limite=50');
    final tareas = datos['tareas'];

    if (tareas is! List) {
      throw const ApiException(
        'El servidor devolvió un historial con formato inválido.',
        code: 'RESPUESTA_INVALIDA',
      );
    }

    return tareas.map((item) => _tareaDesde(item)).toList(growable: false);
  }

  @override
  Future<Tarea> obtenerTarea(String tareaId) async {
    final datos = await _api.getJson('/tareas/${Uri.encodeComponent(tareaId)}');
    return _tareaDesde(datos['tarea']);
  }

  @override
  Future<int> eliminarTarea(String tareaId) async {
    final datos =
        await _api.deleteJson('/tareas/${Uri.encodeComponent(tareaId)}');
    return (datos['eliminadas'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<int> eliminarHistorial(String padreId) async {
    final datos = await _api.deleteJson('/tareas');
    return (datos['eliminadas'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<Suscripcion> obtenerSuscripcion(String padreId) async {
    final datos = await _api.getJson('/suscripcion');
    return _suscripcionDesde(datos['suscripcion']);
  }

  @override
  Future<Suscripcion> validarSuscripcion() async {
    final datos = await _api.postJson('/suscripcion/validar');
    return _suscripcionDesde(datos['suscripcion']);
  }

  @override
  Future<Suscripcion> actualizarPlan(String padreId, TipoPlan nuevoPlan) {
    if (nuevoPlan == TipoPlan.premium) {
      return validarSuscripcion();
    }
    return cancelarSuscripcion(padreId);
  }

  @override
  Future<Suscripcion> cancelarSuscripcion(String padreId) async {
    final datos = await _api.postJson('/suscripcion/cancelar');
    return _suscripcionDesde(datos['suscripcion']);
  }

  @override
  Future<ResumenUso> obtenerResumenUso(String padreId) async {
    final datos = await _api.getJson('/resumen');
    return ResumenUso.fromJson(_mapa(datos['resumen'], 'el resumen'));
  }

  Future<void> _guardarToken(Map<String, dynamic> datos) async {
    final token = datos['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException(
        'El servidor no devolvió un token de acceso.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
    await _api.guardarToken(token);
  }

  Padre _padreDesde(dynamic valor) => Padre.fromJson(_mapa(valor, 'el perfil'));

  Suscripcion _suscripcionDesde(dynamic valor) {
    return Suscripcion.fromJson(_mapa(valor, 'la suscripción'));
  }

  Tarea _tareaDesde(dynamic valor) => Tarea.fromJson(_mapa(valor, 'la guía'));

  Map<String, dynamic> _mapa(dynamic valor, String nombre) {
    if (valor is! Map) {
      throw ApiException(
        'El servidor devolvió $nombre con formato inválido.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
    return Map<String, dynamic>.from(valor);
  }
}
