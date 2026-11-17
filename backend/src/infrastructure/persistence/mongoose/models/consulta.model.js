import mongoose from 'mongoose';

const { Schema, model } = mongoose;

/**
 * Registro de una guía pedagógica.
 *
 * PRIVACIDAD: aquí NO se guarda la fotografía, ni el buffer, ni una URL de
 * imagen, ni datos del niño (nombre, edad). Solo el resultado pedagógico, el
 * grado que el papá eligió (opcional) y metadatos mínimos.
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
    materia: {
      type: String,
      required: true,
      trim: true,
      maxlength: 120,
    },
    temaDetectado: {
      type: String,
      required: true,
      trim: true,
      maxlength: 240,
    },
    metodoSEP: {
      type: String,
      required: true,
      trim: true,
      maxlength: 2000,
    },
    preguntasGuia: {
      type: [String],
      required: true,
    },
    estado: {
      type: String,
      enum: ['COMPLETADA', 'ERROR'],
      default: 'COMPLETADA',
    },
    modeloIA: {
      type: String,
      default: '',
    },
    duracionMs: {
      type: Number,
      min: 0,
      default: 0,
    },
    creadoEn: {
      type: Date,
      default: Date.now,
    },
  },
  { versionKey: false },
);

ConsultaSchema.index({ padreId: 1, creadoEn: -1 });

export const ConsultaModel = model('Consulta', ConsultaSchema);
