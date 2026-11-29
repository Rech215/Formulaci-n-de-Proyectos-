import 'package:eduguia_app/app.dart';
import 'package:eduguia_app/core/router/app_router.dart';
import 'package:eduguia_app/data/repositories/mock_edu_guia_repository.dart';
import 'package:eduguia_app/data/services/fotos_temporales_service.dart';
import 'package:eduguia_app/data/services/historial_service.dart';
import 'package:eduguia_app/domain/entities/suscripcion.dart';
import 'package:eduguia_app/domain/repositories/historial_repository.dart';
import 'package:eduguia_app/domain/usecases/edu_guia_use_cases.dart';
import 'package:eduguia_app/presentation/state/analysis_provider.dart';
import 'package:eduguia_app/presentation/state/onboarding_provider.dart';
import 'package:eduguia_app/presentation/state/session_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recorrido completo de la app con el repositorio simulado (USE_MOCKS=true):
/// login fallido → registro → inicio → análisis → guía → fuera de alcance →
/// límite diario → Premium → historial → borrar. La foto no se puede tomar en
/// una prueba de widgets, así que el análisis se lanza desde el provider (el
/// mismo método que llama la pantalla de escanear).
void main() {
  final getIt = GetIt.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await getIt.reset();
  });

  testWidgets('recorrido del papá de punta a punta con mocks', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repo = MockEduGuiaRepository(
      latenciaRed: Duration.zero,
      latenciaAnalisis: Duration.zero,
      simularFueraDeAlcance: true,
    );
    final useCases = EduGuiaUseCases(repo);
    getIt
      ..registerSingleton<EduGuiaUseCases>(useCases)
      ..registerSingleton<HistorialRepository>(HistorialService())
      ..registerSingleton<FotosTemporales>(FotosTemporales());

    final session = SessionProvider(
      useCases: useCases,
      historialRepository: getIt<HistorialRepository>(),
    );
    final analysis = AnalysisProvider(useCases: useCases);
    final onboarding = OnboardingProvider();
    await onboarding.cargar();
    await onboarding.completar();
    await tester.runAsync(() => session.initialize());

    final router = AppRouter.create(session: session, onboarding: onboarding);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionProvider>.value(value: session),
          ChangeNotifierProvider<AnalysisProvider>.value(value: analysis),
          ChangeNotifierProvider<OnboardingProvider>.value(value: onboarding),
        ],
        child: EduGuiaApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Sin sesión, la app abre en el login. Credenciales que no existen: no entra.
    expect(find.text('Iniciar sesión'), findsWidgets);
    await tester.enterText(find.widgetWithText(TextFormField, 'Correo electrónico'), 'laura@mail.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'secreto123');
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(session.haySesion, isFalse);
    expect(find.textContaining('correo o la contraseña'), findsWidgets);

    // 2. Registro solo con datos del papá (8+ caracteres).
    router.go('/register');
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Tu nombre'), 'Laura');
    await tester.enterText(find.widgetWithText(TextFormField, 'Correo electrónico'), 'laura@mail.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'corta');
    await tester.tap(find.widgetWithText(FilledButton, 'Crear cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Usa al menos 8 caracteres.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'secreto123');
    await tester.tap(find.widgetWithText(FilledButton, 'Crear cuenta'));
    await tester.pumpAndSettle();
    expect(session.haySesion, isTrue);
    expect(find.text('Escanea una tarea'), findsOneWidget);
    expect(session.escaneosRestantesHoy, 2);

    // 3. Primer análisis con grado → guía como mini documento.
    final padreId = session.padre!.id;
    await tester.runAsync(() => analysis.analizarTarea(padreId: padreId, imagenPath: 'tarea.jpg', gradoEscolar: '4'));
    await tester.runAsync(() => session.recargar());
    router.go('/result');
    await tester.pumpAndSettle();
    expect(find.text('Lo que está aprendiendo'), findsOneWidget);
    expect(find.text('4° de primaria'), findsOneWidget);
    expect(session.escaneosRestantesHoy, 1);

    // 4. Con MOCK_FUERA_DE_ALCANCE, la 2.ª foto del mock está fuera de alcance: aviso amable, no gasta cupo.
    await tester.runAsync(() => analysis.analizarTarea(padreId: padreId, imagenPath: 'otra.jpg'));
    await tester.runAsync(() => session.recargar());
    await tester.pumpAndSettle();
    expect(find.text('Esta foto no es de nuestra especialidad'), findsOneWidget);
    expect(session.escaneosUsadosHoy, 1);

    // Segundo análisis válido: se acaba el cupo gratuito.
    await tester.runAsync(() => analysis.analizarTarea(padreId: padreId, imagenPath: 'tarea2.jpg'));
    await tester.runAsync(() => session.recargar());
    expect(session.escaneosUsadosHoy, 2);

    // 5. Sin cupo: la pantalla de escanear muestra el límite (no se queda cargando).
    await tester.runAsync(() => analysis.analizarTarea(padreId: padreId, imagenPath: 'tarea3.jpg'));
    expect(analysis.estado, EstadoAnalisis.error);
    router.go('/escanear');
    await tester.pumpAndSettle();
    expect(find.text('Ya usaste tus análisis gratis de hoy'), findsOneWidget);
    expect(find.text('Conocer Premium · 10 al día'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 6. Gratuito: el historial muestra la invitación a Premium.
    analysis.reiniciar();
    router.go('/history');
    await tester.pumpAndSettle();
    expect(find.text('Historial exclusivo de Premium'), findsOneWidget);

    // 7. Con Premium el historial se lee del servidor y se puede borrar.
    await tester.runAsync(() => repo.actualizarPlan(padreId, TipoPlan.premium));
    await tester.runAsync(() => session.recargar());
    await tester.pumpAndSettle();
    expect(find.text('Historial exclusivo de Premium'), findsNothing);
    expect(find.byTooltip('Eliminar del historial'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Eliminar del historial').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Eliminar del historial'), findsOneWidget);

    await tester.tap(find.text('Limpiar historial'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Borrar todo'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no hay tareas guardadas'), findsOneWidget);

    // 8. Cerrar sesión de verdad.
    await tester.runAsync(() => session.cerrarSesion());
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/login');
    expect(GoRouter.of(tester.element(find.byType(Scaffold).first)), isNotNull);
  });
}
