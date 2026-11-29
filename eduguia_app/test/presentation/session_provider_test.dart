import 'package:eduguia_app/core/errors/network_exceptions.dart';
import 'package:eduguia_app/data/repositories/in_memory_edu_guia_repository.dart';
import 'package:eduguia_app/domain/entities/resumen_uso.dart';
import 'package:eduguia_app/domain/entities/suscripcion.dart';
import 'package:eduguia_app/domain/entities/tarea.dart';
import 'package:eduguia_app/domain/usecases/edu_guia_use_cases.dart';
import 'package:eduguia_app/presentation/state/session_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Repositorio en memoria que cuenta las llamadas al historial y puede
/// simular que el servidor rechaza la sesión (401).
class _RepositorioEspia extends InMemoryEduGuiaRepository {
  int llamadasHistorial = 0;
  bool sesionExpirada = false;

  @override
  Future<List<Tarea>> obtenerTareasPorPadre(String padreId) {
    llamadasHistorial++;
    return super.obtenerTareasPorPadre(padreId);
  }

  @override
  Future<ResumenUso> obtenerResumenUso(String padreId) {
    if (sesionExpirada) {
      throw const ServerException(
        'Tu sesión expiró. Vuelve a iniciar sesión.',
        code: 'NO_AUTORIZADO',
        statusCode: 401,
      );
    }
    return super.obtenerResumenUso(padreId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RepositorioEspia repo;
  late EduGuiaUseCases useCases;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = _RepositorioEspia();
    useCases = EduGuiaUseCases(repo);
  });

  test('el login usa el repositorio: credenciales incorrectas no entran', () async {
    final session = SessionProvider(useCases: useCases);

    final ok = await session.iniciarSesion(
      correo: 'nadie@mail.com',
      password: 'cualquier-cosa',
    );

    expect(ok, isFalse);
    expect(session.haySesion, isFalse);
    expect(session.error, contains('correo o la contraseña'));
    expect(session.cargando, isFalse);
  });

  test('registra, carga el cupo del servidor y restaura la sesión al abrir', () async {
    final session = SessionProvider(useCases: useCases);
    final ok = await session.registrar(
      nombre: 'Laura',
      correo: 'laura@mail.com',
      password: 'secreto123',
    );

    expect(ok, isTrue);
    expect(session.haySesion, isTrue);
    expect(session.limiteEscaneosDiarios, 2);
    expect(session.escaneosRestantesHoy, 2);
    expect(session.cuotaCargada, isTrue);

    // Una segunda instancia (como al reabrir la app) recupera la sesión.
    final reabierta = SessionProvider(useCases: useCases);
    await reabierta.initialize();
    expect(reabierta.haySesion, isTrue);
    expect(reabierta.padre!.correo, 'laura@mail.com');
  });

  test('el cupo mostrado viene del servidor, no del contador local', () async {
    final session = SessionProvider(useCases: useCases);
    await session.registrar(nombre: 'Laura', correo: 'l2@mail.com', password: 'secreto123');

    await repo.analizarTarea(padreId: session.padre!.id, imagenPath: 'a.jpg');
    await session.recargar();

    expect(session.escaneosUsadosHoy, 1);
    expect(session.escaneosRestantesHoy, 1);
  });

  test('gratuito: recargar no pide el historial y no falla', () async {
    final session = SessionProvider(useCases: useCases);
    await session.registrar(nombre: 'Laura', correo: 'g@mail.com', password: 'secreto123');
    await session.recargar();

    expect(repo.llamadasHistorial, 0);
    expect(session.error, isNull);
    expect(session.tareas, isEmpty);
  });

  test('premium: el historial se lee del servidor', () async {
    final session = SessionProvider(useCases: useCases);
    await session.registrar(nombre: 'Laura', correo: 'p@mail.com', password: 'secreto123');
    final padreId = session.padre!.id;
    await repo.actualizarPlan(padreId, TipoPlan.premium);
    await repo.analizarTarea(padreId: padreId, imagenPath: 'a.jpg');

    await session.recargar();

    expect(session.esPremium, isTrue);
    expect(session.limiteEscaneosDiarios, 10);
    expect(repo.llamadasHistorial, greaterThan(0));
    expect(session.tareas, hasLength(1));
  });

  test('si el servidor responde 401, se cierra la sesión', () async {
    final session = SessionProvider(useCases: useCases);
    await session.registrar(nombre: 'Laura', correo: 'x@mail.com', password: 'secreto123');

    repo.sesionExpirada = true;
    await session.recargar();

    expect(session.haySesion, isFalse);
    expect(session.error, contains('sesión expiró'));
  });

  test('cerrar sesión borra la sesión guardada', () async {
    final session = SessionProvider(useCases: useCases);
    await session.registrar(nombre: 'Laura', correo: 'c@mail.com', password: 'secreto123');

    await session.cerrarSesion();
    expect(session.haySesion, isFalse);

    final reabierta = SessionProvider(useCases: useCases);
    await reabierta.initialize();
    expect(reabierta.haySesion, isFalse);
  });
}
