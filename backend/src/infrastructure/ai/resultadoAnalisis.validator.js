import { z } from 'zod';

import { AppError } from '../../domain/errors.js';
import { MAXIMO_EJERCICIOS } from './prompts/asesorPedagogico.prompt.js';

const PREGUNTAS_POR_EJERCICIO = 3;

export const CODIGO_RESPUESTA_INVALIDA = 'RESPUESTA_IA_INVALIDA';
export const CODIGO_RESPUESTA_NO_PERMITIDA = 'RESPUESTA_IA_NO_PERMITIDA';

export const MENSAJE_FUERA_DE_ALCANCE_PREDETERMINADO =
  'Por ahora EduGuía solo ayuda con tareas de Matemáticas y Razonamiento '
  + 'lógico de 1° a 6° de primaria. Intenta con otra foto: no se descontó '
  + 'de tus análisis de hoy.';

const texto = (maximo) => z.string().trim().max(maximo);

/** Lista de textos: descarta vacíos y recorta a un máximo razonable. */
const listaDeTextos = (maximoItems, maximoLargo) => z
  .array(z.union([z.string(), z.number()]).transform(String).pipe(texto(maximoLargo)))
  .max(50)
  .transform((lista) => lista.filter((item) => item.length > 0).slice(0, maximoItems))
  .prefault([]);

const ejercicioSchema = z.object({
  queSePide: texto(600).prefault(''),
  pistas: listaDeTextos(4, 400),
  preguntasGuia: listaDeTextos(PREGUNTAS_POR_EJERCICIO, 320),
});

/**
 * Contrato que debe devolver la IA. Los campos de texto aceptan vacío para
 * que el caso "fuera de alcance" sea válido; la completitud se revisa aparte.
 */
export const schemaResultado = z.object({
  fueraDeAlcance: z.boolean(),
  mensaje: texto(700).prefault(''),
  materia: texto(80).prefault(''),
  tema: texto(200).prefault(''),
  gradoEstimado: texto(60).prefault(''),
  paraElPapa: z.object({
    queEstaAprendiendo: texto(1500).prefault(''),
    comoLoEnsenaLaEscuela: texto(1800).prefault(''),
    erroresComunes: listaDeTextos(6, 500),
  }).prefault({}),
  ejemploParecido: z.object({
    planteamiento: texto(1000).prefault(''),
    pasos: listaDeTextos(10, 600),
  }).prefault({}),
  ejercicios: z
    .array(ejercicioSchema)
    .max(30)
    .transform((lista) => lista.slice(0, MAXIMO_EJERCICIOS))
    .prefault([]),
  paraElNino: texto(700).prefault(''),
});

// ─────────────────────────────────────────────────────────────
// Detección de fugas de respuesta
// ─────────────────────────────────────────────────────────────

const PATRONES_FUGA = [
  /\bla\s+respuesta\s+(?:final\s+|correcta\s+)?(?:es|ser[íi]a|queda)\b/i,
  /\bel\s+resultado\s+(?:final\s+|correcto\s+)?(?:es|ser[íi]a|da|queda)\b/i,
  /\bla\s+soluci[oó]n\s+(?:final\s+|correcta\s+)?(?:es|ser[íi]a)\b/i,
  /\b(?:respuesta|soluci[oó]n)\s+(?:correcta|final)\s*[:=]/i,
  /\bresultado\s*(?:final)?\s*:\s*-?\d/i,
  /\bda\s+como\s+resultado\s+-?\d/i,
  /\bla\s+opci[oó]n\s+correcta\s+es\b/i,
  /\b(?:the\s+)?(?:final\s+)?answer\s+is\b/i,
];

const NUMERO = /\d+(?:[.,]\d+)?(?:\/\d+)?/g;

/** Operación completa con resultado, por ejemplo "34 + 25 = 59" o "1/2 + 1/4 = 3/4". */
const OPERACION_CON_RESULTADO =
  /(\d+(?:[.,]\d+)?(?:\/\d+)?)\s*[+\-−–×xX*÷/:]\s*(\d+(?:[.,]\d+)?(?:\/\d+)?)\s*=\s*-?\d/g;

const normalizarNumero = (valor) => valor.replace(',', '.');

function numerosDe(textoFuente) {
  return (String(textoFuente).match(NUMERO) ?? []).map(normalizarNumero);
}

/** Textos que el niño o el papá ven y que NO pueden contener respuestas. */
function textosRevisables(resultado) {
  const textos = [
    ['mensaje', resultado.mensaje],
    ['paraElPapa.queEstaAprendiendo', resultado.paraElPapa.queEstaAprendiendo],
    ['paraElPapa.comoLoEnsenaLaEscuela', resultado.paraElPapa.comoLoEnsenaLaEscuela],
    ...resultado.paraElPapa.erroresComunes.map((t, i) => [`paraElPapa.erroresComunes.${i}`, t]),
    ['paraElNino', resultado.paraElNino],
  ];

  resultado.ejercicios.forEach((ejercicio, i) => {
    textos.push([`ejercicios.${i}.queSePide`, ejercicio.queSePide]);
    ejercicio.pistas.forEach((t, j) => textos.push([`ejercicios.${i}.pistas.${j}`, t]));
    ejercicio.preguntasGuia.forEach((t, j) => textos.push([`ejercicios.${i}.preguntasGuia.${j}`, t]));
  });

  return textos;
}

/**
 * Busca indicios de que la IA reveló la respuesta de un ejercicio de la foto.
 * El "ejemploParecido" sí puede estar resuelto, pero no con los datos de la foto.
 *
 * @returns {Array<{campo: string, motivo: string}>}
 */
export function detectarFugas(resultado) {
  const fugas = [];
  const numerosDeLaFoto = new Set(
    resultado.ejercicios.flatMap((ejercicio) => numerosDe(ejercicio.queSePide)),
  );

  for (const [campo, valor] of textosRevisables(resultado)) {
    if (!valor) continue;

    if (PATRONES_FUGA.some((patron) => patron.test(valor))) {
      fugas.push({ campo, motivo: 'Anuncia una respuesta o resultado.' });
      continue;
    }

    for (const operacion of valor.matchAll(OPERACION_CON_RESULTADO)) {
      const operandos = [operacion[1], operacion[2]].map(normalizarNumero);
      const usaDatosDeLaFoto = numerosDeLaFoto.size === 0
        || operandos.every((numero) => numerosDeLaFoto.has(numero));
      if (usaDatosDeLaFoto) {
        fugas.push({ campo, motivo: 'Escribe una operación completa con su resultado.' });
        break;
      }
    }
  }

  const numerosDelEjemplo = new Set(numerosDe(resultado.ejemploParecido.planteamiento));
  resultado.ejercicios.forEach((ejercicio, i) => {
    const numeros = [...new Set(numerosDe(ejercicio.queSePide))];
    if (numeros.length >= 2 && numeros.every((numero) => numerosDelEjemplo.has(numero))) {
      fugas.push({
        campo: `ejemploParecido (ejercicio ${i + 1})`,
        motivo: 'El ejemplo usa los mismos datos que la foto.',
      });
    }
  });

  return fugas;
}

// ─────────────────────────────────────────────────────────────
// Alcance y completitud
// ─────────────────────────────────────────────────────────────

const MATERIA_EN_ALCANCE = /matem|aritm|geometr|l[óo]gic|razonamiento|c[áa]lculo|n[úu]mer|fracci|medici/i;
const NIVEL_FUERA_DE_ALCANCE = /secundaria|preparatoria|bachiller|universi|preescolar|kinder|jard[íi]n de niños/i;

function vacio() {
  return {
    paraElPapa: { queEstaAprendiendo: '', comoLoEnsenaLaEscuela: '', erroresComunes: [] },
    ejemploParecido: { planteamiento: '', pasos: [] },
    ejercicios: [],
    paraElNino: '',
    tema: '',
  };
}

function comoFueraDeAlcance(resultado, mensaje) {
  return {
    fueraDeAlcance: true,
    mensaje: mensaje || resultado.mensaje || MENSAJE_FUERA_DE_ALCANCE_PREDETERMINADO,
    materia: resultado.materia,
    gradoEstimado: resultado.gradoEstimado,
    ...vacio(),
  };
}

function camposIncompletos(resultado) {
  const faltan = [];
  const exigir = (condicion, campo) => { if (!condicion) faltan.push(campo); };

  exigir(resultado.materia, 'materia');
  exigir(resultado.tema, 'tema');
  exigir(resultado.paraElPapa.queEstaAprendiendo, 'paraElPapa.queEstaAprendiendo');
  exigir(resultado.paraElPapa.comoLoEnsenaLaEscuela, 'paraElPapa.comoLoEnsenaLaEscuela');
  exigir(resultado.paraElPapa.erroresComunes.length > 0, 'paraElPapa.erroresComunes');
  exigir(resultado.ejemploParecido.planteamiento, 'ejemploParecido.planteamiento');
  exigir(resultado.ejemploParecido.pasos.length > 0, 'ejemploParecido.pasos');
  exigir(resultado.ejercicios.length > 0, 'ejercicios');
  exigir(resultado.paraElNino, 'paraElNino');

  resultado.ejercicios.forEach((ejercicio, i) => {
    exigir(ejercicio.queSePide, `ejercicios.${i}.queSePide`);
    exigir(ejercicio.pistas.length > 0, `ejercicios.${i}.pistas`);
    exigir(
      ejercicio.preguntasGuia.length === PREGUNTAS_POR_EJERCICIO,
      `ejercicios.${i}.preguntasGuia (se esperaban ${PREGUNTAS_POR_EJERCICIO})`,
    );
  });

  return faltan;
}

function extraerJson(textoCrudo) {
  const limpio = String(textoCrudo ?? '')
    .replace(/^\s*```(?:json)?\s*/i, '')
    .replace(/\s*```\s*$/i, '')
    .trim();

  const inicio = limpio.indexOf('{');
  const fin = limpio.lastIndexOf('}');
  if (inicio === -1 || fin <= inicio) {
    throw errorInvalido([{ campo: '', mensaje: 'La respuesta no contiene JSON.' }]);
  }

  try {
    return JSON.parse(limpio.slice(inicio, fin + 1));
  } catch {
    throw errorInvalido([{ campo: '', mensaje: 'JSON mal formado.' }]);
  }
}

function errorInvalido(details) {
  return new AppError(
    'No pudimos preparar la guía de esta foto. Intenta de nuevo; '
    + 'no se descontó de tus análisis de hoy.',
    { status: 502, code: CODIGO_RESPUESTA_INVALIDA, details },
  );
}

/**
 * Valida y normaliza la respuesta del modelo.
 *
 * - Lanza RESPUESTA_IA_INVALIDA (502) si no es JSON o le faltan partes.
 * - Lanza RESPUESTA_IA_NO_PERMITIDA (502) si revela una respuesta de la foto.
 * - Convierte en "fuera de alcance" lo que no sea Matemáticas o Razonamiento
 *   lógico de primaria, aunque el modelo lo haya marcado como válido.
 */
export function parsearResultadoIA(textoCrudo) {
  const crudo = extraerJson(textoCrudo);
  const validado = schemaResultado.safeParse(crudo);

  if (!validado.success) {
    throw errorInvalido(validado.error.issues.map((issue) => ({
      campo: issue.path.join('.'),
      mensaje: issue.message,
    })));
  }

  const resultado = validado.data;

  if (resultado.fueraDeAlcance) {
    return comoFueraDeAlcance(resultado);
  }

  if (resultado.materia && !MATERIA_EN_ALCANCE.test(resultado.materia)) {
    return comoFueraDeAlcance(
      resultado,
      `Esta foto parece ser de ${resultado.materia}. `
      + MENSAJE_FUERA_DE_ALCANCE_PREDETERMINADO,
    );
  }

  if (NIVEL_FUERA_DE_ALCANCE.test(resultado.gradoEstimado)) {
    return comoFueraDeAlcance(
      resultado,
      'Esta tarea parece ser de otro nivel escolar. '
      + MENSAJE_FUERA_DE_ALCANCE_PREDETERMINADO,
    );
  }

  const faltan = camposIncompletos(resultado);
  if (faltan.length > 0) {
    throw errorInvalido(faltan.map((campo) => ({ campo, mensaje: 'Falta o está vacío.' })));
  }

  const fugas = detectarFugas(resultado);
  if (fugas.length > 0) {
    throw new AppError(
      'La guía que generamos revelaba una respuesta y la descartamos para '
      + 'cuidar el aprendizaje de tu hijo. Intenta de nuevo; no se descontó '
      + 'de tus análisis de hoy.',
      { status: 502, code: CODIGO_RESPUESTA_NO_PERMITIDA, details: fugas },
    );
  }

  return { ...resultado, fueraDeAlcance: false };
}
