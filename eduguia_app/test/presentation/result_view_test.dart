import 'package:eduguia_app/data/repositories/in_memory_edu_guia_repository.dart';
import 'package:eduguia_app/domain/entities/tarea.dart';
import 'package:eduguia_app/domain/usecases/edu_guia_use_cases.dart';
import 'package:eduguia_app/presentation/state/analysis_provider.dart';
import 'package:eduguia_app/presentation/state/session_provider.dart';
import 'package:eduguia_app/presentation/views/result_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Future<void> mostrar(WidgetTester tester, Tarea tarea) async {
  final useCases = EduGuiaUseCases(InMemoryEduGuiaRepository());
  final analysis = AnalysisProvider(useCases: useCases)..mostrarTarea(tarea);
  final session = SessionProvider(useCases: useCases);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AnalysisProvider>.value(value: analysis),
        ChangeNotifierProvider<SessionProvider>.value(value: session),
      ],
      child: const MaterialApp(home: Scaffold(body: ResultView())),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> verTexto(WidgetTester tester, String texto) async {
  await tester.scrollUntilVisible(find.text(texto), 200);
  expect(find.text(texto), findsOneWidget);
}

void main() {
  testWidgets('muestra la guía como mini documento con todas las secciones', (tester) async {
    await mostrar(
      tester,
      InMemoryEduGuiaRepository.guiaDeEjemplo(id: 't1', gradoEscolar: '4'),
    );

    expect(find.text('Fracciones equivalentes'), findsOneWidget);
    expect(find.text('4° de primaria'), findsOneWidget);
    for (final seccion in <String>[
      'Lo que está aprendiendo',
      'Cómo lo enseñan en la escuela',
      'Errores comunes',
      'Ejemplo parecido resuelto',
      'Ejercicios de la foto',
      'Para tu hijo',
    ]) {
      await verTexto(tester, seccion);
    }

    // El primer ejercicio viene abierto con pistas y 3 preguntas guía.
    await verTexto(tester, 'Ejercicio 1');
    await verTexto(tester, 'Pistas');
    await verTexto(tester, 'Pregúntale a tu hijo');
    await verTexto(tester, '¿Qué representa cada parte de la tira?');
  });

  testWidgets('oculta las secciones vacías (guías con el formato anterior)', (tester) async {
    await mostrar(
      tester,
      Tarea.fromJson(<String, dynamic>{
        'id': 'vieja',
        'materia': 'Matemáticas',
        'temaDetectado': 'Fracciones',
        'metodoSEP': 'Material concreto.',
        'preguntasGuia': <String>['¿A?', '¿B?', '¿C?'],
      }),
    );

    expect(find.text('Cómo lo enseñan en la escuela'), findsOneWidget);
    expect(find.text('Lo que está aprendiendo'), findsNothing);
    expect(find.text('Ejemplo parecido resuelto'), findsNothing);
    expect(find.text('Para tu hijo'), findsNothing);
  });

  testWidgets('fuera de alcance: aviso amable y botón para escanear otra foto', (tester) async {
    await mostrar(
      tester,
      Tarea(
        id: '',
        fueraDeAlcance: true,
        mensaje: 'Esta foto parece ser de Español.',
      ),
    );

    expect(find.text('Esta foto no es de nuestra especialidad'), findsOneWidget);
    expect(find.text('Esta foto parece ser de Español.'), findsOneWidget);
    expect(find.text('Este intento no se descontó de tus análisis de hoy.'), findsOneWidget);
    expect(find.text('Escanear otra foto'), findsOneWidget);
    expect(find.text('Ejercicios de la foto'), findsNothing);
  });
}
