import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/errors/domain_exception.dart';
import '../../core/errors/network_exceptions.dart';
import '../../data/services/scan_quota_service.dart';
import '../../domain/entities/padre.dart';
import '../../domain/entities/resumen_uso.dart';
import '../../domain/entities/suscripcion.dart';
import '../../domain/entities/tarea.dart';
import '../../domain/repositories/historial_repository.dart';
import '../../domain/repositories/pagos_repository.dart';
import '../../domain/repositories/scan_quota_repository.dart';
import '../../domain/usecases/edu_guia_use_cases.dart';

/// Estado de la sesión del papá.
///
/// - Login y registro van contra el repositorio (backend real, o el mock solo
///   si `USE_MOCKS=true`). El repositorio guarda el token de forma segura.
/// - Al abrir la app se restaura la sesión guardada.
/// - El cupo diario viene del servidor (`GET /resumen`); el valor local solo
///   es una caché para cuando no hay conexión.
/// - El historial solo se pide si el plan es Premium.
/// - Si el servidor responde 401, se cierra la sesión local.
class SessionProvider extends ChangeNotifier {
  SessionProvider({
    required EduGuiaUseCases useCases,
    PagosRepository? pagosRepository,
    ScanQuotaRepository? scanQuotaRepository,
    HistorialRepository? historialRepository,
  })  : _useCases = useCases,
        _pagosRepository = pagosRepository,
        _scanQuotaRepository = scanQuotaRepository ?? ScanQuotaService(),
        _historialRepository = historialRepository;

  final EduGuiaUseCases _useCases;
  final PagosRepository? _pagosRepository;
  final ScanQuotaRepository _scanQuotaRepository;
  final HistorialRepository? _historialRepository;

  Padre? _padre;
  Suscripcion? _suscripcion;
  List<Tarea> _tareas = const <Tarea>[];
  ResumenUso? _resumen;
  bool _cargando = false;
  bool _inicializado = false;
  bool _cuotaCargada = false;
  int _escaneosUsadosHoy = 0;
  String? _error;
  DomainException? _errorExcepcion;

  Padre? get padre => _padre;
  Suscripcion? get suscripcion => _suscripcion;
  List<Tarea> get tareas => List<Tarea>.unmodifiable(_tareas);
  ResumenUso? get resumen => _resumen;
  bool get cargando => _cargando;
  bool get inicializado => _inicializado;
  String? get error => _error;
  DomainException? get errorExcepcion => _errorExcepcion;
  bool get haySesion => _padre != null;

  bool get esPremium =>
      _resumen?.esPremium ??
      _suscripcion?.esPremium ??
      _padre?.planActual == TipoPlan.premium;

  int get escaneosUsadosHoy => _escaneosUsadosHoy;
  bool get cuotaCargada => _cuotaCargada;
  int get limiteEscaneosDiarios =>
      _resumen?.limiteDiario ??
      _suscripcion?.limiteDiario ??
      Suscripcion.limiteDiarioDe(
        esPremium ? TipoPlan.premium : TipoPlan.gratuito,
      );
  int get escaneosRestantesHoy =>
      math.max(0, limiteEscaneosDiarios - _escaneosUsadosHoy);
  bool get puedeEscanearHoy => escaneosRestantesHoy > 0;
  DateTime? get cupoReiniciaEn => _resumen?.reiniciaEn;

  Future<void> initialize() async {
    if (_inicializado || _cargando) return;

    _cargando = true;
    _limpiarErrorInterno();
    notifyListeners();

    try {
      final restaurado = await _useCases.restaurarSesion.call();
      _padre = restaurado;
      if (restaurado != null) {
        await _refrescar(restaurado.id);
      }
    } on DomainException catch (error) {
      await _registrarError(error);
    } catch (_) {
      await _registrarError(
        const DomainException('No fue posible recuperar tu sesión.'),
      );
    } finally {
      _inicializado = true;
      _cargando = false;
      notifyListeners();
    }
  }

  /// Devuelve `true` si el servidor aceptó las credenciales.
  Future<bool> iniciarSesion({
    required String correo,
    required String password,
  }) {
    return _autenticar(
      () => _useCases.iniciarSesion(correo: correo, password: password),
    );
  }

  /// Crea la cuenta del papá (solo nombre, correo y contraseña).
  Future<bool> registrar({
    required String nombre,
    required String correo,
    required String password,
  }) {
    return _autenticar(
      () => _useCases.registrarPadre(
        nombre: nombre,
        correo: correo,
        password: password,
      ),
    );
  }

  Future<void> cerrarSesion() async {
    _cargando = true;
    notifyListeners();
    try {
      await _useCases.cerrarSesion.call();
    } catch (_) {
      // Aunque falle el almacenamiento seguro, la sesión en memoria se borra.
    } finally {
      _borrarEstadoDeSesion();
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> actualizarPlan(TipoPlan nuevoPlan) async {
    final padre = _padre;
    if (padre == null) return;

    await _ejecutar(() async {
      await _useCases.actualizarPlan(padre.id, nuevoPlan);
      await _refrescar(padre.id);
    });
  }

  Future<void> comprarPremium() async {
    final padre = _padre;
    final pagos = _pagosRepository;
    if (padre == null) return;

    if (pagos == null) {
      _fijarError(
        const DomainException(
          'La compra integrada no está disponible en esta versión.',
        ),
      );
      return;
    }

    await _ejecutar(() async {
      await pagos.inicializar(appUserId: padre.id);
      final suscripcion = await pagos.comprarPremium();
      if (suscripcion != null) _suscripcion = suscripcion;
      await _refrescar(padre.id);
    });
  }

  Future<void> restaurarCompras() async {
    final padre = _padre;
    final pagos = _pagosRepository;
    if (padre == null) return;

    if (pagos == null) {
      _fijarError(
        const DomainException('La restauración de compras no está disponible.'),
      );
      return;
    }

    await _ejecutar(() async {
      await pagos.inicializar(appUserId: padre.id);
      final suscripcion = await pagos.restaurarCompras();
      if (suscripcion != null) _suscripcion = suscripcion;
      await _refrescar(padre.id);
    });
  }

  Future<void> cancelarSuscripcion() async {
    final padre = _padre;
    if (padre == null) return;

    await _ejecutar(() async {
      await _useCases.cancelarSuscripcion(padre.id);
      await _refrescar(padre.id);
    });
  }

  /// Vuelve a pedir al servidor el perfil, el plan, el cupo y (si es Premium)
  /// el historial. Nunca falla por un 403 del historial.
  Future<void> recargar() async {
    final padre = _padre;
    if (padre == null) return;
    await _ejecutar(() => _refrescar(padre.id));
  }

  /// Muestra la cuota guardada en el dispositivo (sin pedirla al servidor).
  Future<void> cargarCuotaDiaria() async {
    final padre = _padre;
    if (padre == null) {
      _cuotaCargada = false;
      _escaneosUsadosHoy = 0;
      notifyListeners();
      return;
    }
    await _cargarCuotaDesdeCache(padre.id);
    notifyListeners();
  }

  void limpiarError() {
    if (_error == null) return;
    _limpiarErrorInterno();
    notifyListeners();
  }

  /// Si el servidor rechazó la sesión, la cierra localmente.
  /// Devuelve `true` si se cerró.
  Future<bool> manejarSesionExpirada(Object error) async {
    if (error is! ServerException || !error.esNoAutorizado || _padre == null) {
      return false;
    }
    try {
      await _useCases.cerrarSesion.call();
    } catch (_) {
      // Se borra el estado aunque falle el almacenamiento seguro.
    }
    _borrarEstadoDeSesion();
    _fijarError(
      const DomainException('Tu sesión expiró. Vuelve a iniciar sesión.'),
      notificar: false,
    );
    notifyListeners();
    return true;
  }

  Future<bool> _autenticar(Future<Padre> Function() accion) async {
    _cargando = true;
    _limpiarErrorInterno();
    notifyListeners();

    try {
      final padre = await accion();
      _padre = padre;
      _inicializado = true;
      try {
        await _refrescar(padre.id);
      } on DomainException catch (error) {
        // La cuenta es válida aunque falle la carga del resumen.
        _fijarError(error, notificar: false);
      }
      return true;
    } on DomainException catch (error) {
      _fijarError(error, notificar: false);
      return false;
    } catch (_) {
      _fijarError(
        const DomainException('Ocurrió un error inesperado. Intenta de nuevo.'),
        notificar: false,
      );
      return false;
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> _refrescar(String padreId) async {
    _padre = await _useCases.obtenerPadre(padreId);
    _suscripcion = await _useCases.obtenerSuscripcion(padreId);

    try {
      final resumen = await _useCases.obtenerResumenUso(padreId);
      _resumen = resumen;
      _escaneosUsadosHoy = resumen.usadosHoy;
      _cuotaCargada = true;
      await _guardarCuotaEnCache(padreId, resumen.usadosHoy);
    } on ServerException {
      rethrow;
    } on DomainException {
      // Sin conexión: se muestra el último valor conocido.
      await _cargarCuotaDesdeCache(padreId);
    }

    _tareas = await _cargarHistorial(padreId);
  }

  /// Historial del servidor solo para Premium; los gratuitos no lo piden.
  Future<List<Tarea>> _cargarHistorial(String padreId) async {
    if (!esPremium) return const <Tarea>[];

    try {
      final tareas = await _useCases.obtenerTareasPorPadre(padreId);
      try {
        await _historialRepository?.reemplazar(padreId, tareas);
      } catch (_) {
        // La caché es opcional.
      }
      return tareas;
    } on ServerException catch (error) {
      if (error.esPremiumRequerido) return const <Tarea>[];
      rethrow;
    } on DomainException {
      try {
        return await _historialRepository?.obtener(padreId) ?? const <Tarea>[];
      } catch (_) {
        return const <Tarea>[];
      }
    }
  }

  Future<void> _guardarCuotaEnCache(String padreId, int usados) async {
    try {
      await _scanQuotaRepository.guardarUsadosHoy(padreId, usados);
    } catch (_) {
      // La caché es opcional.
    }
  }

  Future<void> _cargarCuotaDesdeCache(String padreId) async {
    try {
      _escaneosUsadosHoy = await _scanQuotaRepository.obtenerUsadosHoy(padreId);
      _cuotaCargada = true;
    } catch (_) {
      _escaneosUsadosHoy = 0;
      _cuotaCargada = false;
    }
  }

  Future<void> _ejecutar(Future<void> Function() accion) async {
    _cargando = true;
    _limpiarErrorInterno();
    notifyListeners();

    try {
      await accion();
    } on DomainException catch (error) {
      await _registrarError(error);
    } catch (_) {
      _fijarError(
        const DomainException('Ocurrió un error inesperado.'),
        notificar: false,
      );
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> _registrarError(DomainException error) async {
    if (await manejarSesionExpirada(error)) return;
    _fijarError(error, notificar: false);
  }

  void _fijarError(DomainException error, {bool notificar = true}) {
    _errorExcepcion = error;
    _error = error.message;
    if (notificar) notifyListeners();
  }

  void _limpiarErrorInterno() {
    _error = null;
    _errorExcepcion = null;
  }

  void _borrarEstadoDeSesion() {
    _padre = null;
    _suscripcion = null;
    _tareas = const <Tarea>[];
    _resumen = null;
    _cuotaCargada = false;
    _escaneosUsadosHoy = 0;
  }
}
