import { z } from 'zod';

// Mensajes de validación por defecto en español.
z.config(z.locales.es());

export const PASSWORD_MINIMO = 8;

/** Grados de primaria que atiende EduGuía (1° a 6°). */
export const GRADOS_PRIMARIA = Object.freeze(['1', '2', '3', '4', '5', '6']);

const texto = (min, max, mensaje) => z
  .string({ error: mensaje })
  .trim()
  .min(min, { error: mensaje })
  .max(max, { error: mensaje });

const correo = z
  .string({ error: 'Escribe tu correo electrónico.' })
  .trim()
  .toLowerCase()
  .max(254, { error: 'El correo es demasiado largo.' })
  .pipe(z.email({ error: 'Escribe un correo electrónico válido.' }));

/** Registro: solo datos del papá o tutor. No se piden datos del niño. */
export const registroSchema = z.strictObject(
  {
    nombre: texto(2, 120, 'Escribe tu nombre (de 2 a 120 caracteres).'),
    correo,
    password: z
      .string({ error: 'Escribe una contraseña.' })
      .min(PASSWORD_MINIMO, {
        error: `La contraseña debe tener al menos ${PASSWORD_MINIMO} caracteres.`,
      })
      .max(128, { error: 'La contraseña es demasiado larga.' }),
  },
  { error: 'Solo necesitamos tu nombre, correo y contraseña.' },
);

export const loginSchema = z.strictObject({
  correo,
  password: z
    .string({ error: 'Escribe tu contraseña.' })
    .min(1, { error: 'Escribe tu contraseña.' })
    .max(128),
});

/**
 * Campos de texto que acompañan a la foto (multipart). Solo se acepta el
 * grado escolar opcional; un valor vacío equivale a "no lo sé".
 */
export const analizarTareaSchema = z.strictObject(
  {
    gradoEscolar: z.preprocess(
      (valor) => {
        if (typeof valor !== 'string') return valor;
        const limpio = valor.trim().replace(/[°º]/g, '');
        return limpio === '' ? undefined : limpio;
      },
      z
        .enum(GRADOS_PRIMARIA, {
          error: 'El grado debe ser de 1° a 6° de primaria.',
        })
        .optional(),
    ),
  },
  { error: 'Solo se acepta la foto y, si quieres, el grado de la tarea.' },
);
