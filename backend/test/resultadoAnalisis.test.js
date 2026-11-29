import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { AppError } from '../src/domain/errors.js';
import {
  detectarFugas,
  parsearResultadoIA,
} from '../src/infrastructure/ai/resultadoAnalisis.validator.js';
import { RESULTADO_FUERA_DE_ALCANCE, crearGuiaValida } from './helpers/entorno.js';

const json = (valor) => JSON.stringify(valor);
const conCodigo = (codigo) => (error) => error instanceof AppError && error.code === codigo;

function conEjercicio(cambios) {
  const guia = crearGuiaValida();
  guia.ejercicios[0] = { ...guia.ejercicios[0], ...cambios };
  return guia;
}

describe('JSON válido', () => {
  test('acepta una guía completa con el contrato', () => {
    const resultado = parsearResultadoIA(json(crearGuiaValida()));
    assert.equal(resultado.fueraDeAlcance, false);
    assert.equal(resultado.materia, 'Matemáticas');
    assert.equal(resultado.ejercicios.length, 2);
    assert.equal(resultado.ejercicios[0].preguntasGuia.length, 3);
  });

  test('extrae el JSON aunque venga dentro de un bloque de código', () => {
    const texto = `\`\`\`json\n${json(crearGuiaValida())}\n\`\`\``;
    assert.equal(parsearResultadoIA(texto).tema, 'Sumas con transformación (llevar)');
  });

  test('el ejemplo parecido SÍ puede estar resuelto (con otros números)', () => {
    const resultado = parsearResultadoIA(json(crearGuiaValida()));
    assert.match(resultado.ejemploParecido.pasos.at(-1), /El resultado es 63/);
  });

  test('toma como máximo 5 ejercicios y 3 preguntas guía por ejercicio', () => {
    const guia = crearGuiaValida();
    const base = guia.ejercicios[0];
    guia.ejercicios = Array.from({ length: 7 }, (_, i) => ({
      ...base,
      queSePide: `Resolver el ejercicio ${i + 1}.`,
      preguntasGuia: [...base.preguntasGuia, '¿Una cuarta pregunta?'],
    }));

    const resultado = parsearResultadoIA(json(guia));
    assert.equal(resultado.ejercicios.length, 5);
    assert.ok(resultado.ejercicios.every((e) => e.preguntasGuia.length === 3));
  });
});

describe('JSON roto o incompleto', () => {
  test('rechaza texto que no es JSON', () => {
    assert.throws(() => parsearResultadoIA('lo siento, no puedo'), conCodigo('RESPUESTA_IA_INVALIDA'));
    assert.throws(() => parsearResultadoIA(''), conCodigo('RESPUESTA_IA_INVALIDA'));
  });

  test('rechaza JSON mal formado', () => {
    assert.throws(() => parsearResultadoIA('{"fueraDeAlcance": false, "materia": '), conCodigo('RESPUESTA_IA_INVALIDA'));
  });

  test('rechaza tipos incorrectos', () => {
    assert.throws(
      () => parsearResultadoIA(json({ ...crearGuiaValida(), fueraDeAlcance: 'no' })),
      conCodigo('RESPUESTA_IA_INVALIDA'),
    );
  });

  test('rechaza una guía sin ejercicios, sin ejemplo o con menos de 3 preguntas', () => {
    assert.throws(
      () => parsearResultadoIA(json(crearGuiaValida({ ejercicios: [] }))),
      conCodigo('RESPUESTA_IA_INVALIDA'),
    );
    assert.throws(
      () => parsearResultadoIA(json(crearGuiaValida({ ejemploParecido: { planteamiento: '', pasos: [] } }))),
      conCodigo('RESPUESTA_IA_INVALIDA'),
    );
    assert.throws(
      () => parsearResultadoIA(json(conEjercicio({ preguntasGuia: ['¿Solo una?', '¿Y dos?'] }))),
      (error) => error.code === 'RESPUESTA_IA_INVALIDA'
        && error.details.some((d) => d.campo.startsWith('ejercicios.0.preguntasGuia')),
    );
  });
});

describe('Fugas de respuesta (se revisan TODOS los textos)', () => {
  const casos = [
    ['preguntas guía', conEjercicio({ preguntasGuia: ['¿La respuesta es 85?', '¿Por qué?', '¿Cómo?'] })],
    ['pistas', conEjercicio({ pistas: ['La solución es 85.'] })],
    ['qué se pide', conEjercicio({ queSePide: 'Resolver 47 + 38 = 85.' })],
    ['para el papá', crearGuiaValida({
      paraElPapa: { ...crearGuiaValida().paraElPapa, comoLoEnsenaLaEscuela: 'Al final el resultado es 85.' },
    })],
    ['errores comunes con los números de la foto', crearGuiaValida({
      paraElPapa: { ...crearGuiaValida().paraElPapa, erroresComunes: ['Escribir 47 + 38 = 75 por no llevar.'] },
    })],
    ['para el niño', crearGuiaValida({ paraElNino: 'Respuesta correcta: 85. ¡Bien!' })],
    ['mensaje', crearGuiaValida({ mensaje: 'The answer is 85.' })],
    ['opción correcta', crearGuiaValida({ mensaje: 'La opción correcta es la b.' })],
    ['ejemplo con los mismos datos de la foto', crearGuiaValida({
      ejemploParecido: { planteamiento: 'Suma 47 + 38.', pasos: ['Suma las unidades.'] },
    })],
  ];

  for (const [donde, guia] of casos) {
    test(`detecta una fuga en ${donde}`, () => {
      assert.throws(() => parsearResultadoIA(json(guia)), conCodigo('RESPUESTA_IA_NO_PERMITIDA'));
    });
  }

  test('no confunde preguntas legítimas con fugas', () => {
    const guia = conEjercicio({
      preguntasGuia: [
        '¿Cuál crees que sea el resultado si empiezas por las unidades?',
        '¿Tu resultado es mayor o menor que 80?',
        '¿Cómo compruebas tu respuesta?',
      ],
    });
    assert.deepEqual(detectarFugas(parsearResultadoIA(json(guia))), []);
  });

  test('un error común con otros números no es fuga', () => {
    const guia = crearGuiaValida({
      paraElPapa: { ...crearGuiaValida().paraElPapa, erroresComunes: ['Por ejemplo, escribir 15 + 7 = 12 por no llevar.'] },
    });
    assert.equal(parsearResultadoIA(json(guia)).fueraDeAlcance, false);
  });
});

describe('Fuera de alcance', () => {
  test('acepta campos vacíos cuando fueraDeAlcance es true', () => {
    const resultado = parsearResultadoIA(json(RESULTADO_FUERA_DE_ALCANCE));
    assert.equal(resultado.fueraDeAlcance, true);
    assert.match(resultado.mensaje, /Español/);
    assert.deepEqual(resultado.ejercicios, []);
  });

  test('pone un mensaje amable si la IA no lo incluyó', () => {
    const resultado = parsearResultadoIA(json({ fueraDeAlcance: true }));
    assert.match(resultado.mensaje, /Matemáticas y Razonamiento lógico/);
  });

  test('descarta el contenido aunque la IA lo haya llenado', () => {
    const resultado = parsearResultadoIA(json(crearGuiaValida({ fueraDeAlcance: true })));
    assert.deepEqual(resultado.ejercicios, []);
    assert.equal(resultado.paraElNino, '');
  });

  test('otra materia o nivel marcados como "en alcance" se convierten en fuera de alcance', () => {
    const ciencias = parsearResultadoIA(json(crearGuiaValida({ materia: 'Ciencias Naturales' })));
    assert.equal(ciencias.fueraDeAlcance, true);
    assert.match(ciencias.mensaje, /Ciencias Naturales/);

    const secundaria = parsearResultadoIA(json(crearGuiaValida({ gradoEstimado: '2° de secundaria' })));
    assert.equal(secundaria.fueraDeAlcance, true);

    const logica = parsearResultadoIA(json(crearGuiaValida({ materia: 'Razonamiento lógico' })));
    assert.equal(logica.fueraDeAlcance, false);
  });
});
