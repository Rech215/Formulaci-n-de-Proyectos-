import { GoogleGenAI } from '@google/genai';

import { AppError } from '../../domain/errors.js';

/** Códigos HTTP que suelen resolverse solos al reintentar. */
const ESTADOS_TRANSITORIOS = new Set([408, 429, 500, 502, 503, 504]);

function esErrorDeRed(error) {
  return error instanceof TypeError
    || ['ECONNRESET', 'ETIMEDOUT', 'ECONNREFUSED', 'EAI_AGAIN', 'UND_ERR_SOCKET']
      .includes(error?.code ?? error?.cause?.code);
}

/**
 * Proveedor de IA multimodal (Google Gemini) detrás de la interfaz
 * `analizarImagen({ imagen, mimeType, systemPrompt, userPrompt }) → string`.
 * Para cambiar de modelo o de proveedor basta con otro objeto con la misma
 * interfaz.
 *
 * - Timeout por intento (`timeoutMs`); un timeout no se reintenta para no
 *   alargar la espera del papá.
 * - Un reintento ante errores transitorios (429, 5xx, red).
 * - Los logs solo incluyen estado HTTP, intento y duración: nunca la imagen,
 *   los prompts ni el texto generado.
 *
 * @param {object} opciones
 * @param {object} [opciones.cliente] Cliente compatible con `GoogleGenAI`
 *   (se inyecta en las pruebas).
 */
export function crearProveedorGemini({
  apiKey,
  model,
  timeoutMs,
  logger,
  maxOutputTokens = 8192,
  reintentos = 1,
  esperaReintentoMs = 800,
  cliente,
}) {
  // Los reintentos los controla este proveedor (el SDK haría hasta 5).
  const ai = cliente ?? new GoogleGenAI({
    apiKey,
    httpOptions: { retryOptions: { attempts: 1 } },
  });

  async function llamarUnaVez({ imagen, mimeType, systemPrompt, userPrompt }) {
    const controlador = new AbortController();
    const temporizador = setTimeout(() => controlador.abort(), timeoutMs);

    try {
      const respuesta = await ai.models.generateContent({
        model,
        contents: [
          {
            role: 'user',
            parts: [
              { inlineData: { mimeType, data: imagen.toString('base64') } },
              { text: userPrompt },
            ],
          },
        ],
        config: {
          systemInstruction: systemPrompt,
          temperature: 0.2,
          topP: 0.9,
          maxOutputTokens,
          responseMimeType: 'application/json',
          abortSignal: controlador.signal,
        },
      });

      // Una respuesta bloqueada o vacía la rechaza el validador (y se reintenta).
      return respuesta?.text ?? '';
    } catch (error) {
      if (controlador.signal.aborted) {
        const timeout = new AppError(
          'El análisis tardó demasiado. Intenta de nuevo con una foto más '
          + 'clara o con mejor señal; no se descontó de tus análisis de hoy.',
          { status: 504, code: 'IA_TIMEOUT' },
        );
        timeout.transitorio = false;
        throw timeout;
      }

      const estado = Number(error?.status) || null;
      const noDisponible = new AppError(
        'No pudimos analizar la foto en este momento. Intenta de nuevo en '
        + 'unos minutos; no se descontó de tus análisis de hoy.',
        { status: 502, code: 'IA_NO_DISPONIBLE' },
      );
      noDisponible.transitorio = ESTADOS_TRANSITORIOS.has(estado) || esErrorDeRed(error);
      noDisponible.estadoProveedor = estado;
      throw noDisponible;
    } finally {
      clearTimeout(temporizador);
    }
  }

  return {
    modelo: model,

    async analizarImagen(argumentos) {
      for (let intento = 1; ; intento += 1) {
        const inicio = Date.now();
        try {
          return await llamarUnaVez(argumentos);
        } catch (error) {
          const datos = {
            intento,
            codigo: error.code,
            estadoProveedor: error.estadoProveedor ?? null,
            duracionMs: Date.now() - inicio,
          };

          if (error.transitorio && intento <= reintentos) {
            logger?.warn(datos, 'Fallo transitorio de la IA; se reintenta');
            await new Promise((resolver) => setTimeout(resolver, esperaReintentoMs));
            continue;
          }

          if (error.estadoProveedor === 404) {
            logger?.error({ ...datos, modelo: model }, 'El modelo de IA configurado no existe (revisa GEMINI_MODEL)');
          } else {
            logger?.error(datos, 'La IA no respondió');
          }
          throw error;
        }
      }
    },
  };
}
