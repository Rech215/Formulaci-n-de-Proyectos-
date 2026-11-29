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
    fueraDeAlcanceHoy: cuota.fueraDeAlcanceHoy ?? 0,
    limiteFueraDeAlcance: cuota.limiteFueraDeAlcance,
  };
}

const lista = (valor) => (Array.isArray(valor) ? valor.map(String) : []);

/** Contenido de la guía con el contrato público (`Tarea.fromJson` en Flutter). */
function contenidoDeGuia(guia) {
  return {
    mensaje: guia.mensaje ?? '',
    materia: guia.materia ?? '',
    tema: guia.tema ?? '',
    gradoEstimado: guia.gradoEstimado ?? '',
    paraElPapa: {
      queEstaAprendiendo: guia.paraElPapa?.queEstaAprendiendo ?? '',
      comoLoEnsenaLaEscuela: guia.paraElPapa?.comoLoEnsenaLaEscuela ?? '',
      erroresComunes: lista(guia.paraElPapa?.erroresComunes),
    },
    ejemploParecido: {
      planteamiento: guia.ejemploParecido?.planteamiento ?? '',
      pasos: lista(guia.ejemploParecido?.pasos),
    },
    ejercicios: (guia.ejercicios ?? []).map((ejercicio) => ({
      queSePide: ejercicio.queSePide ?? '',
      pistas: lista(ejercicio.pistas),
      preguntasGuia: lista(ejercicio.preguntasGuia),
    })),
    paraElNino: guia.paraElNino ?? '',
  };
}

/** Adapta las consultas guardadas con el formato anterior (método SEP + 3 preguntas). */
function desdeFormatoAnterior(datos) {
  if (datos.tema || !datos.temaDetectado) return datos;
  return {
    ...datos,
    tema: datos.temaDetectado,
    paraElPapa: {
      queEstaAprendiendo: '',
      comoLoEnsenaLaEscuela: datos.metodoSEP ?? '',
      erroresComunes: [],
    },
    ejercicios: datos.preguntasGuia?.length
      ? [{ queSePide: '', pistas: [], preguntasGuia: datos.preguntasGuia }]
      : [],
  };
}

/**
 * Guía pedagógica guardada (historial Premium).
 * La foto nunca existe en el servidor, por eso no hay campo de imagen.
 */
export function serializarConsulta(consulta) {
  const datos = desdeFormatoAnterior(
    typeof consulta.toObject === 'function' ? consulta.toObject() : consulta,
  );
  return {
    id: idDe(datos),
    estado: datos.estado ?? 'COMPLETADA',
    fechaCreacion: isoOFechaNula(datos.creadoEn ?? new Date()),
    gradoEscolar: datos.gradoEscolar || null,
    fueraDeAlcance: false,
    ...contenidoDeGuia(datos),
  };
}

/**
 * Respuesta para una foto fuera de alcance: no se guarda (por eso `id` es
 * null) y la app solo muestra `mensaje`.
 */
export function serializarFueraDeAlcance(guia, { gradoEscolar = null } = {}) {
  return {
    id: null,
    estado: 'COMPLETADA',
    fechaCreacion: new Date().toISOString(),
    gradoEscolar: gradoEscolar || null,
    ...contenidoDeGuia(guia),
    fueraDeAlcance: true,
  };
}
