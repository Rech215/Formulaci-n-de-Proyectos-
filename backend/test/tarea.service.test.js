import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { crearTareaService } from '../src/application/services/tarea.service.js';
import { AppError } from '../src/domain/errors.js';
import {
  construirPromptUsuario,
  construirSystemPrompt,
} from '../src/infrastructure/ai/prompts/asesorPedagogico.prompt.js';
import { parsearResultadoIA } from '../src/infrastructure/ai/resultadoAnalisis.validator.js';
import { RESULTADO_FUERA_DE_ALCANCE, crearGuiaValida } from './helpers/entorno.js';

/**
 * Servicio con un proveedor de IA falso y el validador real.
 * @param {Array<string|Error>} respuestas Cola de respuestas de la IA.
 */
function crearServicio(respuestas, { topeFueraDeAlcanceAlcanzado = false } = {}) {
  const cola = [...respuestas];
  const estado = {
    reservas: 0,
    liberaciones: 0,
    fueraDeAlcance: 0,
    guardado: null,
    llamadas: [],
    buffersSaneados: [],
  };

  const service = crearTareaService({
    suscripcionService: {
      async reservarConsulta() {
        estado.reservas += 1;
        return { padreId: 'padre1', dia: '2026-11-17' };
      },
      async liberarConsulta() {
        estado.liberaciones += 1;
      },
      async registrarFueraDeAlcance() {
        if (topeFueraDeAlcanceAlcanzado) {
          throw new AppError('Tope alcanzado', { status: 429, code: 'LIMITE_FUERA_DE_ALCANCE' });
        }
        estado.fueraDeAlcance += 1;
      },
    },
    consultaRepository: {
      async crear(datos) {
        estado.guardado = datos;
        return { _id: 'consulta1', ...datos, creadoEn: new Date() };
      },
    },
    proveedorIA: {
      modelo: 'modelo-falso',
      async analizarImagen(argumentos) {
        estado.llamadas.push(argumentos);
        assert.ok(argumentos.imagen.length > 0, 'la IA recibe la imagen saneada');
        const respuesta = cola.shift();
        if (respuesta instanceof Error) throw respuesta;
        return respuesta;
      },
    },
    construirSystemPrompt,
    construirPromptUsuario,
    parsearResultadoIA,
    async sanearImagen(buffer) {
      const saneada = Buffer.from(buffer);
      estado.buffersSaneados.push(saneada);
      return { buffer: saneada, mimeType: 'image/jpeg' };
    },
  });

  return { service, estado };
}

const padre = { _id: 'padre1' };
const json = (valor) => JSON.stringify(valor);
const analizar = (service, extra = {}) => service.analizar({
  padre,
  imagen: Buffer.alloc(64, 7),
  mimeType: 'image/jpeg',
  ...extra,
});

describe('tarea.service con un proveedor de IA falso', () => {
  test('guarda solo el resultado pedagógico, cobra una vez y borra la imagen', async () => {
    const { service, estado } = crearServicio([json(crearGuiaValida())]);
    const imagen = Buffer.alloc(64, 7);

    const resultado = await service.analizar({ padre, gradoEscolar: '2', imagen, mimeType: 'image/jpeg' });

    assert.equal(resultado.fueraDeAlcance, false);
    assert.equal(resultado.consulta.tema, 'Sumas con transformación (llevar)');
    assert.equal(estado.reservas, 1);
    assert.equal(estado.liberaciones, 0);
    assert.ok(imagen.equals(Buffer.alloc(64)), 'el buffer original queda en ceros');
    assert.ok(estado.buffersSaneados[0].equals(Buffer.alloc(64)), 'el buffer saneado queda en ceros');

    const claves = Object.keys(estado.guardado);
    for (const prohibida of ['imagen', 'imagenUrl', 'nombreHijo', 'edadHijo', 'hijoId']) {
      assert.equal(claves.includes(prohibida), false, `no guarda ${prohibida}`);
    }
    assert.equal(estado.guardado.gradoEscolar, '2');
    assert.match(estado.llamadas[0].systemPrompt, /2° de primaria/);
  });

  test('ante una fuga reintenta una vez con instrucción estricta', async () => {
    const conFuga = crearGuiaValida({ paraElNino: 'La respuesta es 85.' });
    const { service, estado } = crearServicio([json(conFuga), json(crearGuiaValida())]);

    const resultado = await analizar(service);

    assert.equal(resultado.fueraDeAlcance, false);
    assert.equal(estado.llamadas.length, 2);
    assert.match(estado.llamadas[1].systemPrompt, /RESPUESTA ANTERIOR FUE RECHAZADA/);
    assert.match(estado.llamadas[1].userPrompt, /segunda oportunidad/);
    assert.equal(estado.liberaciones, 0);
  });

  test('si la fuga se repite, lanza 502 sin cobrar y sin guardar', async () => {
    const conFuga = json(crearGuiaValida({ mensaje: 'El resultado es 85.' }));
    const { service, estado } = crearServicio([conFuga, conFuga]);

    await assert.rejects(
      analizar(service),
      (error) => error instanceof AppError
        && error.status === 502
        && error.code === 'RESPUESTA_IA_NO_PERMITIDA',
    );
    assert.equal(estado.llamadas.length, 2);
    assert.equal(estado.liberaciones, 1);
    assert.equal(estado.guardado, null);
  });

  test('JSON roto: reintenta una vez y, si sigue roto, libera el cupo', async () => {
    const { service, estado } = crearServicio(['no es json', '{"a":']);

    await assert.rejects(analizar(service), (error) => error.code === 'RESPUESTA_IA_INVALIDA');
    assert.equal(estado.llamadas.length, 2);
    assert.equal(estado.liberaciones, 1);
  });

  test('JSON roto y luego válido: entrega la guía', async () => {
    const { service, estado } = crearServicio(['no es json', json(crearGuiaValida())]);
    const resultado = await analizar(service);
    assert.equal(resultado.fueraDeAlcance, false);
    assert.equal(estado.liberaciones, 0);
  });

  test('fuera de alcance: no guarda, libera el cupo y devuelve el aviso', async () => {
    const { service, estado } = crearServicio([json(RESULTADO_FUERA_DE_ALCANCE)]);

    const resultado = await analizar(service);

    assert.equal(resultado.fueraDeAlcance, true);
    assert.match(resultado.guia.mensaje, /Español/);
    assert.equal(estado.guardado, null);
    assert.equal(estado.liberaciones, 1);
    assert.equal(estado.fueraDeAlcance, 1);
    assert.equal(estado.llamadas.length, 1);
  });

  test('pasado el tope de fuera de alcance: 429 y el intento sí cuenta (no se libera)', async () => {
    const { service, estado } = crearServicio(
      [json(RESULTADO_FUERA_DE_ALCANCE)],
      { topeFueraDeAlcanceAlcanzado: true },
    );

    await assert.rejects(analizar(service), (error) => error.code === 'LIMITE_FUERA_DE_ALCANCE');
    assert.equal(estado.liberaciones, 0);
    assert.equal(estado.guardado, null);
  });

  test('si el proveedor falla o se agota el tiempo, libera el cupo y no reintenta el contenido', async () => {
    for (const fallo of [
      new AppError('No disponible', { status: 502, code: 'IA_NO_DISPONIBLE' }),
      new AppError('Tardó demasiado', { status: 504, code: 'IA_TIMEOUT' }),
    ]) {
      const { service, estado } = crearServicio([fallo]);
      await assert.rejects(analizar(service), (error) => error.code === fallo.code);
      assert.equal(estado.llamadas.length, 1);
      assert.equal(estado.liberaciones, 1);
      assert.equal(estado.guardado, null);
    }
  });

  test('exige la imagen', async () => {
    const { service, estado } = crearServicio([]);
    await assert.rejects(
      service.analizar({ padre, imagen: Buffer.alloc(0), mimeType: 'image/jpeg' }),
      (error) => error.code === 'IMAGEN_REQUERIDA',
    );
    assert.equal(estado.reservas, 0);
  });
});
