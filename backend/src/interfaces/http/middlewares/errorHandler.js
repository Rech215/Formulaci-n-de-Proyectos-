import multer from 'multer';

import { AppError } from '../../../domain/errors.js';

function responder(res, status, code, message, details = null) {
  return res.status(status).json({ error: { code, message, details } });
}

const MENSAJES_MULTER = Object.freeze({
  LIMIT_FILE_SIZE: [413, 'IMAGEN_DEMASIADO_GRANDE',
    'La foto pesa demasiado. Recórtala o toma una foto más ligera.'],
  LIMIT_UNEXPECTED_FILE: [422, 'IMAGEN_INVALIDA',
    'Envía una sola foto en el campo "imagen".'],
  LIMIT_FILE_COUNT: [422, 'IMAGEN_INVALIDA', 'Envía una sola foto a la vez.'],
});

/**
 * Respuesta de error uniforme para Flutter:
 * { "error": { "code": "...", "message": "...", "details": ... } }
 *
 * Los mensajes están pensados para mostrarse tal cual a un papá. Nunca se
 * registran cuerpos, imágenes, tokens ni datos personales.
 */
export function crearErrorHandler({ logger, esProduccion }) {
  return function manejarError(error, req, res, _next) {
    if (error instanceof AppError) {
      return responder(res, error.status, error.code, error.message, error.details ?? null);
    }

    if (error instanceof multer.MulterError) {
      const [status, code, message] = MENSAJES_MULTER[error.code]
        ?? [422, 'IMAGEN_INVALIDA', 'No pudimos recibir la foto. Intenta de nuevo.'];
      return responder(res, status, code, message);
    }

    if (error?.type === 'entity.parse.failed') {
      return responder(res, 400, 'SOLICITUD_INVALIDA',
        'No pudimos leer los datos enviados. Intenta de nuevo.');
    }

    if (error?.type === 'entity.too.large') {
      return responder(res, 413, 'SOLICITUD_DEMASIADO_GRANDE',
        'Los datos enviados son demasiado grandes.');
    }

    if (error?.name === 'CastError') {
      return responder(res, 404, 'NO_ENCONTRADO', 'No encontramos lo que buscas.');
    }

    if (error?.name === 'ValidationError') {
      return responder(res, 422, 'DATOS_INVALIDOS',
        'Los datos no tienen el formato esperado.');
    }

    logger.error(
      {
        error: error?.name,
        detalle: error?.message,
        ruta: req.originalUrl?.split('?')[0],
        metodo: req.method,
      },
      'Error no controlado en la API',
    );

    return responder(
      res,
      500,
      'ERROR_INTERNO',
      'Algo salió mal de nuestro lado. Intenta de nuevo en unos minutos.',
      esProduccion ? null : (error?.message ?? null),
    );
  };
}
