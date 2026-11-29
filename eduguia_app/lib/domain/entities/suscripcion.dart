import 'dart:math' as math;

import '../../core/errors/domain_exception.dart';

enum TipoPlan {
  gratuito('GRATUITO'),
  premium('PREMIUM');

  const TipoPlan(this.value);

  final String value;

  static TipoPlan fromValue(String? value) {
    return TipoPlan.values.firstWhere(
      (plan) => plan.value == value,
      orElse: () => TipoPlan.gratuito,
    );
  }
}

enum EstadoSuscripcion {
  activa('ACTIVA'),
  cancelada('CANCELADA'),
  expirada('EXPIRADA');

  const EstadoSuscripcion(this.value);

  final String value;

  static EstadoSuscripcion fromValue(String? value) {
    return EstadoSuscripcion.values.firstWhere(
      (estado) => estado.value == value,
      orElse: () => EstadoSuscripcion.activa,
    );
  }
}

/// Plan vigente y cupo de análisis del día.
///
/// El servidor es la fuente de verdad del cupo (`usadosHoy`, `limiteDiario`);
/// la app solo lo muestra.
class Suscripcion {
  const Suscripcion._({
    required this.id,
    required this.padreId,
    required this.tipoPlan,
    required this.estado,
    required this.usadosHoy,
    required this.limiteDiario,
    required this.reiniciaEn,
    required this.fechaInicio,
    required this.fechaRenovacion,
  });

  factory Suscripcion({
    required String id,
    required String padreId,
    TipoPlan tipoPlan = TipoPlan.gratuito,
    EstadoSuscripcion estado = EstadoSuscripcion.activa,
    int usadosHoy = 0,
    int? limiteDiario,
    DateTime? reiniciaEn,
    DateTime? fechaInicio,
    DateTime? fechaRenovacion,
  }) {
    final idLimpio = id.trim();
    final padreIdLimpio = padreId.trim();

    if (idLimpio.isEmpty) {
      throw const DomainException(
        'La suscripción debe tener un identificador.',
      );
    }
    if (padreIdLimpio.isEmpty) {
      throw const DomainException('La suscripción debe pertenecer a un padre.');
    }
    if (usadosHoy < 0) {
      throw const DomainException(
        'Los análisis usados no pueden ser negativos.',
      );
    }

    return Suscripcion._(
      id: idLimpio,
      padreId: padreIdLimpio,
      tipoPlan: tipoPlan,
      estado: estado,
      usadosHoy: usadosHoy,
      limiteDiario: limiteDiario ?? limiteDiarioDe(tipoPlan),
      reiniciaEn: reiniciaEn,
      fechaInicio: fechaInicio ?? DateTime.now(),
      fechaRenovacion: fechaRenovacion,
    );
  }

  static const int precioPremiumMxn = 69;
  static const int escaneosDiariosGratis = 2;
  static const int escaneosDiariosPremium = 10;
  static const Object _sinCambio = Object();

  static int limiteDiarioDe(TipoPlan plan) =>
      plan == TipoPlan.premium ? escaneosDiariosPremium : escaneosDiariosGratis;

  final String id;
  final String padreId;
  final TipoPlan tipoPlan;
  final EstadoSuscripcion estado;
  final int usadosHoy;
  final int limiteDiario;
  final DateTime? reiniciaEn;
  final DateTime fechaInicio;
  final DateTime? fechaRenovacion;

  bool get esPremium => tipoPlan == TipoPlan.premium;

  int get restantesHoy => math.max(0, limiteDiario - usadosHoy);

  bool get puedeAnalizarHoy => restantesHoy > 0;

  int get precioMensual => esPremium ? precioPremiumMxn : 0;

  Suscripcion actualizarPlan(TipoPlan nuevoPlan) {
    if (nuevoPlan == tipoPlan) {
      throw DomainException('Ya cuentas con el plan ${nuevoPlan.value}.');
    }
    return copyWith(
      tipoPlan: nuevoPlan,
      limiteDiario: limiteDiarioDe(nuevoPlan),
      estado: EstadoSuscripcion.activa,
      fechaRenovacion: nuevoPlan == TipoPlan.premium
          ? DateTime.now().add(const Duration(days: 30))
          : null,
    );
  }

  Suscripcion cancelar() {
    if (estado == EstadoSuscripcion.cancelada) {
      throw const DomainException('La suscripción ya está cancelada.');
    }
    return copyWith(
      estado: EstadoSuscripcion.cancelada,
      tipoPlan: TipoPlan.gratuito,
      limiteDiario: escaneosDiariosGratis,
    );
  }

  Suscripcion copyWith({
    TipoPlan? tipoPlan,
    EstadoSuscripcion? estado,
    int? usadosHoy,
    int? limiteDiario,
    Object? reiniciaEn = _sinCambio,
    Object? fechaRenovacion = _sinCambio,
  }) {
    return Suscripcion(
      id: id,
      padreId: padreId,
      tipoPlan: tipoPlan ?? this.tipoPlan,
      estado: estado ?? this.estado,
      usadosHoy: usadosHoy ?? this.usadosHoy,
      limiteDiario: limiteDiario ?? this.limiteDiario,
      reiniciaEn: identical(reiniciaEn, _sinCambio)
          ? this.reiniciaEn
          : reiniciaEn as DateTime?,
      fechaInicio: fechaInicio,
      fechaRenovacion: identical(fechaRenovacion, _sinCambio)
          ? this.fechaRenovacion
          : fechaRenovacion as DateTime?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'padreId': padreId,
        'tipoPlan': tipoPlan.value,
        'estado': estado.value,
        'esPremium': esPremium,
        'usadosHoy': usadosHoy,
        'limiteDiario': limiteDiario,
        'restantes': restantesHoy,
        'reiniciaEn': reiniciaEn?.toIso8601String(),
        'fechaInicio': fechaInicio.toIso8601String(),
        'fechaRenovacion': fechaRenovacion?.toIso8601String(),
      };

  factory Suscripcion.fromJson(Map<String, dynamic> json) {
    final plan = TipoPlan.fromValue(json['tipoPlan'] as String?);
    return Suscripcion(
      id: json['id'] as String? ?? '',
      padreId: json['padreId'] as String? ?? '',
      tipoPlan: plan,
      estado: EstadoSuscripcion.fromValue(json['estado'] as String?),
      usadosHoy: (json['usadosHoy'] as num?)?.toInt() ?? 0,
      limiteDiario: (json['limiteDiario'] as num?)?.toInt(),
      reiniciaEn: DateTime.tryParse(json['reiniciaEn'] as String? ?? ''),
      fechaInicio: DateTime.tryParse(json['fechaInicio'] as String? ?? ''),
      fechaRenovacion:
          DateTime.tryParse(json['fechaRenovacion'] as String? ?? ''),
    );
  }
}
