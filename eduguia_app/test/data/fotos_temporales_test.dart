import 'dart:io';

import 'package:eduguia_app/data/services/fotos_temporales_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La foto de la tarea solo vive en la caché mientras el papá está en el flujo
/// de análisis (para poder reintentar). Estas pruebas usan archivos reales.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory carpeta;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    carpeta = await Directory.systemTemp.createTemp('eduguia_fotos_');
  });

  tearDown(() async {
    if (await carpeta.exists()) await carpeta.delete(recursive: true);
  });

  Future<File> crearFoto(String nombre) async {
    final archivo = File('${carpeta.path}${Platform.pathSeparator}$nombre');
    await archivo.writeAsBytes(<int>[1, 2, 3]);
    return archivo;
  }

  test('conserva la foto registrada hasta que se pide borrarla', () async {
    final fotos = FotosTemporales();
    final original = await crearFoto('original.jpg');
    final recortada = await crearFoto('recortada.jpg');

    await fotos.registrar(original.path);
    await fotos.registrar(recortada.path);

    expect(fotos.hayFotos, isTrue);
    expect(await original.exists(), isTrue, reason: 'sigue para reintentar');

    await fotos.borrarTodas();

    expect(fotos.hayFotos, isFalse);
    expect(await original.exists(), isFalse);
    expect(await recortada.exists(), isFalse);
  });

  test('solo guarda las rutas pendientes (nunca la imagen) y las vacía al borrar', () async {
    final prefs = await SharedPreferences.getInstance();
    final fotos = FotosTemporales(preferencias: prefs);
    final foto = await crearFoto('tarea.jpg');

    await fotos.registrar(foto.path);
    expect(prefs.getStringList(FotosTemporales.clavePendientes), <String>[foto.path]);

    await fotos.borrarTodas();
    expect(prefs.containsKey(FotosTemporales.clavePendientes), isFalse);
  });

  test('al cerrar la app (detached) borra las fotos; al pausar no', () async {
    final fotos = FotosTemporales();
    final foto = await crearFoto('tarea.jpg');
    await fotos.registrar(foto.path);

    // Abrir la cámara o el recorte pausa la app: la foto debe seguir.
    await fotos.alCambiarCicloDeVida(AppLifecycleState.paused);
    await fotos.alCambiarCicloDeVida(AppLifecycleState.inactive);
    expect(await foto.exists(), isTrue);

    await fotos.alCambiarCicloDeVida(AppLifecycleState.detached);
    expect(await foto.exists(), isFalse);
    expect(fotos.hayFotos, isFalse);
  });

  test('al abrir la app borra las fotos que dejó una apertura anterior', () async {
    final prefs = await SharedPreferences.getInstance();
    final foto = await crearFoto('quedo_de_antes.jpg');

    // La app anterior registró la foto y el sistema la mató sin borrarla.
    await FotosTemporales(preferencias: prefs).registrar(foto.path);
    expect(await foto.exists(), isTrue);

    await FotosTemporales(preferencias: prefs).limpiarPendientes();

    expect(await foto.exists(), isFalse);
    expect(prefs.containsKey(FotosTemporales.clavePendientes), isFalse);
  });

  test('un archivo que ya no existe no rompe el borrado', () async {
    final fotos = FotosTemporales();
    await fotos.registrar('${carpeta.path}${Platform.pathSeparator}no_existe.jpg');

    await fotos.borrarTodas();

    expect(fotos.hayFotos, isFalse);
  });
}
