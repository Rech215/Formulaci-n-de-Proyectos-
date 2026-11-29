import { ConsultaModel } from '../mongoose/models/consulta.model.js';

const OBJECT_ID = /^[a-f0-9]{24}$/i;

export function crearConsultaRepository() {
  return {
    crear(datos) {
      return ConsultaModel.create(datos);
    },

    listarPorPadre(padreId, { limite = 50, salto = 0 } = {}) {
      return ConsultaModel.find({ padreId })
        .sort({ creadoEn: -1 })
        .skip(salto)
        .limit(Math.min(limite, 100));
    },

    /** Devuelve null si el id no tiene formato válido (en vez de un error 500). */
    async buscarPorIdYPadre(consultaId, padreId) {
      if (!OBJECT_ID.test(String(consultaId))) return null;
      return ConsultaModel.findOne({ _id: consultaId, padreId });
    },

    contarPorPadre(padreId) {
      return ConsultaModel.countDocuments({ padreId });
    },

    /** Borra una guía solo si pertenece al papá. Devuelve cuántas se borraron. */
    async eliminarPorIdYPadre(consultaId, padreId) {
      if (!OBJECT_ID.test(String(consultaId))) return 0;
      const { deletedCount } = await ConsultaModel.deleteOne({ _id: consultaId, padreId });
      return deletedCount ?? 0;
    },

    async eliminarPorPadre(padreId) {
      const { deletedCount } = await ConsultaModel.deleteMany({ padreId });
      return deletedCount ?? 0;
    },
  };
}
