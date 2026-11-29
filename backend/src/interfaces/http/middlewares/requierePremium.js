import { asyncHandler } from './asyncHandler.js';

/**
 * Responde 403 PREMIUM_REQUERIDO si el papá autenticado no tiene un plan
 * Premium vigente. Debe montarse después del middleware de autenticación.
 */
export function crearRequierePremium({ suscripcionService }) {
  return asyncHandler(async (req, _res, next) => {
    await suscripcionService.exigirPremium(req.padre._id);
    next();
  });
}
