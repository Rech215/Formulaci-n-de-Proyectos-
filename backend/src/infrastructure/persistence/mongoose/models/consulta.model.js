import mongoose from 'mongoose';

const { Schema, model } = mongoose;

const texto = (maxlength) => ({ type: String, trim: true, maxlength, default: '' });

const EjercicioSchema = new Schema(
  {
    queSePide: texto(600),
    pistas: { type: [String], default: [] },
    preguntasGuia: { type: [String], default: [] },
  },
  { _id: false },
);

/**
 * Guía pedagógica guardada (historial Premium).
 *
 * PRIVACIDAD: aquí NO se guarda la fotografía, ni el buffer, ni una URL de
 * imagen, ni datos del niño (nombre, edad). Solo el resultado pedagógico, el
 * grado que el papá eligió (opcional) y metadatos mínimos.
 *
 * Las consultas anteriores a este formato pueden traer `temaDetectado`,
 * `metodoSEP` y `preguntasGuia`; el serializador las adapta.
 */
const ConsultaSchema = new Schema(
  {
    padreId: {
      type: Schema.Types.ObjectId,
      ref: 'Padre',
      required: true,
      index: true,
    },
    gradoEscolar: {
      type: String,
      enum: ['', '1', '2', '3', '4', '5', '6'],
      default: '',
    },
    mensaje: texto(700),
    materia: { type: String, required: true, trim: true, maxlength: 80 },
    tema: texto(200),
    gradoEstimado: texto(60),
    paraElPapa: {
      queEstaAprendiendo: texto(1500),
      comoLoEnsenaLaEscuela: texto(1800),
      erroresComunes: { type: [String], default: [] },
    },
    ejemploParecido: {
      planteamiento: texto(1000),
      pasos: { type: [String], default: [] },
    },
    ejercicios: { type: [EjercicioSchema], default: [] },
    paraElNino: texto(700),
    estado: {
      type: String,
      enum: ['COMPLETADA', 'ERROR'],
      default: 'COMPLETADA',
    },
    modeloIA: { type: String, default: '' },
    duracionMs: { type: Number, min: 0, default: 0 },
    creadoEn: { type: Date, default: Date.now },
  },
  { versionKey: false, strict: true },
);

ConsultaSchema.index({ padreId: 1, creadoEn: -1 });

export const ConsultaModel = model('Consulta', ConsultaSchema);
