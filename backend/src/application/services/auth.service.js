import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';

import { AppError, NoAutorizadoError } from '../../domain/errors.js';

const COSTO_BCRYPT = 12;

/**
 * Registro e inicio de sesión del papá o tutor. La cuenta guarda solo su
 * nombre, correo y contraseña cifrada; nunca datos del niño.
 */
export function crearAuthService({
  padreRepository,
  suscripcionRepository,
  jwtSecret,
  jwtExpiresIn,
  costoBcrypt = COSTO_BCRYPT,
}) {
  function firmarToken(padre) {
    return jwt.sign(
      { sub: padre._id.toString() },
      jwtSecret,
      { expiresIn: jwtExpiresIn },
    );
  }

  return {
    async registrar({ nombre, correo, password }) {
      const existente = await padreRepository.buscarPorCorreo(correo);
      if (existente) {
        throw new AppError(
          'Ya existe una cuenta con ese correo. Inicia sesión o usa otro correo.',
          { status: 409, code: 'CORREO_DUPLICADO' },
        );
      }

      const passwordHash = await bcrypt.hash(password, costoBcrypt);
      const padre = await padreRepository.crear({
        nombre,
        correo,
        passwordHash,
        plan: 'GRATUITO',
        revenueCatAppUserId: null,
      });

      try {
        await suscripcionRepository.obtenerOCrear(padre._id);
      } catch (error) {
        await Promise.allSettled([
          suscripcionRepository.eliminarPorPadre?.(padre._id),
          padreRepository.eliminarPorId?.(padre._id),
        ]);
        throw error;
      }

      return { token: firmarToken(padre), padre };
    },

    async iniciarSesion({ correo, password }) {
      const padre = await padreRepository.buscarPorCorreoConPassword(correo);
      const coincide = padre
        ? await bcrypt.compare(password, padre.passwordHash)
        : false;

      if (!coincide) {
        throw new NoAutorizadoError('El correo o la contraseña no son correctos.');
      }

      return { token: firmarToken(padre), padre };
    },

    verificarToken(token) {
      try {
        return jwt.verify(token, jwtSecret);
      } catch {
        throw new NoAutorizadoError('Tu sesión expiró. Vuelve a iniciar sesión.');
      }
    },
  };
}
