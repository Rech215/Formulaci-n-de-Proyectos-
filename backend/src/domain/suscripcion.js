export const PLAN_GRATUITO = 'GRATUITO';
export const PLAN_PREMIUM = 'PREMIUM';

export const ESTADO_SUSCRIPCION = Object.freeze({
  ACTIVA: 'ACTIVA',
  CANCELADA: 'CANCELADA',
  EXPIRADA: 'EXPIRADA',
});

/** Análisis permitidos por día según el plan. */
export const LIMITE_DIARIO = Object.freeze({
  [PLAN_GRATUITO]: 2,
  [PLAN_PREMIUM]: 10,
});

/** Fotos fuera de alcance gratuitas por día (configurable con env). */
export const LIMITE_FUERA_DE_ALCANCE_PREDETERMINADO = 5;

/** El día de uso se corta a medianoche de la Ciudad de México. */
export const ZONA_HORARIA = 'America/Mexico_City';

export function esPlanPremium(plan) {
  return plan === PLAN_PREMIUM;
}

export function estaSuscripcionVigente(suscripcion, fecha = new Date()) {
  if (!suscripcion || suscripcion.estado !== ESTADO_SUSCRIPCION.ACTIVA) {
    return false;
  }
  if (!suscripcion.fechaRenovacion) return true;
  return new Date(suscripcion.fechaRenovacion) > fecha;
}

/**
 * Plan que realmente aplica hoy. Un Premium vencido o cancelado vuelve a ser
 * gratuito (sigue pudiendo analizar con el límite gratuito).
 */
export function planEfectivo(suscripcion, fecha = new Date()) {
  if (
    suscripcion?.plan === PLAN_PREMIUM
    && estaSuscripcionVigente(suscripcion, fecha)
  ) {
    return PLAN_PREMIUM;
  }
  return PLAN_GRATUITO;
}

export function limiteDiarioDelPlan(plan) {
  return LIMITE_DIARIO[plan] ?? LIMITE_DIARIO[PLAN_GRATUITO];
}

const formatoDia = new Intl.DateTimeFormat('en-US', {
  timeZone: ZONA_HORARIA,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
});

const formatoDesfase = new Intl.DateTimeFormat('en-US', {
  timeZone: ZONA_HORARIA,
  timeZoneName: 'longOffset',
});

function partesDelDia(fecha) {
  const partes = Object.fromEntries(
    formatoDia.formatToParts(fecha).map((parte) => [parte.type, parte.value]),
  );
  return {
    anio: Number(partes.year),
    mes: Number(partes.month),
    dia: Number(partes.day),
  };
}

/** Día de uso en formato YYYY-MM-DD según la hora de la Ciudad de México. */
export function diaActual(fecha = new Date()) {
  const { anio, mes, dia } = partesDelDia(fecha);
  return `${anio}-${String(mes).padStart(2, '0')}-${String(dia).padStart(2, '0')}`;
}

/** Desfase en minutos de la zona respecto a UTC (por ejemplo, -360). */
function desfaseMinutos(fecha) {
  const nombre = formatoDesfase
    .formatToParts(fecha)
    .find((parte) => parte.type === 'timeZoneName')?.value ?? 'GMT';
  const coincidencia = /GMT([+-])(\d{1,2}):?(\d{2})?/.exec(nombre);
  if (!coincidencia) return 0;
  const signo = coincidencia[1] === '-' ? -1 : 1;
  return signo * (Number(coincidencia[2]) * 60 + Number(coincidencia[3] ?? 0));
}

/** Instante (UTC) en que empieza el siguiente día de uso. */
export function reiniciaEn(fecha = new Date()) {
  const { anio, mes, dia } = partesDelDia(fecha);
  const medianocheIngenua = Date.UTC(anio, mes - 1, dia + 1);
  const desfase = desfaseMinutos(new Date(medianocheIngenua));
  return new Date(medianocheIngenua - desfase * 60_000);
}
