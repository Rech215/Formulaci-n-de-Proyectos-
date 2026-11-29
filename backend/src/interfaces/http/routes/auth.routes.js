import express from 'express';

import { loginSchema, registroSchema } from '../../../application/validators.js';
import { crearAuthController } from '../controllers/auth.controller.js';
import { asyncHandler } from '../middlewares/asyncHandler.js';
import { validar } from '../middlewares/validar.js';

export function crearAuthRoutes({
  authService,
  suscripcionService,
  autenticacion,
  limits,
}) {
  const router = express.Router();
  const controller = crearAuthController({ authService, suscripcionService });

  router.post(
    '/registro',
    limits.auth,
    validar(registroSchema),
    asyncHandler(controller.registrar),
  );

  router.post(
    '/login',
    limits.auth,
    validar(loginSchema),
    asyncHandler(controller.iniciarSesion),
  );

  router.get('/perfil', autenticacion, asyncHandler(controller.perfil));

  return router;
}
