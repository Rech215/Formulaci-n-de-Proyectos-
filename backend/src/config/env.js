import 'dotenv/config';
import { z } from 'zod';

const envSchema = z.object({
  NODE_ENV: z
    .enum(['development', 'test', 'production'])
    .default('development'),
  PORT: z.coerce.number().int().positive().default(3000),
  CORS_ORIGIN: z.string().default('*'),
  // Detrás de un proxy o balanceador (HTTPS en producción) indica cuántos
  // saltos son de confianza, por ejemplo "1". Vacío = sin proxy.
  TRUST_PROXY: z.string().optional().default(''),
  DATABASE_URL: z.string().optional().default(''),
  MONGODB_URI: z.string().optional().default(''),
  JWT_SECRET: z.string().min(32, 'JWT_SECRET debe tener al menos 32 caracteres.'),
  JWT_EXPIRES_IN: z.string().default('30d'),
  GEMINI_API_KEY: z.string().min(1, 'GEMINI_API_KEY es obligatorio.'),
  // gemini-2.0-flash se apagó el 1-jun-2026. Reemplazo recomendado por Google.
  GEMINI_MODEL: z.string().default('gemini-3.6-flash'),
  // Tiempo máximo por intento. La app espera hasta 120 s en total (incluye
  // un reintento), así que este valor debe quedar por debajo de ~40 s.
  AI_TIMEOUT_MS: z.coerce.number().int().positive().default(30000),
  MAX_IMAGE_MB: z.coerce.number().positive().default(10),
  // Fotos fuera de alcance por día que no gastan cupo (anti-abuso).
  MAX_FUERA_DE_ALCANCE_DIARIO: z.coerce.number().int().min(0).default(5),
  REVENUECAT_SECRET_KEY: z.string().optional().default(''),
  REVENUECAT_ENTITLEMENT_ID: z.string().default('premium'),
  REVENUECAT_WEBHOOK_SECRET: z.string().optional().default(''),
}).refine(
  (datos) => Boolean(datos.DATABASE_URL?.trim() || datos.MONGODB_URI?.trim()),
  {
    message: 'Debes configurar DATABASE_URL o MONGODB_URI.',
    path: ['DATABASE_URL'],
  },
);

const parsed = envSchema.safeParse(process.env);

if (!parsed.success) {
  const detalles = parsed.error.issues
    .map((issue) => `  - ${issue.path.join('.')}: ${issue.message}`)
    .join('\n');
  throw new Error(`Configuración inválida de variables de entorno:\n${detalles}`);
}

export const env = Object.freeze(parsed.data);

export const esProduccion = env.NODE_ENV === 'production';
