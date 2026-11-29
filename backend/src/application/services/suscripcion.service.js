import {
  ESTADO_SUSCRIPCION,
  LIMITE_FUERA_DE_ALCANCE_PREDETERMINADO,
  PLAN_PREMIUM,
  diaActual,
  limiteDiarioDelPlan,
  planEfectivo,
  reiniciaEn,
} from '../../domain/suscripcion.js';
import {
  LimiteDiarioError,
  LimiteFueraDeAlcanceError,
  PremiumRequeridoError,
} from '../../domain/errors.js';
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
  limiteFueraDeAlcance = LIMITE_FUERA_DE_ALCANCE_PREDETERMINADO,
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
      fueraDeAlcanceHoy: uso?.fueraDeAlcance ?? 0,
      limiteFueraDeAlcance,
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

    /**
     * Registra una foto fuera de alcance. Hasta el tope diario no gasta cupo
     * (la reserva se libera después). Al pasarlo lanza LIMITE_FUERA_DE_ALCANCE
     * (429) y la reserva NO se libera: cuenta como un análisis normal, así el
     * costo de IA queda acotado por el límite del plan.
     */
    async registrarFueraDeAlcance(reserva) {
      const registro = await usoRepository.registrarFueraDeAlcance({
        padreId: reserva.padreId,
        dia: reserva.dia,
        limite: limiteFueraDeAlcance,
      });
      if (!registro.permitido) {
        throw new LimiteFueraDeAlcanceError({
          fueraDeAlcanceHoy: registro.contador,
          limite: limiteFueraDeAlcance,
          reiniciaEn: reiniciaEn(reloj()).toISOString(),
        });
      }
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
