import multer from 'multer';

import { AppError } from '../../../domain/errors.js';
import { MIME_PERMITIDOS } from '../../../infrastructure/privacy/imagen.privacy.js';

/**
 * Almacenamiento en memoria: la imagen NUNCA se escribe en disco.
 *
 * El controlador sobrescribe el buffer con ceros en `finally`, incluso si la
 * IA falla. Solo se aceptan fotos JPEG, PNG o WEBP con el tamaño configurado.
 */
export function crearUploadImagen({ maxImageMb }) {
  return multer({
    storage: multer.memoryStorage(),
    limits: {
      fileSize: Math.ceil(maxImageMb * 1024 * 1024),
      files: 1,
      fields: 4,
    },
    fileFilter(_req, file, callback) {
      if (!MIME_PERMITIDOS.includes(file.mimetype)) {
        return callback(new AppError(
          'Ese formato de imagen no es compatible. Usa una foto JPG, PNG o WEBP.',
          { status: 415, code: 'FORMATO_IMAGEN_INVALIDO' },
        ));
      }
      return callback(null, true);
    },
  });
}
