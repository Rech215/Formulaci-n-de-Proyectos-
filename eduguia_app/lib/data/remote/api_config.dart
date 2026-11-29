import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

abstract final class ApiConfig {
  static Future<void> load() async {
    try {
      await dotenv.load(fileName: '.env', isOptional: true);
    } catch (_) {
      // El archivo .env es opcional: se usan los valores por defecto.
    }
  }

  static String? _env(String key) {
    try {
      final value = dotenv.maybeGet(key);
      if (value == null || value.trim().isEmpty) return null;
      return value.trim();
    } catch (_) {
      return null;
    }
  }

  static String get baseUrl {
    const override = String.fromEnvironment('API_BASE_URL');
    if (override.isNotEmpty) return override;

    final fromEnv = _env('API_URL');
    if (fromEnv != null) return fromEnv;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    }
    return 'http://127.0.0.1:3000/api';
  }

  static bool get useMocks {
    const override = String.fromEnvironment('EDUGUIA_USAR_MOCK');
    if (override.isNotEmpty) return override.toLowerCase() == 'true';

    final fromEnv = _env('USE_MOCKS');
    if (fromEnv != null) return fromEnv.toLowerCase() == 'true';

    return false;
  }

  /// Solo con mocks: `MOCK_FUERA_DE_ALCANCE=true` hace que el mock simule
  /// fotos fuera de alcance (la 2.ª de cada tres). Por defecto el mock
  /// siempre devuelve una guía válida.
  static bool get mockFueraDeAlcance {
    const override = String.fromEnvironment('MOCK_FUERA_DE_ALCANCE');
    if (override.isNotEmpty) return override.toLowerCase() == 'true';

    return _env('MOCK_FUERA_DE_ALCANCE')?.toLowerCase() == 'true';
  }

  /// Tiempo máximo para el análisis de una foto. Debe ser mayor que el
  /// presupuesto de la IA en el servidor (incluye reintentos).
  static Duration get analysisTimeout {
    const override = int.fromEnvironment(
      'API_ANALYSIS_TIMEOUT_SECONDS',
      defaultValue: 0,
    );
    if (override > 0) return const Duration(seconds: override);

    final fromEnv = int.tryParse(_env('API_ANALYSIS_TIMEOUT_SECONDS') ?? '');
    return Duration(seconds: fromEnv ?? 120);
  }

  static Duration get timeout {
    const override = int.fromEnvironment(
      'API_TIMEOUT_SECONDS',
      defaultValue: 0,
    );
    if (override > 0) return const Duration(seconds: override);

    final fromEnv = int.tryParse(_env('API_TIMEOUT_SECONDS') ?? '');
    return Duration(seconds: fromEnv ?? 30);
  }
}
