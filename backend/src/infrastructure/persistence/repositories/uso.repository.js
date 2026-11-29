import { UsoDiarioModel } from '../mongoose/models/uso_diario.model.js';

const ERROR_DUPLICADO = 11000;

export function crearUsoRepository() {
  async function incrementarSiHayCupo({ padreId, dia, limite, upsert }) {
    return UsoDiarioModel.findOneAndUpdate(
      { padreId, dia, contador: { $lt: limite } },
      { $inc: { contador: 1 } },
      { new: true, upsert, setDefaultsOnInsert: true },
    );
  }

  return {
    /**
     * Reserva atómica: incrementa el contador del día solo si sigue por
     * debajo del límite. Dos peticiones simultáneas nunca superan el límite.
     *
     * Si el documento del día ya llegó al límite, el upsert intenta insertar
     * otro y choca con el índice único; en ese caso (o en una carrera al crear
     * el primer documento del día) se reintenta una vez sin upsert.
     */
    async reservar({ padreId, dia, limite }) {
      let documento;
      try {
        documento = await incrementarSiHayCupo({ padreId, dia, limite, upsert: true });
      } catch (error) {
        if (error?.code !== ERROR_DUPLICADO) throw error;
        documento = await incrementarSiHayCupo({ padreId, dia, limite, upsert: false });
      }

      if (documento) {
        return { permitido: true, contador: documento.contador };
      }

      const actual = await UsoDiarioModel.findOne({ padreId, dia });
      return { permitido: false, contador: actual?.contador ?? limite };
    },

    async liberar({ padreId, dia }) {
      await UsoDiarioModel.updateOne(
        { padreId, dia, contador: { $gt: 0 } },
        { $inc: { contador: -1 } },
      );
    },

    /**
     * Cuenta una foto fuera de alcance solo si sigue por debajo del tope.
     * El documento del día ya existe porque antes se reservó el análisis.
     */
    async registrarFueraDeAlcance({ padreId, dia, limite }) {
      const documento = await UsoDiarioModel.findOneAndUpdate(
        {
          padreId,
          dia,
          $or: [
            { fueraDeAlcance: { $lt: limite } },
            { fueraDeAlcance: { $exists: false } },
          ],
        },
        { $inc: { fueraDeAlcance: 1 } },
        { new: true },
      );
      if (documento) return { permitido: true, contador: documento.fueraDeAlcance };

      const actual = await UsoDiarioModel.findOne({ padreId, dia });
      return { permitido: false, contador: actual?.fueraDeAlcance ?? limite };
    },

    obtener({ padreId, dia }) {
      return UsoDiarioModel.findOne({ padreId, dia });
    },
  };
}
