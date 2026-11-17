/**
 * Integración con MongoDB real (en memoria, con mongodb-memory-server).
 *
 * Verifica lo que los repositorios en memoria no pueden probar: la reserva
 * atómica del cupo con peticiones simultáneas, los índices únicos y las
 * consultas de Mongoose. La primera ejecución descarga el binario de MongoDB.
 */
import assert from 'node:assert/strict';
import { after, before, describe, test } from 'node:test';

import { MongoMemoryServer } from 'mongodb-memory-server';
import mongoose from 'mongoose';
import request from 'supertest';

import { AppError } from '../src/domain/errors.js';
import { ConsultaModel } from '../src/infrastructure/persistence/mongoose/models/consulta.model.js';
import { crearRepositoriosMongo } from '../src/infrastructure/persistence/repositories/index.js';
import {
  RESULTADO_FUERA_DE_ALCANCE,
  analizar,
  crearEntorno,
  hacerPremium,
  registrarPadre,
} from './helpers/entorno.js';

let servidorMongo;

before(async () => {
  servidorMongo = await MongoMemoryServer.create();
  await mongoose.connect(servidorMongo.getUri(), { dbName: 'eduguia-pruebas' });
  await mongoose.connection.syncIndexes();
}, { timeout: 600_000 });

after(async () => {
  await mongoose.disconnect();
  await servidorMongo?.stop();
});

const conToken = (peticion, token) => peticion.set('Authorization', `Bearer ${token}`);
const entornoMongo = (opciones = {}) => crearEntorno({
  ...opciones,
  repositorios: crearRepositoriosMongo(),
});

describe('API completa con MongoDB', () => {
  test('registro, login, perfil, análisis, resumen e historial', async () => {
    const { app, repositorios } = entornoMongo();
    const { token, padreId } = await registrarPadre(app, {
      correo: 'mongo@ejemplo.mx',
      password: 'clave-segura-1',
    });

    const login = await request(app).post('/api/auth/login')
      .send({ correo: 'mongo@ejemplo.mx', password: 'clave-segura-1' });
    assert.equal(login.status, 200);

    const perfil = await conToken(request(app).get('/api/auth/perfil'), login.body.token);
    assert.equal(perfil.body.padre.id, padreId);
    assert.equal('hijos' in perfil.body.padre, false);

    const analisis = await analizar(app, token, { gradoEscolar: '2' });
    assert.equal(analisis.status, 201);
    assert.equal(analisis.body.tarea.ejercicios.length, 2);

    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 1);
    assert.equal(resumen.body.resumen.totalGuias, 1);

    assert.equal((await conToken(request(app).get('/api/tareas'), token)).status, 403);

    await hacerPremium(repositorios, padreId);
    const historial = await conToken(request(app).get('/api/tareas'), token);
    assert.equal(historial.status, 200);
    assert.equal(historial.body.tareas[0].tema, 'Sumas con transformación (llevar)');
    assert.equal(historial.body.tareas[0].gradoEscolar, '2');

    const detalle = await conToken(request(app).get(`/api/tareas/${analisis.body.tarea.id}`), token);
    assert.equal(detalle.status, 200);
    assert.equal(detalle.body.tarea.paraElPapa.erroresComunes.length, 2);
  });

  test('la foto y los datos del niño nunca llegan a la base de datos', async () => {
    const { app } = entornoMongo();
    const { token, padreId } = await registrarPadre(app);
    await analizar(app, token);

    const crudo = await ConsultaModel.collection.findOne({
      padreId: new mongoose.Types.ObjectId(padreId),
    });
    const claves = Object.keys(crudo);
    for (const prohibida of ['imagen', 'imagenUrl', 'buffer', 'nombreHijo', 'edadHijo', 'hijoId']) {
      assert.equal(claves.includes(prohibida), false, `no guarda ${prohibida}`);
    }
  });
});

describe('Reserva atómica del cupo diario (MongoDB)', () => {
  test('gratuito: 6 análisis simultáneos → exactamente 2 se aceptan', async () => {
    const { app } = entornoMongo();
    const { token } = await registrarPadre(app);

    const respuestas = await Promise.all(Array.from({ length: 6 }, () => analizar(app, token)));
    const estados = respuestas.map((r) => r.status).sort();

    assert.deepEqual(estados, [201, 201, 429, 429, 429, 429]);
    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 2);
  });

  test('premium: 14 análisis simultáneos → exactamente 10 se aceptan', async () => {
    const { app, repositorios } = entornoMongo();
    const { token, padreId } = await registrarPadre(app);
    await hacerPremium(repositorios, padreId);

    const respuestas = await Promise.all(Array.from({ length: 14 }, () => analizar(app, token)));
    assert.equal(respuestas.filter((r) => r.status === 201).length, 10);
    assert.equal(respuestas.filter((r) => r.status === 429).length, 4);
  });

  test('si la IA falla, el cupo se libera en la base de datos', async () => {
    const { app } = entornoMongo({
      respuestasIA: [new AppError('No disponible', { status: 502, code: 'IA_NO_DISPONIBLE' })],
    });
    const { token } = await registrarPadre(app);

    assert.equal((await analizar(app, token)).status, 502);
    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 0);
  });

  test('tope de fuera de alcance: 5 gratis y la 6ª responde 429 y cuenta', async () => {
    const fuera = JSON.stringify(RESULTADO_FUERA_DE_ALCANCE);
    const { app } = entornoMongo({ respuestasIA: Array(6).fill(fuera) });
    const { token } = await registrarPadre(app);

    for (let i = 0; i < 5; i += 1) {
      assert.equal((await analizar(app, token)).status, 200);
    }
    const sexta = await analizar(app, token);
    assert.equal(sexta.status, 429);
    assert.equal(sexta.body.error.code, 'LIMITE_FUERA_DE_ALCANCE');

    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 1);
    assert.equal(resumen.body.resumen.fueraDeAlcanceHoy, 5);
  });
});

describe('Índices, borrado y compatibilidad (MongoDB)', () => {
  test('dos registros simultáneos con el mismo correo: uno 201 y otro 409', async () => {
    const { app } = entornoMongo();
    const datos = { nombre: 'Laura', correo: 'carrera@ejemplo.mx', password: 'clave-segura-1' };

    const respuestas = await Promise.all([
      request(app).post('/api/auth/registro').send(datos),
      request(app).post('/api/auth/registro').send(datos),
    ]);
    assert.deepEqual(respuestas.map((r) => r.status).sort(), [201, 409]);
    assert.equal(respuestas.find((r) => r.status === 409).body.error.code, 'CORREO_DUPLICADO');
  });

  test('borra una guía y luego todo el historial, solo del dueño', async () => {
    const { app } = entornoMongo();
    const duena = await registrarPadre(app);
    const otro = await registrarPadre(app);

    const primera = (await analizar(app, duena.token)).body.tarea;
    await analizar(app, duena.token);
    await analizar(app, otro.token);

    assert.equal((await conToken(request(app).delete(`/api/tareas/${primera.id}`), otro.token)).status, 404);
    const borrada = await conToken(request(app).delete(`/api/tareas/${primera.id}`), duena.token);
    assert.equal(borrada.body.eliminadas, 1);

    const todas = await conToken(request(app).delete('/api/tareas'), duena.token);
    assert.equal(todas.body.eliminadas, 1);
    assert.equal(await ConsultaModel.countDocuments({ padreId: otro.padreId }), 1);
  });

  test('las guías guardadas con el formato anterior se siguen leyendo', async () => {
    const { app, repositorios } = entornoMongo();
    const { token, padreId } = await registrarPadre(app);
    await hacerPremium(repositorios, padreId);

    await ConsultaModel.collection.insertOne({
      padreId: new mongoose.Types.ObjectId(padreId),
      materia: 'Matemáticas',
      temaDetectado: 'Fracciones equivalentes',
      metodoSEP: 'Material concreto y representaciones gráficas.',
      preguntasGuia: ['¿Qué observas?', '¿Qué cambia?', '¿Cómo lo compruebas?'],
      estado: 'COMPLETADA',
      creadoEn: new Date('2026-10-01T12:00:00Z'),
    });

    const historial = await conToken(request(app).get('/api/tareas'), token);
    const [guia] = historial.body.tareas;
    assert.equal(guia.tema, 'Fracciones equivalentes');
    assert.equal(guia.paraElPapa.comoLoEnsenaLaEscuela, 'Material concreto y representaciones gráficas.');
    assert.equal(guia.ejercicios[0].preguntasGuia.length, 3);
  });
});
