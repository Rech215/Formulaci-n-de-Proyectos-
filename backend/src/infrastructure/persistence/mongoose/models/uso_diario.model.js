import mongoose from 'mongoose';

const { Schema, model } = mongoose;

/**
 * Contador atómico de análisis por padre y día (YYYY-MM-DD, hora de la
 * Ciudad de México). Sustituye al antiguo contador mensual.
 */
const UsoDiarioSchema = new Schema(
  {
    padreId: {
      type: Schema.Types.ObjectId,
      ref: 'Padre',
      required: true,
    },
    dia: {
      type: String,
      required: true,
      match: /^\d{4}-\d{2}-\d{2}$/,
    },
    contador: {
      type: Number,
      required: true,
      min: 0,
      default: 0,
    },
    // Fotos fuera de alcance del día (no gastan cupo hasta llegar al tope).
    fueraDeAlcance: {
      type: Number,
      min: 0,
      default: 0,
    },
  },
  { versionKey: false },
);

UsoDiarioSchema.index({ padreId: 1, dia: 1 }, { unique: true });

export const UsoDiarioModel = model('UsoDiario', UsoDiarioSchema);
