/**
 * Entorno de pruebas: la API completa con repositorios en memoria y un
 * proveedor de IA falso. No necesita MongoDB ni claves reales.
 */
import pino from 'pino';
import sharp from 'sharp';
import request from 'supertest';

import { crearApp } from '../../src/app.js';
import { crearContenedor } from '../../src/container.js';
import { crearRepositoriosEnMemoria } from '../../src/infrastructure/persistence/repositories/memoria.js';

export const RESULTADO_IA_VALIDO = Object.freeze({
  materia: 'Matemáticas',
  temaDetectado: 'Sumas con transformación (llevar)',
  metodoSEP: 'La SEP trabaja la suma con material concreto y el valor posicional antes del algoritmo.',
  preguntasGuia: [
    '¿Qué número va en las unidades y cuál en las decenas?',
    '¿Qué pasa cuando las unidades suman más de nueve?',
    '¿Cómo podrías comprobar tu resultado con otra estrategia?',
  ],
});

const paso = (_req, _res, next) => next();

/** Foto JPEG real y pequeña, generada en memoria. */
export const fotoJpeg = await sharp({
  create: { width: 40, height: 40, channels: 3, background: '#ffffff' },
}).jpeg().toBuffer();

/**
 * @param {object} opciones
 * @param {Array<string|Error|Function>} [opciones.respuestasIA] Cola de
 *   respuestas del proveedor falso. Si se vacía, responde un resultado válido.
 * @param {() => Date} [opciones.reloj] Hora simulada.
 */
export function crearEntorno({ respuestasIA = [], reloj } = {}) {
  const repositorios = crearRepositoriosEnMemoria();
  const llamadasIA = [];
  const cola = [...respuestasIA];

  const proveedorIA = {
    modelo: 'modelo-falso',
    async analizarImagen(argumentos) {
      llamadasIA.push(argumentos);
      const respuesta = cola.length > 0 ? cola.shift() : JSON.stringify(RESULTADO_IA_VALIDO);
      if (respuesta instanceof Error) throw respuesta;
      return typeof respuesta === 'function' ? respuesta(argumentos) : respuesta;
    },
  };

  const env = {
    JWT_SECRET: 'secreto-de-pruebas-con-mas-de-32-caracteres',
    JWT_EXPIRES_IN: '1h',
    REVENUECAT_SECRET_KEY: '',
    REVENUECAT_ENTITLEMENT_ID: 'premium',
  };

  const contenedor = crearContenedor({
    env,
    logger: pino({ level: 'silent' }),
    repositorios,
    proveedorIA,
    reloj,
    costoBcrypt: 4,
  });

  const app = crearApp({
    contenedor,
    logger: pino({ level: 'silent' }),
    esProduccion: false,
    corsOrigin: '*',
    maxImageMb: 1,
    webhookSecret: '',
    rateLimits: { global: paso, auth: paso, analisis: paso },
  });

  return {
    app,
    repositorios,
    llamadasIA,
    encolarIA: (...respuestas) => cola.push(...respuestas),
  };
}

let contadorCorreos = 0;

/** Registra un papá y devuelve su token y su id. */
export async function registrarPadre(app, datos = {}) {
  contadorCorreos += 1;
  const respuesta = await request(app)
    .post('/api/auth/registro')
    .send({
      nombre: 'Laura Pérez',
      correo: `papa${contadorCorreos}@ejemplo.mx`,
      password: 'contrasena-segura',
      ...datos,
    });
  if (respuesta.status !== 201) {
    throw new Error(`Registro falló: ${JSON.stringify(respuesta.body)}`);
  }
  return { token: respuesta.body.token, padreId: respuesta.body.padre.id };
}

/** Activa Premium vigente (como lo haría RevenueCat). */
export async function hacerPremium(repositorios, padreId, { vence } = {}) {
  await repositorios.suscripcionRepository.actualizarPorPadre(padreId, {
    plan: 'PREMIUM',
    estado: 'ACTIVA',
    proveedor: 'REVENUECAT',
    fechaRenovacion: vence ?? new Date(Date.now() + 30 * 24 * 3600 * 1000),
  });
}

/** POST /api/tareas/analizar con la foto de prueba. */
export function analizar(app, token, campos = {}) {
  let peticion = request(app)
    .post('/api/tareas/analizar')
    .set('Authorization', `Bearer ${token}`)
    .attach('imagen', fotoJpeg, { filename: 'tarea.jpg', contentType: 'image/jpeg' });
  for (const [campo, valor] of Object.entries(campos)) {
    peticion = peticion.field(campo, valor);
  }
  return peticion;
}
