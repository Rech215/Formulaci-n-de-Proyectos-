import { AppError } from '../../../domain/errors.js';

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ERROR_DUPLICADO_PG = '23505';

const COLUMNAS_PUBLICAS = `
  id,
  nombre,
  correo,
  plan,
  revenuecat_app_user_id,
  fecha_registro
`;

function mapearPadre(fila, incluirPassword = false) {
  if (!fila) return null;
  const padre = {
    _id: String(fila.id),
    nombre: fila.nombre,
    correo: fila.correo,
    plan: fila.plan ?? 'GRATUITO',
    revenueCatAppUserId: fila.revenuecat_app_user_id ?? null,
    fechaRegistro: fila.fecha_registro ? new Date(fila.fecha_registro) : new Date(),
  };
  if (incluirPassword && 'password_hash' in fila) {
    padre.passwordHash = fila.password_hash;
  }
  return padre;
}

export function crearPadreRepository(pool) {
  return {
    async crear(datos) {
      const correo = datos.correo.trim().toLowerCase();
      try {
        const { rows } = await pool.query(
          `INSERT INTO padres (nombre, correo, password_hash, plan, revenuecat_app_user_id)
           VALUES ($1, $2, $3, $4, $5)
           RETURNING ${COLUMNAS_PUBLICAS}`,
          [
            datos.nombre.trim(),
            correo,
            datos.passwordHash,
            datos.plan ?? 'GRATUITO',
            datos.revenueCatAppUserId ?? null,
          ],
        );
        return mapearPadre(rows[0]);
      } catch (error) {
        if (error?.code === ERROR_DUPLICADO_PG) {
          throw new AppError(
            'Ya existe una cuenta con ese correo. Inicia sesión o usa otro correo.',
            { status: 409, code: 'CORREO_DUPLICADO' },
          );
        }
        throw error;
      }
    },

    async buscarPorId(padreId) {
      if (!UUID_REGEX.test(String(padreId))) return null;
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS_PUBLICAS} FROM padres WHERE id = $1`,
        [String(padreId)],
      );
      return mapearPadre(rows[0]);
    },

    async buscarPorCorreo(correo) {
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS_PUBLICAS} FROM padres WHERE correo = $1`,
        [correo.trim().toLowerCase()],
      );
      return mapearPadre(rows[0]);
    },

    async buscarPorCorreoConPassword(correo) {
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS_PUBLICAS}, password_hash FROM padres WHERE correo = $1`,
        [correo.trim().toLowerCase()],
      );
      return mapearPadre(rows[0], true);
    },

    async buscarPorRevenueCatAppUserId(appUserId) {
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS_PUBLICAS} FROM padres WHERE revenuecat_app_user_id = $1`,
        [appUserId],
      );
      return mapearPadre(rows[0]);
    },

    async actualizarPlan(padreId, plan) {
      if (!UUID_REGEX.test(String(padreId))) return null;
      const { rows } = await pool.query(
        `UPDATE padres
         SET plan = $2
         WHERE id = $1
         RETURNING ${COLUMNAS_PUBLICAS}`,
        [String(padreId), plan],
      );
      return mapearPadre(rows[0]);
    },

    async vincularRevenueCat(padreId, appUserId) {
      if (!UUID_REGEX.test(String(padreId))) return null;
      const { rows } = await pool.query(
        `UPDATE padres
         SET revenuecat_app_user_id = $2
         WHERE id = $1
         RETURNING ${COLUMNAS_PUBLICAS}`,
        [String(padreId), appUserId],
      );
      return mapearPadre(rows[0]);
    },

    async eliminarPorId(padreId) {
      if (!UUID_REGEX.test(String(padreId))) return null;
      const { rows } = await pool.query(
        `DELETE FROM padres WHERE id = $1 RETURNING ${COLUMNAS_PUBLICAS}`,
        [String(padreId)],
      );
      return mapearPadre(rows[0]);
    },
  };
}
