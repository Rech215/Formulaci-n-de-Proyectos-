import 'package:eduguia_app/core/errors/domain_exception.dart';
import 'package:eduguia_app/domain/entities/padre.dart';
import 'package:eduguia_app/domain/entities/resumen_uso.dart';
import 'package:eduguia_app/domain/entities/suscripcion.dart';
import 'package:eduguia_app/domain/entities/tarea.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Padre', () {
    test('normaliza el correo y rechaza correos inválidos', () {
      final padre = Padre(id: 'p1', nombre: 'Ana', correo: ' ANA@Mail.com ');
      expect(padre.correo, 'ana@mail.com');

      expect(
        () => Padre(id: 'p2', nombre: 'Ana', correo: 'no-es-correo'),
        throwsA(isA<DomainException>()),
      );
    });

    test('se lee del perfil del servidor sin datos de hijos', () {
      final padre = Padre.fromJson(<String, dynamic>{
        'id': 'abc',
        'nombre': 'Laura',
        'correo': 'laura@ejemplo.mx',
        'planActual': 'PREMIUM',
        'fechaRegistro': '2026-11-01T10:00:00.000Z',
      });

      expect(padre.planActual, TipoPlan.premium);
      expect(padre.toJson().containsKey('hijos'), isFalse);
    });
  });

  group('Tarea (guía nueva)', () {
    Map<String, dynamic> respuestaServidor() => <String, dynamic>{
          'id': 't1',
          'estado': 'COMPLETADA',
          'fechaCreacion': '2026-11-17T18:00:00.000Z',
          'gradoEscolar': '2',
          'fueraDeAlcance': false,
          'mensaje': 'Aquí tienes una guía.',
          'materia': 'Matemáticas',
          'tema': 'Sumas con transformación',
          'gradoEstimado': '2° de primaria',
          'paraElPapa': <String, dynamic>{
            'queEstaAprendiendo': 'Sumar llevando.',
            'comoLoEnsenaLaEscuela': 'Con material concreto.',
            'erroresComunes': <String>['Olvidar la decena.', ''],
          },
          'ejemploParecido': <String, dynamic>{
            'planteamiento': 'Suma 36 + 27.',
            'pasos': <String>['Unidades: 6 + 7 = 13.', 'Resultado: 63.'],
          },
          'ejercicios': <dynamic>[
            <String, dynamic>{
              'queSePide': 'Resolver 47 + 38.',
              'pistas': <String>['Empieza por las unidades.'],
              'preguntasGuia': <String>['¿A?', '¿B?', '¿C?'],
            },
          ],
          'paraElNino': '¡Tú puedes!',
        };

    test('parsea todas las secciones de la guía', () {
      final tarea = Tarea.fromJson(respuestaServidor());

      expect(tarea.fueraDeAlcance, isFalse);
      expect(tarea.gradoTexto, '2° de primaria');
      expect(tarea.tema, 'Sumas con transformación');
      expect(tarea.paraElPapa.queEstaAprendiendo, 'Sumar llevando.');
      expect(tarea.paraElPapa.erroresComunes, <String>['Olvidar la decena.']);
      expect(tarea.ejemploParecido.pasos, hasLength(2));
      expect(tarea.ejercicios.single.queSePide, 'Resolver 47 + 38.');
      expect(tarea.ejercicios.single.preguntasGuia, hasLength(3));
      expect(tarea.paraElNino, '¡Tú puedes!');
      // Alias que usan las pantallas existentes.
      expect(tarea.metodoSep, 'Con material concreto.');
      expect(tarea.preguntasGuia, hasLength(3));
    });

    test('ida y vuelta por JSON sin foto ni datos del niño', () {
      final json = Tarea.fromJson(respuestaServidor()).toJson();
      expect(json.containsKey('imagenUrl'), isFalse);
      expect(json.containsKey('nombreHijo'), isFalse);
      expect(Tarea.fromJson(json).ejercicios.single.pistas, hasLength(1));
    });

    test('fuera de alcance: sin id y solo con mensaje', () {
      final tarea = Tarea.fromJson(<String, dynamic>{
        'id': null,
        'fueraDeAlcance': true,
        'mensaje': 'Esta foto parece ser de Español.',
        'materia': 'Español',
        'ejercicios': <dynamic>[],
      });

      expect(tarea.fueraDeAlcance, isTrue);
      expect(tarea.mensaje, contains('Español'));
      expect(tarea.ejercicios, isEmpty);
    });

    test('una guía en alcance sin id es inválida', () {
      expect(
        () => Tarea.fromJson(<String, dynamic>{'id': '', 'materia': 'Matemáticas'}),
        throwsA(isA<DomainException>()),
      );
    });

    test('el grado es opcional', () {
      final tarea = Tarea.fromJson(<String, dynamic>{'id': 't2', 'gradoEscolar': null});
      expect(tarea.gradoEscolar, isNull);
      expect(tarea.gradoTexto, isNull);
    });
  });

  group('Suscripcion', () {
    test('define cuotas diarias de 2 y 10 análisis', () {
      final gratuito = Suscripcion(id: 's1', padreId: 'p1');
      final premium = Suscripcion(
        id: 's2',
        padreId: 'p1',
        tipoPlan: TipoPlan.premium,
      );

      expect(gratuito.limiteDiario, 2);
      expect(premium.limiteDiario, 10);
      expect(premium.precioMensual, 69);
    });

    test('lee el cupo de hoy que informa el servidor', () {
      final suscripcion = Suscripcion.fromJson(<String, dynamic>{
        'id': 's1',
        'padreId': 'p1',
        'tipoPlan': 'GRATUITO',
        'estado': 'ACTIVA',
        'usadosHoy': 2,
        'limiteDiario': 2,
        'restantes': 0,
        'reiniciaEn': '2026-11-18T06:00:00.000Z',
      });

      expect(suscripcion.usadosHoy, 2);
      expect(suscripcion.restantesHoy, 0);
      expect(suscripcion.puedeAnalizarHoy, isFalse);
      expect(suscripcion.reiniciaEn, DateTime.utc(2026, 11, 18, 6));
    });

    test('no permite cambiar al mismo plan', () {
      final premium = Suscripcion(
        id: 's1',
        padreId: 'p1',
        tipoPlan: TipoPlan.premium,
      );
      expect(
        () => premium.actualizarPlan(TipoPlan.premium),
        throwsA(isA<DomainException>()),
      );
    });
  });

  group('ResumenUso', () {
    test('lee plan, usadosHoy, limiteDiario y restantes', () {
      final resumen = ResumenUso.fromJson(<String, dynamic>{
        'nombrePadre': 'Laura',
        'plan': 'PREMIUM',
        'usadosHoy': 3,
        'limiteDiario': 10,
        'restantes': 7,
        'reiniciaEn': '2026-11-18T06:00:00.000Z',
        'totalGuias': 12,
      });

      expect(resumen.esPremium, isTrue);
      expect(resumen.restantes, 7);
      expect(resumen.totalGuias, 12);
    });
  });
}
