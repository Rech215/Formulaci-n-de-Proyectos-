/**
 * Repositorios en memoria con el mismo contrato que los de MongoDB.
 *
 * Se usan en las pruebas (sin base de datos real) y sirven de referencia
 * para implementar otro motor: cualquier adaptador debe comportarse igual.
 * No persisten nada al reiniciar el proceso.
 */
import { randomBytes } from 'node:crypto';

import { AppError } from '../../../domain/errors.js';

const OBJECT_ID = /^[a-f0-9]{24}$/i;

const nuevoId = () => randomBytes(12).toString('hex');
const clave = (valor) => String(valor);
const copia = (documento) => (documento ? structuredClone(documento) : null);

function sinPassword(padre) {
  if (!padre) return null;
  const { passwordHash: _omitido, ...resto } = padre;
  return copia(resto);
}

export function crearRepositoriosEnMemoria() {
  const padres = new Map();
  const suscripciones = new Map();
  const usos = new Map();
  const consultas = new Map();

  const padreRepository = {
    async crear(datos) {
      const correo = datos.correo.trim().toLowerCase();
      const duplicado = [...padres.values()].some((padre) => padre.correo === correo);
      if (duplicado) {
        throw new AppError(
          'Ya existe una cuenta con ese correo. Inicia sesión o usa otro correo.',
          { status: 409, code: 'CORREO_DUPLICADO' },
        );
      }
      const padre = {
        _id: nuevoId(),
        plan: 'GRATUITO',
        revenueCatAppUserId: null,
        fechaRegistro: new Date(),
        ...datos,
        correo,
      };
      padres.set(padre._id, padre);
      return sinPassword(padre);
    },

    async buscarPorId(padreId) {
      return sinPassword(padres.get(clave(padreId)));
    },

    async buscarPorCorreo(correo) {
      const normalizado = correo.trim().toLowerCase();
      return sinPassword([...padres.values()].find((padre) => padre.correo === normalizado));
    },

    async buscarPorCorreoConPassword(correo) {
      const normalizado = correo.trim().toLowerCase();
      return copia([...padres.values()].find((padre) => padre.correo === normalizado));
    },

    async buscarPorRevenueCatAppUserId(appUserId) {
      return sinPassword(
        [...padres.values()].find((padre) => padre.revenueCatAppUserId === appUserId),
      );
    },

    async actualizarPlan(padreId, plan) {
      const padre = padres.get(clave(padreId));
      if (padre) padre.plan = plan;
      return sinPassword(padre);
    },

    async vincularRevenueCat(padreId, appUserId) {
      const padre = padres.get(clave(padreId));
      if (padre) padre.revenueCatAppUserId = appUserId;
      return sinPassword(padre);
    },

    async eliminarPorId(padreId) {
      padres.delete(clave(padreId));
    },
  };

  const suscripcionRepository = {
    async obtenerOCrear(padreId) {
      const id = clave(padreId);
      if (!suscripciones.has(id)) {
        suscripciones.set(id, {
          _id: nuevoId(),
          padreId: id,
          plan: 'GRATUITO',
          estado: 'ACTIVA',
          proveedor: 'NONE',
          revenueCatAppUserId: null,
          entitlementId: '',
          fechaInicio: new Date(),
          fechaRenovacion: null,
          actualizadoEn: new Date(),
        });
      }
      return copia(suscripciones.get(id));
    },

    async obtenerPorPadre(padreId) {
      return copia(suscripciones.get(clave(padreId)));
    },

    async buscarPorRevenueCatAppUserId(appUserId) {
      return copia(
        [...suscripciones.values()].find((s) => s.revenueCatAppUserId === appUserId),
      );
    },

    async actualizarPorPadre(padreId, cambios) {
      const actual = await this.obtenerOCrear(padreId);
      const actualizada = { ...actual, ...cambios, actualizadoEn: new Date() };
      suscripciones.set(clave(padreId), actualizada);
      return copia(actualizada);
    },

    async eliminarPorPadre(padreId) {
      suscripciones.delete(clave(padreId));
    },
  };

  const usoDe = (padreId, dia) => {
    const id = `${clave(padreId)}|${dia}`;
    if (!usos.has(id)) {
      usos.set(id, { padreId: clave(padreId), dia, contador: 0, fueraDeAlcance: 0 });
    }
    return usos.get(id);
  };

  const usoRepository = {
    async reservar({ padreId, dia, limite }) {
      const uso = usoDe(padreId, dia);
      if (uso.contador >= limite) return { permitido: false, contador: uso.contador };
      uso.contador += 1;
      return { permitido: true, contador: uso.contador };
    },

    async liberar({ padreId, dia }) {
      const uso = usoDe(padreId, dia);
      if (uso.contador > 0) uso.contador -= 1;
    },

    async registrarFueraDeAlcance({ padreId, dia, limite }) {
      const uso = usoDe(padreId, dia);
      if (uso.fueraDeAlcance >= limite) {
        return { permitido: false, contador: uso.fueraDeAlcance };
      }
      uso.fueraDeAlcance += 1;
      return { permitido: true, contador: uso.fueraDeAlcance };
    },

    async obtener({ padreId, dia }) {
      const uso = usos.get(`${clave(padreId)}|${dia}`);
      return uso ? { ...uso } : null;
    },
  };

  const consultaRepository = {
    async crear(datos) {
      const consulta = {
        _id: nuevoId(),
        creadoEn: new Date(),
        ...structuredClone(datos),
        padreId: clave(datos.padreId),
      };
      consultas.set(consulta._id, consulta);
      return copia(consulta);
    },

    async listarPorPadre(padreId, { limite = 50, salto = 0 } = {}) {
      return [...consultas.values()]
        .filter((consulta) => consulta.padreId === clave(padreId))
        .sort((a, b) => b.creadoEn - a.creadoEn)
        .slice(salto, salto + Math.min(limite, 100))
        .map(copia);
    },

    async buscarPorIdYPadre(consultaId, padreId) {
      if (!OBJECT_ID.test(String(consultaId))) return null;
      const consulta = consultas.get(clave(consultaId));
      return consulta && consulta.padreId === clave(padreId) ? copia(consulta) : null;
    },

    async contarPorPadre(padreId) {
      return [...consultas.values()]
        .filter((consulta) => consulta.padreId === clave(padreId)).length;
    },

    async eliminarPorIdYPadre(consultaId, padreId) {
      const consulta = consultas.get(clave(consultaId));
      if (!consulta || consulta.padreId !== clave(padreId)) return 0;
      consultas.delete(clave(consultaId));
      return 1;
    },

    async eliminarPorPadre(padreId) {
      let eliminadas = 0;
      for (const [id, consulta] of consultas) {
        if (consulta.padreId === clave(padreId)) {
          consultas.delete(id);
          eliminadas += 1;
        }
      }
      return eliminadas;
    },
  };

  return {
    padreRepository,
    suscripcionRepository,
    usoRepository,
    consultaRepository,
  };
}
