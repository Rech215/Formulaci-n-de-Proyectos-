/**
 * Errores de negocio. Todos se responden con el formato uniforme
 * { error: { code, message, details } } y un mensaje entendible para un papá.
 */
export class AppError extends Error {
  constructor(message, { status = 400, code = 'SOLICITUD_INVALIDA', details } = {}) {
    super(message);
    this.name = 'AppError';
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

export class NoAutorizadoError extends AppError {
  constructor(message = 'Tu sesión no es válida. Vuelve a iniciar sesión.') {
    super(message, { status: 401, code: 'NO_AUTORIZADO' });
  }
}

export class NoEncontradoError extends AppError {
  constructor(message = 'No encontramos lo que buscas.') {
    super(message, { status: 404, code: 'NO_ENCONTRADO' });
  }
}

/** Se alcanzó el número de análisis permitidos hoy para el plan. */
export class LimiteDiarioError extends AppError {
  constructor({ plan, usadosHoy, limite, reiniciaEn }) {
    const message = plan === 'PREMIUM'
      ? `Ya usaste tus ${limite} análisis de hoy. Tu cupo se renueva mañana.`
      : `Ya usaste tus ${limite} análisis gratis de hoy. Vuelve mañana o `
        + 'pásate a Premium para tener 10 al día y sin anuncios.';
    super(message, {
      status: 429,
      code: 'LIMITE_DIARIO',
      details: { usadosHoy, limite, reiniciaEn },
    });
  }
}

/** La función solicitada es exclusiva del plan Premium. */
export class PremiumRequeridoError extends AppError {
  constructor(message = 'El historial de guías es parte del plan Premium.') {
    super(message, { status: 403, code: 'PREMIUM_REQUERIDO' });
  }
}
