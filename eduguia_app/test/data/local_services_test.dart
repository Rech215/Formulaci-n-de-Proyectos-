import 'package:eduguia_app/data/services/historial_service.dart';
import 'package:eduguia_app/domain/entities/tarea.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('HistorialService (caché local del historial)', () {
    Tarea crearTarea(String id, DateTime fecha, {String materia = 'Matemáticas'}) {
      return Tarea(
        id: id,
        gradoEscolar: '4',
        materia: materia,
        tema: 'Fracciones',
        paraElPapa: const ParaElPapa(
          comoLoEnsenaLaEscuela: 'Dividir el entero en partes iguales.',
        ),
        ejercicios: const <EjercicioGuia>[
          EjercicioGuia(preguntasGuia: <String>['¿Qué fracción representa?']),
        ],
        fechaCreacion: fecha,
      );
    }

    test('guarda, ordena por fecha y elimina entradas', () async {
      final servicio = HistorialService();
      await servicio.guardar('padre-1', crearTarea('vieja', DateTime(2026, 1, 1)));
      await servicio.guardar('padre-1', crearTarea('nueva', DateTime(2026, 2, 1)));

      final tareas = await servicio.obtener('padre-1');
      expect(tareas.map((tarea) => tarea.id), <String>['nueva', 'vieja']);

      await servicio.eliminar('padre-1', 'nueva');
      expect((await servicio.obtener('padre-1')).single.id, 'vieja');

      await servicio.limpiar('padre-1');
      expect(await servicio.obtener('padre-1'), isEmpty);
    });

    test('reemplaza la copia local con la lista del servidor', () async {
      final servicio = HistorialService();
      await servicio.guardar('padre-1', crearTarea('local', DateTime(2026, 1, 1)));

      await servicio.reemplazar('padre-1', <Tarea>[
        crearTarea('srv-1', DateTime(2026, 3, 1)),
        crearTarea('srv-2', DateTime(2026, 3, 2)),
      ]);

      final tareas = await servicio.obtener('padre-1');
      expect(tareas.map((tarea) => tarea.id), <String>['srv-2', 'srv-1']);
    });

    test('nunca guarda una foto ni su ruta', () async {
      final servicio = HistorialService();
      await servicio.guardar('padre-1', crearTarea('t1', DateTime(2026, 1, 1)));

      final prefs = await SharedPreferences.getInstance();
      final crudo = prefs.getString('eduguia_historial_padre-1')!;
      expect(crudo.contains('imagen'), isFalse);
      expect(crudo.contains('.jpg'), isFalse);
      expect(crudo.contains('nombreHijo'), isFalse);
    });

    test('ignora JSON corrupto y reemplaza por identificador', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'eduguia_historial_padre-1': 'no-es-json',
      });
      final servicio = HistorialService();

      expect(await servicio.obtener('padre-1'), isEmpty);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      await servicio.guardar('padre-1', crearTarea('tarea-1', DateTime(2026, 3, 1)));
      await servicio.guardar(
        'padre-1',
        crearTarea('tarea-1', DateTime(2026, 3, 1), materia: 'Razonamiento lógico'),
      );

      final tareas = await servicio.obtener('padre-1');
      expect(tareas.single.id, 'tarea-1');
      expect(tareas.single.materia, 'Razonamiento lógico');
    });

    test('lee guías guardadas con el formato anterior', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'eduguia_historial_padre-1': '[{"id":"vieja","materia":"Matemáticas",'
            '"temaDetectado":"Fracciones","metodoSEP":"Material concreto.",'
            '"preguntasGuia":["¿A?","¿B?","¿C?"],'
            '"fechaCreacion":"2026-01-01T00:00:00.000"}]',
      });

      final tarea = (await HistorialService().obtener('padre-1')).single;
      expect(tarea.tema, 'Fracciones');
      expect(tarea.metodoSep, 'Material concreto.');
      expect(tarea.preguntasGuia, hasLength(3));
    });
  });
}
