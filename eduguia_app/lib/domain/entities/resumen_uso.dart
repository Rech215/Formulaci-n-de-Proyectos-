import 'dart:math' as math;

import 'suscripcion.dart';

/// Resumen que devuelve `GET /resumen`: plan y cupo de análisis de hoy.
/// Es la fuente de verdad del contador que muestra la app.
class ResumenUso {
  const ResumenUso({
    required this.nombrePadre,
    required this.plan,
    required this.usadosHoy,
    required this.limiteDiario,
    required this.restantes,
    this.reiniciaEn,
    this.totalGuias = 0,
    this.fueraDeAlcanceHoy = 0,
    this.limiteFueraDeAlcance = 5,
  });

  final String nombrePadre;
  final TipoPlan plan;
  final int usadosHoy;
  final int limiteDiario;
  final int restantes;
  final DateTime? reiniciaEn;
  final int totalGuias;

  /// Fotos fuera de alcance de hoy y cuántas no gastan cupo.
  final int fueraDeAlcanceHoy;
  final int limiteFueraDeAlcance;

  bool get esPremium => plan == TipoPlan.premium;

  factory ResumenUso.fromJson(Map<String, dynamic> json) {
    final plan = TipoPlan.fromValue(json['plan'] as String?);
    final limite = (json['limiteDiario'] as num?)?.toInt() ??
        Suscripcion.limiteDiarioDe(plan);
    final usados = (json['usadosHoy'] as num?)?.toInt() ?? 0;
    return ResumenUso(
      nombrePadre: json['nombrePadre'] as String? ?? '',
      plan: plan,
      usadosHoy: usados,
      limiteDiario: limite,
      restantes: (json['restantes'] as num?)?.toInt() ??
          math.max(0, limite - usados),
      reiniciaEn: DateTime.tryParse(json['reiniciaEn'] as String? ?? ''),
      totalGuias: (json['totalGuias'] as num?)?.toInt() ?? 0,
      fueraDeAlcanceHoy: (json['fueraDeAlcanceHoy'] as num?)?.toInt() ?? 0,
      limiteFueraDeAlcance:
          (json['limiteFueraDeAlcance'] as num?)?.toInt() ?? 5,
    );
  }
}
