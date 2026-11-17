import { AppError } from '../../../domain/errors.js';
import { PadreModel } from '../mongoose/models/padre.model.js';

const OBJECT_ID = /^[a-f0-9]{24}$/i;
const ERROR_DUPLICADO = 11000;

export function crearPadreRepository() {
  return {
    async crear(datos) {
      try {
        return await PadreModel.create(datos);
      } catch (error) {
        if (error?.code === ERROR_DUPLICADO) {
          throw new AppError(
            'Ya existe una cuenta con ese correo. Inicia sesión o usa otro correo.',
            { status: 409, code: 'CORREO_DUPLICADO' },
          );
        }
        throw error;
      }
    },

    async buscarPorId(padreId) {
      if (!OBJECT_ID.test(String(padreId))) return null;
      return PadreModel.findById(padreId);
    },

    buscarPorCorreo(correo) {
      return PadreModel.findOne({ correo: correo.trim().toLowerCase() });
    },

    buscarPorCorreoConPassword(correo) {
      return PadreModel.findOne({
        correo: correo.trim().toLowerCase(),
      }).select('+passwordHash');
    },

    buscarPorRevenueCatAppUserId(appUserId) {
      return PadreModel.findOne({ revenueCatAppUserId: appUserId });
    },

    actualizarPlan(padreId, plan) {
      return PadreModel.findByIdAndUpdate(
        padreId,
        { $set: { plan } },
        { new: true },
      );
    },

    vincularRevenueCat(padreId, appUserId) {
      return PadreModel.findByIdAndUpdate(
        padreId,
        { $set: { revenueCatAppUserId: appUserId } },
        { new: true },
      );
    },

    eliminarPorId(padreId) {
      return PadreModel.findByIdAndDelete(padreId);
    },
  };
}
