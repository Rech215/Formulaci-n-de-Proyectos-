import express from 'express';

import { crearTareasController } from '../controllers/tareas.controller.js';
import { asyncHandler } from '../middlewares/asyncHandler.js';
import { crearAutenticacion } from '../middlewares/autenticacion.js';
import { crearRequierePremium } from '../middlewares/requierePremium.js';
import { crearAuthRoutes } from './auth.routes.js';
import {
  crearRevenueCatWebhookRoutes,
  crearSuscripcionRoutes,
} from './suscripcion.routes.js';
import { crearTareasRoutes } from './tareas.routes.js';

export function crearRutas({ contenedor, limits, maxImageMb, webhookSecret }) {
  const router = express.Router();
  const autenticacion = crearAutenticacion({
    authService: contenedor.authService,
    padreRepository: contenedor.padreRepository,
  });
  const requierePremium = crearRequierePremium({
    suscripcionService: contenedor.suscripcionService,
  });

  router.use('/auth', crearAuthRoutes({
    authService: contenedor.authService,
    suscripcionService: contenedor.suscripcionService,
    autenticacion,
    limits,
  }));

  router.use('/webhooks', crearRevenueCatWebhookRoutes({
    suscripcionService: contenedor.suscripcionService,
    padreRepository: contenedor.padreRepository,
    webhookSecret,
  }));

  const tareasController = crearTareasController({
    tareaService: contenedor.tareaService,
    suscripcionService: contenedor.suscripcionService,
    consultaRepository: contenedor.consultaRepository,
  });

  router.get('/resumen', autenticacion, asyncHandler(tareasController.resumen));

  router.use('/tareas', autenticacion, crearTareasRoutes({
    controller: tareasController,
    requierePremium,
    limits,
    maxImageMb,
  }));

  router.use('/suscripcion', autenticacion, crearSuscripcionRoutes({
    suscripcionService: contenedor.suscripcionService,
    revenueCatClient: contenedor.revenueCatClient,
  }));

  return router;
}
