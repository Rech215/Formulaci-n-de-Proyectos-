import 'package:flutter/material.dart';

import '../../core/errors/domain_exception.dart';
import '../../core/errors/network_exceptions.dart';
import '../../core/theme/app_colors.dart';

/// Qué puede hacer el papá después de un error.
enum AccionError { reintentar, nuevaFoto, premium, inicio, historial, iniciarSesion }

/// Presentación de un error para un papá: título corto, mensaje claro,
/// icono, color y acciones sugeridas.
class InfoError {
  const InfoError({
    required this.titulo,
    required this.mensaje,
    required this.icono,
    required this.color,
    this.acciones = const <AccionError>[AccionError.reintentar],
  });

  final String titulo;
  final String mensaje;
  final IconData icono;
  final Color color;
  final List<AccionError> acciones;
}

const String _noSeDesconto = 'No se descontó de tus análisis de hoy.';

/// Traduce cualquier error del dominio (incluidos los códigos del backend:
/// LIMITE_DIARIO, LIMITE_FUERA_DE_ALCANCE, PREMIUM_REQUERIDO, IA_TIMEOUT, 502
/// de la IA, sin conexión...) a algo que un papá entienda.
InfoError infoDeError(DomainException? error, {bool esPremium = false}) {
  if (error is NetworkException) {
    return InfoError(
      titulo: 'Sin conexión',
      mensaje: error.message,
      icono: Icons.wifi_off_rounded,
      color: AppColors.orange600,
    );
  }

  if (error is TimeoutException) {
    return const InfoError(
      titulo: 'La IA tardó demasiado',
      mensaje: 'Intenta de nuevo con una foto más clara o con mejor señal. '
          '$_noSeDesconto',
      icono: Icons.hourglass_bottom_rounded,
      color: AppColors.yellow600,
    );
  }

  if (error is ServerException) {
    switch (error.code) {
      case 'LIMITE_DIARIO':
        return InfoError(
          titulo: esPremium
              ? 'Ya usaste tus análisis de hoy'
              : 'Ya usaste tus análisis gratis de hoy',
          mensaje: '${error.message} El cupo se renueva a medianoche '
              '(hora del centro de México).',
          icono: Icons.lock_clock_outlined,
          color: AppColors.red600,
          acciones: esPremium
              ? const <AccionError>[AccionError.historial, AccionError.inicio]
              : const <AccionError>[AccionError.premium, AccionError.inicio],
        );
      case 'LIMITE_FUERA_DE_ALCANCE':
        return InfoError(
          titulo: 'Esta foto no es de matemáticas',
          mensaje: error.message,
          icono: Icons.do_not_disturb_on_outlined,
          color: AppColors.orange600,
          acciones: const <AccionError>[AccionError.nuevaFoto, AccionError.inicio],
        );
      case 'PREMIUM_REQUERIDO':
        return InfoError(
          titulo: 'Función Premium',
          mensaje: error.message,
          icono: Icons.workspace_premium_outlined,
          color: AppColors.brand700,
          acciones: const <AccionError>[AccionError.premium, AccionError.inicio],
        );
      case 'IA_TIMEOUT':
        return InfoError(
          titulo: 'La IA tardó demasiado',
          mensaje: error.message,
          icono: Icons.hourglass_bottom_rounded,
          color: AppColors.yellow600,
        );
      case 'IA_NO_DISPONIBLE':
      case 'RESPUESTA_IA_INVALIDA':
      case 'RESPUESTA_IA_NO_PERMITIDA':
        return InfoError(
          titulo: 'No pudimos preparar la guía',
          mensaje: error.message,
          icono: Icons.cloud_off_rounded,
          color: AppColors.red600,
        );
      case 'NO_AUTORIZADO':
        return InfoError(
          titulo: 'Tu sesión terminó',
          mensaje: error.message,
          icono: Icons.lock_outline,
          color: AppColors.slate700,
          acciones: const <AccionError>[AccionError.iniciarSesion],
        );
      case 'IMAGEN_REQUERIDA':
      case 'IMAGEN_INVALIDA':
      case 'IMAGEN_ILEGIBLE':
      case 'IMAGEN_DEMASIADO_GRANDE':
      case 'FORMATO_IMAGEN_INVALIDO':
        return InfoError(
          titulo: 'Revisa la foto',
          mensaje: error.message,
          icono: Icons.image_not_supported_outlined,
          color: AppColors.orange600,
          acciones: const <AccionError>[AccionError.nuevaFoto],
        );
      case 'DEMASIADOS_ANALISIS':
      case 'DEMASIADAS_SOLICITUDES':
        return InfoError(
          titulo: 'Vas muy rápido',
          mensaje: error.message,
          icono: Icons.speed_outlined,
          color: AppColors.yellow600,
        );
    }

    if ((error.statusCode ?? 0) >= 500) {
      return InfoError(
        titulo: 'Algo salió mal de nuestro lado',
        mensaje: error.message,
        icono: Icons.cloud_off_rounded,
        color: AppColors.red600,
      );
    }
  }

  return InfoError(
    titulo: 'Algo salió mal',
    mensaje: error?.message ?? 'Ocurrió un error inesperado. Intenta de nuevo.',
    icono: Icons.error_outline_rounded,
    color: AppColors.slate700,
  );
}

/// Texto del botón de cada acción. Con [conFotoGuardada], "reintentar" usa
/// la misma foto (sigue en la caché mientras el papá está en el flujo).
String textoDeAccion(AccionError accion, {bool conFotoGuardada = false}) {
  return switch (accion) {
    AccionError.reintentar => conFotoGuardada
        ? 'Reintentar con la misma foto'
        : 'Tomar la foto de nuevo',
    AccionError.nuevaFoto => 'Elegir otra foto',
    AccionError.premium => 'Conocer Premium · 10 al día',
    AccionError.inicio => 'Volver al inicio',
    AccionError.historial => 'Ver mi historial',
    AccionError.iniciarSesion => 'Iniciar sesión',
  };
}

IconData iconoDeAccion(AccionError accion, {bool conFotoGuardada = false}) {
  return switch (accion) {
    AccionError.reintentar =>
      conFotoGuardada ? Icons.refresh_rounded : Icons.photo_camera_outlined,
    AccionError.nuevaFoto => Icons.photo_library_outlined,
    AccionError.premium => Icons.workspace_premium_outlined,
    AccionError.inicio => Icons.home_outlined,
    AccionError.historial => Icons.history_edu_outlined,
    AccionError.iniciarSesion => Icons.login,
  };
}
