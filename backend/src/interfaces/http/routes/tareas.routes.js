import express from 'express';

import { analizarTareaSchema } from '../../../application/validators.js';
import { asyncHandler } from '../middlewares/asyncHandler.js';
import { crearUploadImagen } from '../middlewares/upload.js';
import { validar } from '../middlewares/validar.js';

export function crearTareasRoutes({
  controller,
  requierePremium,
  limits,
  maxImageMb,
}) {
  const router = express.Router();
  const upload = crearUploadImagen({ maxImageMb });

  router.post(
    '/analizar',
    limits.analisis,
    upload.single('imagen'),
    validar(analizarTareaSchema),
    asyncHandler(controller.analizar),
  );

  // Historial de guías: exclusivo de Premium.
  router.get('/', requierePremium, asyncHandler(controller.listar));
  router.get('/:tareaId', requierePremium, asyncHandler(controller.obtener));

  // Borrar guías: siempre permitido al dueño, tenga o no Premium (son sus datos).
  router.delete('/', asyncHandler(controller.eliminarTodas));
  router.delete('/:tareaId', asyncHandler(controller.eliminar));

  return router;
}
