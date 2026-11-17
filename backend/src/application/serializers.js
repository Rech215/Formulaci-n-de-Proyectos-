function idDe(documento) {
  return documento?._id?.toString() ?? documento?.id?.toString() ?? '';
}

function isoOFechaNula(fecha) {
  return fecha ? new Date(fecha).toISOString() : null;
}

/**
 * Perfil del papá o tutor (`Padre.fromJson` en Flutter).
 * No incluye passwordHash ni datos de menores.
 */
export function serializarPadre(padre, plan) {
  return {
    id: idDe(padre),
    nombre: padre.nombre,
    correo: padre.correo,
    planActual: plan ?? padre.plan ?? 'GRATUITO',
    fechaRegistro: isoOFechaNula(padre.fechaRegistro),
  };
}

/** Estado del cupo diario de análisis. */
export function serializarCuota(cuota) {
  return {
    plan: cuota.plan,
    usadosHoy: cuota.usadosHoy,
    limiteDiario: cuota.limiteDiario,
    restantes: cuota.restantes,
    reiniciaEn: cuota.reiniciaEn,
  };
}

/** `Suscripcion.fromJson` en Flutter. */
export function serializarSuscripcion(suscripcion, cuota, padreId) {
  return {
    id: idDe(suscripcion),
    padreId: padreId?.toString() ?? '',
    tipoPlan: cuota.plan,
    estado: suscripcion?.estado ?? 'ACTIVA',
    esPremium: cuota.plan === 'PREMIUM',
    usadosHoy: cuota.usadosHoy,
    limiteDiario: cuota.limiteDiario,
    restantes: cuota.restantes,
    reiniciaEn: cuota.reiniciaEn,
    fechaInicio: isoOFechaNula(suscripcion?.fechaInicio ?? new Date()),
    fechaRenovacion: isoOFechaNula(suscripcion?.fechaRenovacion),
  };
}

/** `ResumenUso.fromJson` en Flutter (pantalla de inicio). */
export function serializarResumen({ padre, cuota, totalGuias }) {
  return {
    nombrePadre: padre?.nombre ?? '',
    ...serializarCuota(cuota),
    esPremium: cuota.plan === 'PREMIUM',
    totalGuias,
  };
}

/**
 * Guía pedagógica guardada (`Tarea.fromJson` en Flutter).
 * La foto nunca existe en el servidor, por eso no hay campo de imagen.
 */
export function serializarConsulta(consulta) {
  return {
    id: idDe(consulta),
    estado: consulta.estado ?? 'COMPLETADA',
    gradoEscolar: consulta.gradoEscolar || null,
    materia: consulta.materia ?? '',
    temaDetectado: consulta.temaDetectado ?? '',
    metodoSEP: consulta.metodoSEP ?? '',
    preguntasGuia: consulta.preguntasGuia ?? [],
    fechaCreacion: isoOFechaNula(consulta.creadoEn ?? new Date()),
  };
}
