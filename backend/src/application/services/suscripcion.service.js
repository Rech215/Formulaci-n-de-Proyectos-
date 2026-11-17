import {
  ESTADO_SUSCRIPCION,
  PLAN_PREMIUM,
  diaActual,
  limiteDiarioDelPlan,
  planEfectivo,
  reiniciaEn,
} from '../../domain/suscripcion.js';
import { LimiteDiarioError, PremiumRequeridoError } from '../../domain/errors.js';
import { serializarResumen, serializarSuscripcion } from '../serializers.js';

function idDe(padre) {
  return padre?._id?.toString() ?? padre?.id ?? padre?.toString();
}

/**
 * Plan y cupo diario. El servidor es la única fuente de verdad del límite:
 * la app solo muestra lo que aquí se calcula.
 *
 * `reloj` permite fijar la hora en las pruebas.
 */
export function crearSuscripcionService({
  padreRepository,
  suscripcionRepository,
  usoRepository,
  reloj = () => new Date(),
}) {
  async function cuotaDe(padreId) {
    const ahora = reloj();
    const suscripcion = await suscripcionRepository.obtenerOCrear(padreId);
    const plan = planEfectivo(suscripcion, ahora);
    const dia = diaActual(ahora);
    const uso = await usoRepository.obtener({ padreId, dia });
    const limiteDiario = limiteDiarioDelPlan(plan);
    const usadosHoy = uso?.contador ?? 0;

    return {
      suscripcion,
      plan,
      dia,
      usadosHoy,
      limiteDiario,
      restantes: Math.max(0, limiteDiario - usadosHoy),
      reiniciaEn: reiniciaEn(ahora).toISOString(),
    };
  }

  async function obtener(padreId) {
    const cuota = await cuotaDe(padreId);
    return serializarSuscripcion(cuota.suscripcion, cuota, padreId);
  }

  return {
    cuotaDe,
    obtener,

    async planDe(padreId) {
      const suscripcion = await suscripcionRepository.obtenerOCrear(padreId);
      return planEfectivo(suscripcion, reloj());
    },

    /**
     * Reserva atómica de un análisis del día. Lanza LIMITE_DIARIO (429)
     * si ya no quedan análisis. La reserva se libera si el análisis falla
     * o si la foto queda fuera de alcance.
     */
    async reservarConsulta(padre) {
      const padreId = idDe(padre);
      const ahora = reloj();
      const suscripcion = await suscripcionRepository.obtenerOCrear(padreId);
      const plan = planEfectivo(suscripcion, ahora);
      const limite = limiteDiarioDelPlan(plan);
      const dia = diaActual(ahora);

      const reserva = await usoRepository.reservar({ padreId, dia, limite });
      if (!reserva.permitido) {
        throw new LimiteDiarioError({
          plan,
          usadosHoy: reserva.contador,
          limite,
          reiniciaEn: reiniciaEn(ahora).toISOString(),
        });
      }

      return { padreId, dia, plan, limite, contador: reserva.contador };
    },

    async liberarConsulta(reserva) {
      if (!reserva) return;
      await usoRepository.liberar({ padreId: reserva.padreId, dia: reserva.dia });
    },

    /** Lanza PREMIUM_REQUERIDO (403) si el plan vigente no es Premium. */
    async exigirPremium(padreId) {
      const suscripcion = await suscripcionRepository.obtenerOCrear(padreId);
      if (planEfectivo(suscripcion, reloj()) !== PLAN_PREMIUM) {
        throw new PremiumRequeridoError();
      }
    },

    async aplicarEstadoRevenueCat({
      padreId,
      appUserId,
      activo,
      fechaRenovacion = null,
    }) {
      const plan = activo ? 'PREMIUM' : 'GRATUITO';
      await suscripcionRepository.actualizarPorPadre(padreId, {
        plan,
        estado: activo ? ESTADO_SUSCRIPCION.ACTIVA : ESTADO_SUSCRIPCION.EXPIRADA,
        proveedor: 'REVENUECAT',
        revenueCatAppUserId: appUserId,
        entitlementId: activo ? 'premium' : '',
        fechaRenovacion: fechaRenovacion ? new Date(fechaRenovacion) : null,
      });

      await padreRepository.actualizarPlan(padreId, plan);
      await padreRepository.vincularRevenueCat(padreId, appUserId);

      return obtener(padreId);
    },

    async resumen(padre, { totalGuias }) {
      const cuota = await cuotaDe(idDe(padre));
      return serializarResumen({ padre, cuota, totalGuias });
    },
  };
}
