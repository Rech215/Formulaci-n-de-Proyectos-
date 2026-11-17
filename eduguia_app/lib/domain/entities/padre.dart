import '../../core/errors/domain_exception.dart';
import 'suscripcion.dart';

/// Cuenta del papá o tutor. Solo guarda sus propios datos: EduGuía no pide
/// ni almacena datos del niño.
class Padre {
  const Padre._({
    required this.id,
    required this.nombre,
    required this.correo,
    required this.planActual,
    required this.fechaRegistro,
  });

  factory Padre({
    required String id,
    required String nombre,
    required String correo,
    TipoPlan planActual = TipoPlan.gratuito,
    DateTime? fechaRegistro,
  }) {
    final idLimpio = id.trim();
    final nombreLimpio = nombre.trim();
    final correoLimpio = correo.trim().toLowerCase();

    if (idLimpio.isEmpty) {
      throw const DomainException('El padre debe tener un identificador.');
    }
    if (nombreLimpio.length < 2) {
      throw const DomainException(
        'El nombre debe tener al menos 2 caracteres.',
      );
    }
    if (!_regexCorreo.hasMatch(correoLimpio)) {
      throw DomainException('Correo electrónico inválido: "$correo".');
    }

    return Padre._(
      id: idLimpio,
      nombre: nombreLimpio,
      correo: correoLimpio,
      planActual: planActual,
      fechaRegistro: fechaRegistro ?? DateTime.now(),
    );
  }

  static final RegExp _regexCorreo = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  final String id;
  final String nombre;
  final String correo;
  final TipoPlan planActual;
  final DateTime fechaRegistro;

  Padre copyWith({
    String? nombre,
    String? correo,
    TipoPlan? planActual,
    DateTime? fechaRegistro,
  }) {
    return Padre(
      id: id,
      nombre: nombre ?? this.nombre,
      correo: correo ?? this.correo,
      planActual: planActual ?? this.planActual,
      fechaRegistro: fechaRegistro ?? this.fechaRegistro,
    );
  }

  Padre actualizarPlan(TipoPlan nuevoPlan) => copyWith(planActual: nuevoPlan);

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'correo': correo,
        'planActual': planActual.value,
        'fechaRegistro': fechaRegistro.toIso8601String(),
      };

  factory Padre.fromJson(Map<String, dynamic> json) {
    return Padre(
      id: json['id'] as String? ?? '',
      nombre: json['nombre'] as String? ?? '',
      correo: json['correo'] as String? ?? '',
      planActual: TipoPlan.fromValue(json['planActual'] as String?),
      fechaRegistro: DateTime.tryParse(json['fechaRegistro'] as String? ?? ''),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is Padre &&
        other.id == id &&
        other.nombre == nombre &&
        other.correo == correo &&
        other.planActual == planActual &&
        other.fechaRegistro == fechaRegistro;
  }

  @override
  int get hashCode => Object.hash(id, nombre, correo, planActual, fechaRegistro);
}
