import { AppError } from '../../../domain/errors.js';

/**
 * Valida y normaliza una parte de la petición con un esquema Zod.
 * El mensaje principal es el del primer problema encontrado, para que la app
 * pueda mostrarlo tal cual al papá.
 *
 * @param {import('zod').ZodType} schema
 * @param {'body'|'query'|'params'} origen
 */
export function validar(schema, origen = 'body') {
  return function validarSolicitud(req, _res, next) {
    const resultado = schema.safeParse(req[origen] ?? {});

    if (!resultado.success) {
      const details = resultado.error.issues.map((issue) => ({
        campo: issue.path.join('.'),
        mensaje: issue.message,
      }));
      return next(
        new AppError(details[0]?.mensaje ?? 'Revisa los datos que escribiste.', {
          status: 422,
          code: 'DATOS_INVALIDOS',
          details,
        }),
      );
    }

    if (origen === 'body') {
      req.body = resultado.data;
    } else {
      // En Express 5 `req.query` es de solo lectura; se guarda aparte.
      req.validado = { ...(req.validado ?? {}), [origen]: resultado.data };
    }
    return next();
  };
}
