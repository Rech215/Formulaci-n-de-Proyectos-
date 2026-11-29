import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fotos de la tarea que la cámara y el recorte dejan en la caché del
/// teléfono mientras el papá está en el flujo de análisis.
///
/// La foto se conserva **solo** para poder reintentar el análisis sin tomarla
/// de nuevo. Se borra:
/// - cuando el análisis sale bien (guía o aviso de fuera de alcance),
/// - cuando el papá sale del flujo (cambia de foto, va a otra pantalla o el
///   error no se arregla reintentando),
/// - al cerrar la app ([alCambiarCicloDeVida] con `detached`), y
/// - al abrir la app, si el sistema la cerró sin avisar ([limpiarPendientes]).
///
/// Para lo último se guardan en `SharedPreferences` las **rutas** pendientes de
/// borrar (nunca la imagen). La lista se vacía en cuanto se borran.
class FotosTemporales with WidgetsBindingObserver {
  FotosTemporales({
    SharedPreferences? preferencias,
    Future<void> Function(String ruta)? borrarArchivo,
  })  : _preferencias = preferencias,
        _borrarArchivo = borrarArchivo ?? _borrarDelDisco;

  static const String clavePendientes = 'fotos_temporales_pendientes';

  SharedPreferences? _preferencias;
  final Future<void> Function(String ruta) _borrarArchivo;
  final Set<String> _rutas = <String>{};

  /// Rutas que se están conservando ahora mismo.
  Set<String> get rutas => Set<String>.unmodifiable(_rutas);

  bool get hayFotos => _rutas.isNotEmpty;

  Future<SharedPreferences> _prefs() async =>
      _preferencias ??= await SharedPreferences.getInstance();

  /// Registra un archivo temporal (foto original o recortada).
  Future<void> registrar(String ruta) async {
    if (ruta.isEmpty || !_rutas.add(ruta)) return;
    await _guardarPendientes();
  }

  /// Borra del teléfono todas las fotos registradas.
  Future<void> borrarTodas() async {
    final rutas = _rutas.toList(growable: false);
    _rutas.clear();
    await _borrarArchivos(rutas);
    await _guardarPendientes();
  }

  /// Borra las fotos que quedaron de una apertura anterior (la app se cerró
  /// a la fuerza o el sistema la mató antes de poder borrarlas).
  Future<void> limpiarPendientes() async {
    try {
      final prefs = await _prefs();
      final pendientes = prefs.getStringList(clavePendientes) ?? <String>[];
      await _borrarArchivos(pendientes.where((r) => !_rutas.contains(r)));
      await _guardarPendientes();
    } catch (_) {
      // Sin almacenamiento disponible no hay lista que limpiar.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    alCambiarCicloDeVida(state);
  }

  /// Al cerrar la app (`detached`) se borran las fotos. `paused` no cuenta:
  /// abrir la cámara o el recorte también pausa la app.
  Future<void> alCambiarCicloDeVida(AppLifecycleState state) async {
    if (state == AppLifecycleState.detached) await borrarTodas();
  }

  Future<void> _borrarArchivos(Iterable<String> rutas) async {
    for (final ruta in rutas) {
      try {
        await _borrarArchivo(ruta);
      } catch (_) {
        // Si el sistema ya lo borró, no hay nada que hacer.
      }
    }
  }

  static Future<void> _borrarDelDisco(String ruta) async {
    final archivo = File(ruta);
    if (await archivo.exists()) await archivo.delete();
  }

  Future<void> _guardarPendientes() async {
    try {
      final prefs = await _prefs();
      if (_rutas.isEmpty) {
        await prefs.remove(clavePendientes);
      } else {
        await prefs.setStringList(clavePendientes, _rutas.toList());
      }
    } catch (_) {
      // Si no se puede guardar la lista, el borrado en memoria sigue funcionando.
    }
  }
}
