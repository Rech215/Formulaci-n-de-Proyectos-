const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const COLUMNAS = `
  id,
  padre_id,
  plan,
  estado,
  proveedor,
  revenuecat_app_user_id,
  entitlement_id,
  fecha_inicio,
  fecha_renovacion,
  actualizado_en
`;

function mapearSuscripcion(fila) {
  if (!fila) return null;
  return {
    _id: String(fila.id),
    padreId: String(fila.padre_id),
    plan: fila.plan ?? 'GRATUITO',
    estado: fila.estado ?? 'ACTIVA',
    proveedor: fila.proveedor ?? 'NONE',
    revenueCatAppUserId: fila.revenuecat_app_user_id ?? null,
    entitlementId: fila.entitlement_id ?? '',
    fechaInicio: fila.fecha_inicio ? new Date(fila.fecha_inicio) : new Date(),
    fechaRenovacion: fila.fecha_renovacion ? new Date(fila.fecha_renovacion) : null,
    actualizadoEn: fila.actualizado_en ? new Date(fila.actualizado_en) : new Date(),
  };
}

export function crearSuscripcionRepository(pool) {
  return {
    async obtenerOCrear(padreId) {
      const id = String(padreId);
      await pool.query(
        `INSERT INTO suscripciones (padre_id, plan, estado, proveedor, entitlement_id, fecha_inicio, actualizado_en)
         VALUES ($1, 'GRATUITO', 'ACTIVA', 'NONE', '', NOW(), NOW())
         ON CONFLICT (padre_id) DO NOTHING`,
        [id],
      );
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS} FROM suscripciones WHERE padre_id = $1`,
        [id],
      );
      return mapearSuscripcion(rows[0]);
    },

    async obtenerPorPadre(padreId) {
      if (!UUID_REGEX.test(String(padreId))) return null;
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS} FROM suscripciones WHERE padre_id = $1`,
        [String(padreId)],
      );
      return mapearSuscripcion(rows[0]);
    },

    async buscarPorRevenueCatAppUserId(appUserId) {
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS} FROM suscripciones WHERE revenuecat_app_user_id = $1`,
        [appUserId],
      );
      return mapearSuscripcion(rows[0]);
    },

    async actualizarPorPadre(padreId, cambios = {}) {
      const actual = await this.obtenerOCrear(padreId);
      const plan = cambios.plan ?? actual?.plan ?? 'GRATUITO';
      const estado = cambios.estado ?? actual?.estado ?? 'ACTIVA';
      const proveedor = cambios.proveedor ?? actual?.proveedor ?? 'NONE';
      const revenueCatAppUserId = 'revenueCatAppUserId' in cambios
        ? cambios.revenueCatAppUserId
        : (actual?.revenueCatAppUserId ?? null);
      const entitlementId = cambios.entitlementId ?? actual?.entitlementId ?? '';
      const fechaRenovacion = 'fechaRenovacion' in cambios
        ? cambios.fechaRenovacion
        : (actual?.fechaRenovacion ?? null);

      const { rows } = await pool.query(
        `UPDATE suscripciones
         SET plan = $2,
             estado = $3,
             proveedor = $4,
             revenuecat_app_user_id = $5,
             entitlement_id = $6,
             fecha_renovacion = $7,
             actualizado_en = NOW()
         WHERE padre_id = $1
         RETURNING ${COLUMNAS}`,
        [
          String(padreId),
          plan,
          estado,
          proveedor,
          revenueCatAppUserId,
          entitlementId,
          fechaRenovacion,
        ],
      );
      return mapearSuscripcion(rows[0]);
    },

    async eliminarPorPadre(padreId) {
      if (!UUID_REGEX.test(String(padreId))) return;
      await pool.query('DELETE FROM suscripciones WHERE padre_id = $1', [String(padreId)]);
    },
  };
}
