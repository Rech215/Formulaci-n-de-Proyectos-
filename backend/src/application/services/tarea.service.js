import { AppError } from '../../domain/errors.js';

/**
 * Orquesta el análisis de una tarea escolar.
 *
 *  1. Reserva atómica del análisis del día (2 gratuito / 10 Premium).
 *  2. Saneamiento de la imagen en memoria (sin EXIF, sin disco).
 *  3. Llamada al proveedor de IA con el prompt de sistema.
 *  4. Validación del contrato JSON y detección de fugas de respuesta.
 *  5. Persistencia únicamente del resultado pedagógico.
 *
 * Si algo falla antes de guardar, la reserva se libera para no cobrar un
 * análisis que no produjo guía. Los buffers se sobrescriben con ceros.
 */
export function crearTareaService({
  suscripcionService,
  consultaRepository,
  proveedorIA,
  construirSystemPrompt,
  construirPromptUsuario,
  parsearResultadoIA,
  sanearImagen,
}) {
  return {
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
        let guardado = false;

        try {
          const saneada = await sanearImagen(imagen, mimeType);

          try {
            const textoSinValidar = await proveedorIA.analizarImagen({
              imagen: saneada.buffer,
              mimeType: saneada.mimeType,
              systemPrompt: construirSystemPrompt({ gradoEscolar }),
              userPrompt: construirPromptUsuario({ gradoEscolar }),
            });

            const resultado = parsearResultadoIA(textoSinValidar);

            const consulta = await consultaRepository.crear({
              padreId: padre._id,
              gradoEscolar: gradoEscolar ?? '',
              materia: resultado.materia,
              temaDetectado: resultado.temaDetectado,
              metodoSEP: resultado.metodoSEP,
              preguntasGuia: resultado.preguntasGuia,
              estado: 'COMPLETADA',
              modeloIA: proveedorIA.modelo,
              duracionMs: Date.now() - inicio,
            });

            guardado = true;
            return consulta;
          } finally {
            saneada.buffer.fill(0);
          }
        } finally {
          if (!guardado) {
            await suscripcionService.liberarConsulta(reserva);
          }
        }
      } finally {
        imagen.fill(0);
      }
    },
  };
}
