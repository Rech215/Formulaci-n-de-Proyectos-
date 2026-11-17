import { AppError } from '../../domain/errors.js';
import {
  CODIGO_RESPUESTA_INVALIDA,
  CODIGO_RESPUESTA_NO_PERMITIDA,
} from '../../infrastructure/ai/resultadoAnalisis.validator.js';

/** Problemas de contenido que justifican un segundo intento más estricto. */
const CODIGOS_REINTENTABLES = new Set([
  CODIGO_RESPUESTA_INVALIDA,
  CODIGO_RESPUESTA_NO_PERMITIDA,
]);

/**
 * Orquesta el análisis de una tarea escolar.
 *
 *  1. Reserva atómica del análisis del día (2 gratuito / 10 Premium).
 *  2. Saneamiento de la imagen en memoria (sin EXIF, sin disco).
 *  3. Llamada al proveedor de IA con el prompt de sistema.
 *  4. Validación del contrato y detección de fugas de respuesta. Si la guía
 *     revela una respuesta o viene incompleta, se reintenta UNA vez con una
 *     instrucción más estricta; si vuelve a fallar, 502 sin cobrar.
 *  5. Si la foto está fuera de alcance, se libera el cupo y no se guarda.
 *  6. Persistencia únicamente del resultado pedagógico.
 *
 * Los buffers de la imagen se sobrescriben con ceros al terminar.
 */
export function crearTareaService({
  suscripcionService,
  consultaRepository,
  proveedorIA,
  construirSystemPrompt,
  construirPromptUsuario,
  parsearResultadoIA,
  sanearImagen,
  logger,
}) {
  async function liberarSinOcultarError(reserva) {
    try {
      await suscripcionService.liberarConsulta(reserva);
    } catch (error) {
      logger?.error({ error: error?.name }, 'No se pudo liberar la reserva del análisis');
    }
  }

  async function obtenerGuiaValidada({ imagen, mimeType, gradoEscolar }) {
    for (const estricto of [false, true]) {
      const texto = await proveedorIA.analizarImagen({
        imagen,
        mimeType,
        systemPrompt: construirSystemPrompt({ gradoEscolar, estricto }),
        userPrompt: construirPromptUsuario({ gradoEscolar, estricto }),
      });

      try {
        return parsearResultadoIA(texto);
      } catch (error) {
        const reintentable = error instanceof AppError
          && CODIGOS_REINTENTABLES.has(error.code);
        if (!reintentable || estricto) throw error;

        logger?.warn(
          { codigo: error.code, campos: (error.details ?? []).map((d) => d.campo) },
          'Guía rechazada por el validador; se reintenta con instrucción estricta',
        );
      }
    }
    throw new Error('Inalcanzable');
  }

  return {
    /**
     * @returns {Promise<{ fueraDeAlcance: boolean, consulta?: object, guia?: object }>}
     */
    async analizar({ padre, gradoEscolar = null, imagen, mimeType }) {
      if (!Buffer.isBuffer(imagen) || imagen.length === 0) {
        throw new AppError('Necesitamos la foto de la tarea para analizarla.', {
          status: 422,
          code: 'IMAGEN_REQUERIDA',
        });
      }

      try {
        const reserva = await suscripcionService.reservarConsulta(padre);
        const inicio = Date.now();
        let cobrado = false;

        try {
          const saneada = await sanearImagen(imagen, mimeType);

          try {
            const guia = await obtenerGuiaValidada({
              imagen: saneada.buffer,
              mimeType: saneada.mimeType,
              gradoEscolar,
            });

            if (guia.fueraDeAlcance) {
              try {
                // Hasta el tope diario no gasta cupo (la reserva se libera abajo).
                await suscripcionService.registrarFueraDeAlcance(reserva);
              } catch (error) {
                // Pasado el tope, cuenta como análisis normal (anti-abuso).
                if (error?.code === 'LIMITE_FUERA_DE_ALCANCE') cobrado = true;
                throw error;
              }
              return { fueraDeAlcance: true, guia };
            }

            const consulta = await consultaRepository.crear({
              padreId: padre._id,
              gradoEscolar: gradoEscolar ?? '',
              mensaje: guia.mensaje,
              materia: guia.materia,
              tema: guia.tema,
              gradoEstimado: guia.gradoEstimado,
              paraElPapa: guia.paraElPapa,
              ejemploParecido: guia.ejemploParecido,
              ejercicios: guia.ejercicios,
              paraElNino: guia.paraElNino,
              estado: 'COMPLETADA',
              modeloIA: proveedorIA.modelo,
              duracionMs: Date.now() - inicio,
            });

            cobrado = true;
            return { fueraDeAlcance: false, consulta };
          } finally {
            saneada.buffer.fill(0);
          }
        } finally {
          if (!cobrado) await liberarSinOcultarError(reserva);
        }
      } finally {
        imagen.fill(0);
      }
    },
  };
}
