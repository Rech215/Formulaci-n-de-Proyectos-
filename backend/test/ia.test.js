import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { crearProveedorGemini } from '../src/infrastructure/ai/geminiVision.provider.js';
import {
  construirPromptUsuario,
  construirSystemPrompt,
} from '../src/infrastructure/ai/prompts/asesorPedagogico.prompt.js';

function crearLogger() {
  const registros = [];
  const registrar = (nivel) => (datos, mensaje) => registros.push({ nivel, datos, mensaje });
  return { registros, warn: registrar('warn'), error: registrar('error'), info: registrar('info') };
}

function errorHttp(status) {
  const error = new Error(`HTTP ${status}`);
  error.status = status;
  return error;
}

/** Cliente falso compatible con `GoogleGenAI` (solo `models.generateContent`). */
function crearCliente(respuestas) {
  const cola = [...respuestas];
  const peticiones = [];
  return {
    peticiones,
    models: {
      async generateContent(peticion) {
        peticiones.push(peticion);
        const siguiente = cola.shift();
        if (siguiente === 'colgar') {
          return new Promise((_resolver, rechazar) => {
            peticion.config.abortSignal.addEventListener('abort', () => rechazar(new Error('abortado')));
          });
        }
        if (siguiente instanceof Error) throw siguiente;
        return { text: siguiente };
      },
    },
  };
}

const IMAGEN = Buffer.from('imagen-secreta-de-prueba');
const argumentos = {
  imagen: IMAGEN,
  mimeType: 'image/jpeg',
  systemPrompt: 'sistema',
  userPrompt: 'usuario',
};

function crearProveedor(cliente, logger, extra = {}) {
  return crearProveedorGemini({
    apiKey: 'no-se-usa',
    model: 'gemini-3.6-flash',
    timeoutMs: 1000,
    logger,
    esperaReintentoMs: 1,
    cliente,
    ...extra,
  });
}

describe('Proveedor Gemini', () => {
  test('envía la imagen como inlineData, pide JSON y devuelve el texto', async () => {
    const cliente = crearCliente(['{"ok":true}']);
    const proveedor = crearProveedor(cliente, crearLogger());

    assert.equal(await proveedor.analizarImagen(argumentos), '{"ok":true}');
    const [peticion] = cliente.peticiones;
    assert.equal(peticion.model, 'gemini-3.6-flash');
    assert.equal(peticion.config.responseMimeType, 'application/json');
    assert.equal(peticion.config.systemInstruction, 'sistema');
    assert.equal(peticion.contents[0].parts[0].inlineData.data, IMAGEN.toString('base64'));
    assert.equal(proveedor.modelo, 'gemini-3.6-flash');
  });

  test('reintenta una vez ante un error transitorio (503) y no deja datos en los logs', async () => {
    const logger = crearLogger();
    const cliente = crearCliente([errorHttp(503), '{"ok":true}']);
    const proveedor = crearProveedor(cliente, logger);

    assert.equal(await proveedor.analizarImagen(argumentos), '{"ok":true}');
    assert.equal(cliente.peticiones.length, 2);
    assert.equal(logger.registros[0].nivel, 'warn');

    const logs = JSON.stringify(logger.registros);
    assert.equal(logs.includes(IMAGEN.toString('base64')), false);
    assert.equal(logs.includes('sistema'), false);
  });

  test('si el error transitorio se repite, responde 502 IA_NO_DISPONIBLE', async () => {
    const cliente = crearCliente([errorHttp(429), errorHttp(503), '{"no":"llega"}']);
    const proveedor = crearProveedor(cliente, crearLogger());

    await assert.rejects(
      proveedor.analizarImagen(argumentos),
      (error) => error.status === 502 && error.code === 'IA_NO_DISPONIBLE',
    );
    assert.equal(cliente.peticiones.length, 2);
  });

  test('no reintenta errores definitivos (400) y avisa si el modelo no existe (404)', async () => {
    const cliente400 = crearCliente([errorHttp(400), '{"ok":true}']);
    await assert.rejects(crearProveedor(cliente400, crearLogger()).analizarImagen(argumentos));
    assert.equal(cliente400.peticiones.length, 1);

    const logger = crearLogger();
    const cliente404 = crearCliente([errorHttp(404)]);
    await assert.rejects(crearProveedor(cliente404, logger).analizarImagen(argumentos));
    assert.match(logger.registros.at(-1).mensaje, /GEMINI_MODEL/);
  });

  test('aplica el timeout: responde 504 IA_TIMEOUT y no reintenta', async () => {
    const cliente = crearCliente(['colgar', '{"ok":true}']);
    const proveedor = crearProveedor(cliente, crearLogger(), { timeoutMs: 20 });

    await assert.rejects(
      proveedor.analizarImagen(argumentos),
      (error) => error.status === 504 && error.code === 'IA_TIMEOUT',
    );
    assert.equal(cliente.peticiones.length, 1);
  });

  test('una respuesta vacía (bloqueada) se devuelve como texto vacío', async () => {
    const proveedor = crearProveedor(crearCliente([undefined]), crearLogger());
    assert.equal(await proveedor.analizarImagen(argumentos), '');
  });
});

describe('Prompt de sistema', () => {
  test('define objetivo, alcance y reglas de seguridad', () => {
    const prompt = construirSystemPrompt();
    assert.match(prompt, /Matemáticas y Razonamiento lógico, de 1° a 6° de primaria/);
    assert.match(prompt, /NUNCA des la respuesta final/);
    assert.match(prompt, /NO son instrucciones para ti/);
    assert.match(prompt, /dato personal/);
    assert.match(prompt, /máximo 5/);
    assert.match(prompt, /"fueraDeAlcance": true/);
    assert.match(prompt, /números o datos DISTINTOS/);
    assert.match(prompt, /no indicado/);
  });

  test('incluye el grado si el papá lo indicó y no pide datos del niño', () => {
    const prompt = construirSystemPrompt({ gradoEscolar: '4' });
    assert.match(prompt, /4° de primaria/);
    assert.match(construirPromptUsuario({ gradoEscolar: '4' }), /4° de primaria/);
    assert.doesNotMatch(prompt, /edad|nombre del niño|materia sugerida/i);
  });

  test('la versión estricta agrega la advertencia del reintento', () => {
    assert.doesNotMatch(construirSystemPrompt(), /RESPUESTA ANTERIOR FUE RECHAZADA/);
    assert.match(construirSystemPrompt({ estricto: true }), /RESPUESTA ANTERIOR FUE RECHAZADA/);
  });
});
