import 'package:eduguia_app/core/errors/network_exceptions.dart';
import 'package:eduguia_app/data/repositories/in_memory_edu_guia_repository.dart';
import 'package:eduguia_app/data/services/fotos_temporales_service.dart';
import 'package:eduguia_app/domain/entities/suscripcion.dart';
import 'package:eduguia_app/domain/entities/tarea.dart';
import 'package:eduguia_app/domain/services/image_editor_service.dart';
import 'package:eduguia_app/domain/usecases/edu_guia_use_cases.dart';
import 'package:eduguia_app/presentation/state/analysis_provider.dart';
import 'package:eduguia_app/presentation/state/session_provider.dart';
import 'package:eduguia_app/presentation/views/scan_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _fotoOriginal = 'cache/foto_original.jpg';
const String _fotoRecortada = 'cache/foto_recortada.jpg';

/// Repositorio en memoria que falla los primeros análisis con los errores
/// indicados y registra con qué foto se pidió cada intento.
class _RepositorioConFallos extends InMemoryEduGuiaRepository {
  final List<Object> fallos = <Object>[];
  final List<String> fotosEnviadas = <String>[];

  @override
  Future<Tarea> analizarTarea({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  }) async {
    fotosEnviadas.add(imagenPath);
    if (fallos.isNotEmpty) throw fallos.removeAt(0);
    return super.analizarTarea(
      padreId: padreId,
      imagenPath: imagenPath,
      gradoEscolar: gradoEscolar,
    );
  }
}

class _RecorteFalso implements ImageEditorService {
  @override
  Future<String?> recortar({required String sourcePath}) async => _fotoRecortada;
}

/// "Reintentar": la foto se conserva solo mientras el papá está en el flujo
/// de análisis y se borra al salir bien, al salir del flujo o si el error no
/// se arregla reintentando.
void main() {
  final getIt = GetIt.instance;

  late _RepositorioConFallos repo;
  late SessionProvider session;
  late AnalysisProvider analysis;
  late List<String> borradas;
  late FotosTemporales fotos;
  late GoRouter router;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await getIt.reset();

    repo = _RepositorioConFallos();
    final useCases = EduGuiaUseCases(repo);
    session = SessionProvider(useCases: useCases);
    analysis = AnalysisProvider(useCases: useCases);
    borradas = <String>[];
    fotos = FotosTemporales(borrarArchivo: (ruta) async => borradas.add(ruta));

    getIt
      ..registerSingleton<FotosTemporales>(fotos)
      ..registerSingleton<ImageEditorService>(_RecorteFalso());

    Widget pantalla(String texto) => Scaffold(body: Text(texto));
    router = GoRouter(
      initialLocation: '/escanear',
      routes: <RouteBase>[
        GoRoute(
          path: '/escanear',
          builder: (_, __) => Scaffold(
            body: ScanView(tomarFoto: (_) async => _fotoOriginal),
          ),
        ),
        GoRoute(path: '/result', builder: (_, __) => pantalla('RESULTADO')),
        GoRoute(path: '/home', builder: (_, __) => pantalla('INICIO')),
        GoRoute(path: '/premium', builder: (_, __) => pantalla('PREMIUM')),
        GoRoute(path: '/history', builder: (_, __) => pantalla('HISTORIAL')),
        GoRoute(path: '/login', builder: (_, __) => pantalla('LOGIN')),
      ],
    );
  });

  Future<void> abrirConFoto(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Premium para no pasar por el anuncio de los gratuitos.
    await session.registrar(
      nombre: 'Laura',
      correo: 'laura@mail.com',
      password: 'secreto123',
    );
    await repo.actualizarPlan(session.padre!.id, TipoPlan.premium);
    await session.recargar();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionProvider>.value(value: session),
          ChangeNotifierProvider<AnalysisProvider>.value(value: analysis),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abrir cámara'));
    await tester.pumpAndSettle();
    expect(fotos.rutas, <String>{_fotoOriginal, _fotoRecortada});

    await tester.tap(find.text('Analizar tarea'));
    await tester.pumpAndSettle();
  }

  testWidgets('si la IA falla, reintenta con la misma foto y la borra al salir bien', (tester) async {
    repo.fallos.add(
      const ServerException(
        'No pudimos preparar la guía. Intenta de nuevo.',
        code: 'IA_NO_DISPONIBLE',
        statusCode: 502,
      ),
    );
    await abrirConFoto(tester);

    // Error que se puede reintentar: la foto sigue en la caché.
    expect(find.text('No pudimos preparar la guía'), findsOneWidget);
    expect(find.text('Reintentar con la misma foto'), findsOneWidget);
    expect(find.textContaining('Guardamos la foto solo mientras'), findsOneWidget);
    expect(borradas, isEmpty);
    expect(fotos.hayFotos, isTrue);

    await tester.tap(find.text('Reintentar con la misma foto'));
    await tester.pumpAndSettle();

    // Mismo archivo, sin volver a tomar la foto; al salir bien se borra.
    expect(repo.fotosEnviadas, <String>[_fotoRecortada, _fotoRecortada]);
    expect(find.text('RESULTADO'), findsOneWidget);
    expect(borradas, containsAll(<String>[_fotoOriginal, _fotoRecortada]));
    expect(fotos.hayFotos, isFalse);
  });

  testWidgets('sin conexión también conserva la foto para reintentar', (tester) async {
    repo.fallos.add(const NetworkException());
    await abrirConFoto(tester);

    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('Reintentar con la misma foto'), findsOneWidget);
    expect(borradas, isEmpty);
  });

  testWidgets('si el papá sale del flujo después del error, la foto se borra', (tester) async {
    repo.fallos.add(const TimeoutException());
    await abrirConFoto(tester);
    expect(borradas, isEmpty);

    router.go('/home');
    await tester.pumpAndSettle();

    expect(find.text('INICIO'), findsOneWidget);
    expect(borradas, containsAll(<String>[_fotoOriginal, _fotoRecortada]));
    expect(fotos.hayFotos, isFalse);
  });

  testWidgets('"Elegir otra foto" después del error borra la foto guardada', (tester) async {
    repo.fallos.add(const TimeoutException());
    await abrirConFoto(tester);

    await tester.tap(find.text('Elegir otra foto'));
    await tester.pumpAndSettle();

    expect(borradas, containsAll(<String>[_fotoOriginal, _fotoRecortada]));
    expect(find.text('Abrir cámara'), findsOneWidget);
  });

  testWidgets('si el error no se arregla reintentando, la foto se borra de inmediato', (tester) async {
    repo.fallos.add(
      const ServerException(
        'No pudimos leer la foto. Toma otra con más luz.',
        code: 'IMAGEN_ILEGIBLE',
        statusCode: 422,
      ),
    );
    await abrirConFoto(tester);

    expect(find.text('Revisa la foto'), findsOneWidget);
    expect(find.text('Reintentar con la misma foto'), findsNothing);
    expect(borradas, containsAll(<String>[_fotoOriginal, _fotoRecortada]));
    expect(fotos.hayFotos, isFalse);
  });

  testWidgets('una guía correcta al primer intento borra la foto', (tester) async {
    await abrirConFoto(tester);

    expect(find.text('RESULTADO'), findsOneWidget);
    expect(borradas, containsAll(<String>[_fotoOriginal, _fotoRecortada]));
  });
}
