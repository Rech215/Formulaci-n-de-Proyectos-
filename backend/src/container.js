import { crearAuthService } from './application/services/auth.service.js';
import { crearSuscripcionService } from './application/services/suscripcion.service.js';
import { crearTareaService } from './application/services/tarea.service.js';
import { obtenerPool, pool } from './config/database.js';
import { crearProveedorGemini } from './infrastructure/ai/geminiVision.provider.js';
import {
  construirPromptUsuario,
  construirSystemPrompt,
} from './infrastructure/ai/prompts/asesorPedagogico.prompt.js';
import { parsearResultadoIA } from './infrastructure/ai/resultadoAnalisis.validator.js';
import { crearRepositoriosPostgres } from './infrastructure/persistence/postgres/index.js';
import { crearRepositoriosMongo } from './infrastructure/persistence/repositories/index.js';
import { sanearImagen } from './infrastructure/privacy/imagen.privacy.js';
import { crearRevenueCatClient } from './infrastructure/revenuecat/revenuecat.client.js';

/**
 * Composición de dependencias.
 *
 * `repositorios`, `proveedorIA`, `reloj` y `costoBcrypt` se pueden inyectar
 * (por ejemplo, repositorios en memoria y una IA falsa en las pruebas).
 */
export function crearContenedor({
  env,
  logger,
  repositorios = env?.DATABASE_URL
    ? crearRepositoriosPostgres(pool ?? obtenerPool(env.DATABASE_URL))
    : crearRepositoriosMongo(),
  proveedorIA = crearProveedorGemini({
    apiKey: env.GEMINI_API_KEY,
    model: env.GEMINI_MODEL,
    timeoutMs: env.AI_TIMEOUT_MS,
    logger,
  }),
  reloj,
  costoBcrypt,
}) {
  const {
    padreRepository,
    suscripcionRepository,
    usoRepository,
    consultaRepository,
  } = repositorios;

  const authService = crearAuthService({
    padreRepository,
    suscripcionRepository,
    jwtSecret: env.JWT_SECRET,
    jwtExpiresIn: env.JWT_EXPIRES_IN,
    costoBcrypt,
  });

  const suscripcionService = crearSuscripcionService({
    padreRepository,
    suscripcionRepository,
    usoRepository,
    reloj,
    limiteFueraDeAlcance: env.MAX_FUERA_DE_ALCANCE_DIARIO,
  });

  const tareaService = crearTareaService({
    suscripcionService,
    consultaRepository,
    proveedorIA,
    construirSystemPrompt,
    construirPromptUsuario,
    parsearResultadoIA,
    sanearImagen,
    logger,
  });

  const revenueCatClient = crearRevenueCatClient({
    secretKey: env.REVENUECAT_SECRET_KEY,
    entitlementId: env.REVENUECAT_ENTITLEMENT_ID,
  });

  return {
    ...repositorios,
    authService,
    suscripcionService,
    tareaService,
    proveedorIA,
    revenueCatClient,
  };
}
