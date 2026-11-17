/**
 * Prueba manual del análisis con Gemini real (opcional).
 *
 *   npm run probar:ia -- ruta/a/foto.jpg [grado]
 *
 * Usa el mismo flujo que la API (saneamiento sin EXIF, prompt, validador,
 * reintento estricto) con repositorios en memoria: no necesita MongoDB y no
 * guarda la foto. Si no hay GEMINI_API_KEY en backend/.env, no llama a nada.
 * Nunca imprime la clave.
 */
import 'dotenv/config';

import { readFile } from 'node:fs/promises';
import { extname } from 'node:path';

import pino from 'pino';

import { crearSuscripcionService } from '../src/application/services/suscripcion.service.js';
import { crearTareaService } from '../src/application/services/tarea.service.js';
import { crearProveedorGemini } from '../src/infrastructure/ai/geminiVision.provider.js';
import {
  construirPromptUsuario,
  construirSystemPrompt,
} from '../src/infrastructure/ai/prompts/asesorPedagogico.prompt.js';
import { parsearResultadoIA } from '../src/infrastructure/ai/resultadoAnalisis.validator.js';
import { crearRepositoriosEnMemoria } from '../src/infrastructure/persistence/repositories/memoria.js';
import { sanearImagen } from '../src/infrastructure/privacy/imagen.privacy.js';

const MIME = { '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp' };
const CLAVE_DE_EJEMPLO = 'tu-api-key-de-google-ai-studio';

const [ruta, grado] = process.argv.slice(2);

if (!ruta) {
  console.error('Uso: npm run probar:ia -- ruta/a/foto.jpg [grado 1-6]');
  process.exit(1);
}

const apiKey = process.env.GEMINI_API_KEY?.trim();
if (!apiKey || apiKey === CLAVE_DE_EJEMPLO) {
  console.log('No hay GEMINI_API_KEY configurada en backend/.env: no se llamó a Gemini.');
  process.exit(0);
}

const mimeType = MIME[extname(ruta).toLowerCase()];
if (!mimeType) {
  console.error('Usa una foto .jpg, .png o .webp.');
  process.exit(1);
}
if (grado && !/^[1-6]$/.test(grado)) {
  console.error('El grado debe ser un número del 1 al 6.');
  process.exit(1);
}

const logger = pino({ level: 'warn' });
const modelo = process.env.GEMINI_MODEL?.trim() || 'gemini-3.6-flash';
const repositorios = crearRepositoriosEnMemoria();
const suscripcionService = crearSuscripcionService(repositorios);
const tareaService = crearTareaService({
  suscripcionService,
  consultaRepository: repositorios.consultaRepository,
  proveedorIA: crearProveedorGemini({
    apiKey,
    model: modelo,
    timeoutMs: Number(process.env.AI_TIMEOUT_MS) || 30000,
    logger,
  }),
  construirSystemPrompt,
  construirPromptUsuario,
  parsearResultadoIA,
  sanearImagen,
  logger,
});

const padre = await repositorios.padreRepository.crear({
  nombre: 'Prueba',
  correo: 'prueba@local.test',
  passwordHash: 'no-aplica',
});

console.log(`Analizando ${ruta} con ${modelo}${grado ? ` (grado ${grado}°)` : ''}...`);
const inicio = Date.now();

try {
  const resultado = await tareaService.analizar({
    padre,
    gradoEscolar: grado ?? null,
    imagen: await readFile(ruta),
    mimeType,
  });
  const guia = resultado.fueraDeAlcance ? resultado.guia : resultado.consulta;
  const { _id, padreId, creadoEn, modeloIA, duracionMs, ...contenido } = guia;
  console.log(JSON.stringify(contenido, null, 2));
  console.log(`\nListo en ${((Date.now() - inicio) / 1000).toFixed(1)} s · `
    + (resultado.fueraDeAlcance ? 'fuera de alcance (no gasta cupo)' : 'guía válida'));
} catch (error) {
  console.error(`\nNo se obtuvo una guía: ${error.code ?? error.name} — ${error.message}`);
  if (error.details) console.error(JSON.stringify(error.details, null, 2));
  process.exit(2);
}
