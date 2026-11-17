import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import request from 'supertest';

import { AppError } from '../src/domain/errors.js';
import {
  RESULTADO_FUERA_DE_ALCANCE,
  analizar,
  crearEntorno,
  crearGuiaValida,
  fotoJpeg,
  hacerPremium,
  registrarPadre,
} from './helpers/entorno.js';

const conToken = (peticion, token) => peticion.set('Authorization', `Bearer ${token}`);

describe('Salud y errores generales', () => {
  test('responde el estado de salud', async () => {
    const { app } = crearEntorno();
    const respuesta = await request(app).get('/api/salud');
    assert.equal(respuesta.status, 200);
    assert.equal(respuesta.body.estado, 'ok');
  });

  test('devuelve un error uniforme en rutas inexistentes', async () => {
    const { app } = crearEntorno();
    const respuesta = await request(app).get('/api/no-existe');
    assert.equal(respuesta.status, 404);
    assert.equal(respuesta.body.error.code, 'NO_ENCONTRADO');
    assert.ok('details' in respuesta.body.error);
  });

  test('las rutas de hijos ya no existen', async () => {
    const { app } = crearEntorno();
    const { token } = await registrarPadre(app);
    const respuesta = await conToken(request(app).get('/api/hijos'), token);
    assert.equal(respuesta.status, 404);
  });

  test('un JSON mal formado responde 400 y no 500', async () => {
    const { app } = crearEntorno();
    const respuesta = await request(app)
      .post('/api/auth/login')
      .set('Content-Type', 'application/json')
      .send('{"correo": ');
    assert.equal(respuesta.status, 400);
    assert.equal(respuesta.body.error.code, 'SOLICITUD_INVALIDA');
  });
});

describe('Registro, login y perfil', () => {
  test('registra solo con datos del papá y devuelve token', async () => {
    const { app } = crearEntorno();
    const respuesta = await request(app).post('/api/auth/registro').send({
      nombre: 'Laura Pérez',
      correo: 'Laura@Ejemplo.MX',
      password: 'contrasena-segura',
    });

    assert.equal(respuesta.status, 201);
    assert.ok(respuesta.body.token);
    assert.deepEqual(Object.keys(respuesta.body.padre).sort(), [
      'correo', 'fechaRegistro', 'id', 'nombre', 'planActual',
    ]);
    assert.equal(respuesta.body.padre.correo, 'laura@ejemplo.mx');
    assert.equal(respuesta.body.padre.planActual, 'GRATUITO');
  });

  test('rechaza datos de hijos en el registro', async () => {
    const { app } = crearEntorno();
    const respuesta = await request(app).post('/api/auth/registro').send({
      nombre: 'Laura',
      correo: 'laura@ejemplo.mx',
      password: 'contrasena-segura',
      hijos: [{ nombre: 'Mateo', edad: 8, gradoEscolar: '3' }],
    });
    assert.equal(respuesta.status, 422);
    assert.equal(respuesta.body.error.code, 'DATOS_INVALIDOS');
  });

  test('exige contraseña de al menos 8 caracteres', async () => {
    const { app } = crearEntorno();
    const respuesta = await request(app).post('/api/auth/registro').send({
      nombre: 'Laura',
      correo: 'laura@ejemplo.mx',
      password: '1234567',
    });
    assert.equal(respuesta.status, 422);
    assert.match(respuesta.body.error.message, /8 caracteres/);
  });

  test('no permite correos duplicados', async () => {
    const { app } = crearEntorno();
    await registrarPadre(app, { correo: 'dup@ejemplo.mx' });
    const respuesta = await request(app).post('/api/auth/registro').send({
      nombre: 'Otra persona',
      correo: 'DUP@ejemplo.mx',
      password: 'contrasena-segura',
    });
    assert.equal(respuesta.status, 409);
    assert.equal(respuesta.body.error.code, 'CORREO_DUPLICADO');
  });

  test('inicia sesión con credenciales correctas y rechaza las incorrectas', async () => {
    const { app } = crearEntorno();
    await registrarPadre(app, { correo: 'login@ejemplo.mx', password: 'mi-clave-123' });

    const ok = await request(app).post('/api/auth/login')
      .send({ correo: 'login@ejemplo.mx', password: 'mi-clave-123' });
    assert.equal(ok.status, 200);
    assert.ok(ok.body.token);
    assert.equal(ok.body.padre.correo, 'login@ejemplo.mx');

    const mal = await request(app).post('/api/auth/login')
      .send({ correo: 'login@ejemplo.mx', password: 'otra-clave-123' });
    assert.equal(mal.status, 401);
    assert.equal(mal.body.error.code, 'NO_AUTORIZADO');

    const inexistente = await request(app).post('/api/auth/login')
      .send({ correo: 'nadie@ejemplo.mx', password: 'mi-clave-123' });
    assert.equal(inexistente.status, 401);
  });

  test('el perfil requiere token y devuelve el plan vigente', async () => {
    const { app, repositorios } = crearEntorno();
    const { token, padreId } = await registrarPadre(app);

    const sinToken = await request(app).get('/api/auth/perfil');
    assert.equal(sinToken.status, 401);

    const tokenFalso = await conToken(request(app).get('/api/auth/perfil'), 'abc.def.ghi');
    assert.equal(tokenFalso.status, 401);

    const gratuito = await conToken(request(app).get('/api/auth/perfil'), token);
    assert.equal(gratuito.status, 200);
    assert.equal(gratuito.body.padre.planActual, 'GRATUITO');
    assert.equal('hijos' in gratuito.body.padre, false);

    await hacerPremium(repositorios, padreId);
    const premium = await conToken(request(app).get('/api/auth/perfil'), token);
    assert.equal(premium.body.padre.planActual, 'PREMIUM');
  });
});

describe('Analizar tarea', () => {
  test('analiza sin datos del niño, devuelve la guía y descuenta un análisis', async () => {
    const { app, llamadasIA } = crearEntorno();
    const { token } = await registrarPadre(app);

    const respuesta = await analizar(app, token, { gradoEscolar: '3' });

    assert.equal(respuesta.status, 201);
    const { tarea, suscripcion } = respuesta.body;
    assert.ok(tarea.id);
    assert.equal(tarea.fueraDeAlcance, false);
    assert.equal(tarea.materia, 'Matemáticas');
    assert.equal(tarea.tema, 'Sumas con transformación (llevar)');
    assert.equal(tarea.gradoEscolar, '3');
    assert.ok(tarea.paraElPapa.queEstaAprendiendo);
    assert.ok(tarea.paraElPapa.comoLoEnsenaLaEscuela);
    assert.equal(tarea.paraElPapa.erroresComunes.length, 2);
    assert.ok(tarea.ejemploParecido.planteamiento);
    assert.equal(tarea.ejercicios.length, 2);
    assert.equal(tarea.ejercicios[0].preguntasGuia.length, 3);
    assert.ok(tarea.paraElNino);
    assert.equal('nombreHijo' in tarea, false);
    assert.equal('imagenUrl' in tarea, false);
    assert.equal(suscripcion.usadosHoy, 1);
    assert.equal(suscripcion.limiteDiario, 2);
    assert.equal(suscripcion.restantes, 1);
    assert.match(llamadasIA[0].systemPrompt, /3° de primaria/);
  });

  test('el grado es opcional', async () => {
    const { app } = crearEntorno();
    const { token } = await registrarPadre(app);
    const respuesta = await analizar(app, token);
    assert.equal(respuesta.status, 201);
    assert.equal(respuesta.body.tarea.gradoEscolar, null);
  });

  test('rechaza nombreHijo, materiaSugerida y grados fuera de 1° a 6°', async () => {
    const { app } = crearEntorno();
    const { token } = await registrarPadre(app);

    for (const campos of [
      { nombreHijo: 'Mateo' },
      { materiaSugerida: 'Matemáticas' },
      { gradoEscolar: '7' },
      { gradoEscolar: 'secundaria' },
    ]) {
      const respuesta = await analizar(app, token, campos);
      assert.equal(respuesta.status, 422, JSON.stringify(campos));
      assert.equal(respuesta.body.error.code, 'DATOS_INVALIDOS');
    }
  });

  test('exige la foto y un formato de imagen válido', async () => {
    const { app } = crearEntorno();
    const { token } = await registrarPadre(app);

    const sinFoto = await conToken(request(app).post('/api/tareas/analizar'), token)
      .field('gradoEscolar', '2');
    assert.equal(sinFoto.status, 422);
    assert.equal(sinFoto.body.error.code, 'IMAGEN_REQUERIDA');

    const gif = await conToken(request(app).post('/api/tareas/analizar'), token)
      .attach('imagen', Buffer.from('GIF89a'), { filename: 'x.gif', contentType: 'image/gif' });
    assert.equal(gif.status, 415);
    assert.equal(gif.body.error.code, 'FORMATO_IMAGEN_INVALIDO');
  });

  test('gratuito: el 3er análisis del día responde LIMITE_DIARIO sin llamar a la IA', async () => {
    const { app, llamadasIA } = crearEntorno();
    const { token } = await registrarPadre(app);

    assert.equal((await analizar(app, token)).status, 201);
    assert.equal((await analizar(app, token)).status, 201);
    const tercero = await analizar(app, token);

    assert.equal(tercero.status, 429);
    assert.equal(tercero.body.error.code, 'LIMITE_DIARIO');
    assert.equal(tercero.body.error.details.usadosHoy, 2);
    assert.equal(tercero.body.error.details.limite, 2);
    assert.ok(Date.parse(tercero.body.error.details.reiniciaEn) > Date.now());
    assert.equal(llamadasIA.length, 2);
  });

  test('premium: el 11° análisis del día responde LIMITE_DIARIO', async () => {
    const { app, repositorios } = crearEntorno();
    const { token, padreId } = await registrarPadre(app);
    await hacerPremium(repositorios, padreId);

    for (let i = 1; i <= 10; i += 1) {
      const respuesta = await analizar(app, token);
      assert.equal(respuesta.status, 201, `análisis ${i}`);
    }
    const onceavo = await analizar(app, token);
    assert.equal(onceavo.status, 429);
    assert.equal(onceavo.body.error.code, 'LIMITE_DIARIO');
    assert.equal(onceavo.body.error.details.limite, 10);
  });

  test('un premium vencido vuelve al límite gratuito', async () => {
    const { app, repositorios } = crearEntorno();
    const { token, padreId } = await registrarPadre(app);
    await hacerPremium(repositorios, padreId, { vence: new Date(Date.now() - 1000) });

    await analizar(app, token);
    await analizar(app, token);
    const tercero = await analizar(app, token);
    assert.equal(tercero.status, 429);
    assert.equal(tercero.body.error.details.limite, 2);
  });

  test('el cupo se reinicia a medianoche de la Ciudad de México', async () => {
    let ahora = new Date('2026-11-18T05:30:00Z'); // 23:30 del 17 en CDMX
    const { app } = crearEntorno({ reloj: () => ahora });
    const { token } = await registrarPadre(app);

    await analizar(app, token);
    await analizar(app, token);
    const bloqueado = await analizar(app, token);
    assert.equal(bloqueado.status, 429);
    assert.equal(bloqueado.body.error.details.reiniciaEn, '2026-11-18T06:00:00.000Z');

    ahora = new Date('2026-11-18T06:00:01Z'); // 00:00 del 18 en CDMX
    assert.equal((await analizar(app, token)).status, 201);
  });

  test('si la IA falla, responde un error claro y no gasta el análisis', async () => {
    const { app } = crearEntorno({
      respuestasIA: [new AppError('No pudimos analizar la foto.', { status: 502, code: 'IA_NO_DISPONIBLE' })],
    });
    const { token } = await registrarPadre(app);

    const respuesta = await analizar(app, token);
    assert.equal(respuesta.status, 502);
    assert.equal(respuesta.body.error.code, 'IA_NO_DISPONIBLE');

    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 0);
  });

  test('si la IA devuelve JSON roto dos veces, responde 502 y no gasta el análisis', async () => {
    const { app, llamadasIA } = crearEntorno({ respuestasIA: ['esto no es json', '{"roto": '] });
    const { token } = await registrarPadre(app);

    const respuesta = await analizar(app, token);
    assert.equal(respuesta.status, 502);
    assert.equal(respuesta.body.error.code, 'RESPUESTA_IA_INVALIDA');
    assert.equal(llamadasIA.length, 2);

    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 0);
  });

  test('una fuga de respuesta se reintenta una vez con instrucción estricta', async () => {
    const conFuga = crearGuiaValida({ paraElNino: 'La respuesta es 85, ¡bien hecho!' });
    const { app, llamadasIA } = crearEntorno({ respuestasIA: [JSON.stringify(conFuga)] });
    const { token } = await registrarPadre(app);

    const respuesta = await analizar(app, token);
    assert.equal(respuesta.status, 201);
    assert.equal(llamadasIA.length, 2);
    assert.doesNotMatch(llamadasIA[0].systemPrompt, /RESPUESTA ANTERIOR FUE RECHAZADA/);
    assert.match(llamadasIA[1].systemPrompt, /RESPUESTA ANTERIOR FUE RECHAZADA/);
    assert.equal(respuesta.body.suscripcion.usadosHoy, 1);
  });

  test('si la fuga se repite, responde 502 RESPUESTA_IA_NO_PERMITIDA sin cobrar', async () => {
    const conFuga = JSON.stringify(crearGuiaValida({ mensaje: 'El resultado es 85.' }));
    const { app, repositorios } = crearEntorno({ respuestasIA: [conFuga, conFuga] });
    const { token, padreId } = await registrarPadre(app);

    const respuesta = await analizar(app, token);
    assert.equal(respuesta.status, 502);
    assert.equal(respuesta.body.error.code, 'RESPUESTA_IA_NO_PERMITIDA');
    assert.equal(JSON.stringify(respuesta.body).includes('85'), false);

    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 0);
    assert.equal(await repositorios.consultaRepository.contarPorPadre(padreId), 0);
  });

  test('fuera de alcance: responde 200 con un aviso amable, no gasta cupo ni se guarda', async () => {
    const { app, repositorios } = crearEntorno({
      respuestasIA: [JSON.stringify(RESULTADO_FUERA_DE_ALCANCE)],
    });
    const { token, padreId } = await registrarPadre(app);
    await hacerPremium(repositorios, padreId);

    const respuesta = await analizar(app, token, { gradoEscolar: '3' });
    assert.equal(respuesta.status, 200);
    assert.equal(respuesta.body.tarea.fueraDeAlcance, true);
    assert.equal(respuesta.body.tarea.id, null);
    assert.match(respuesta.body.tarea.mensaje, /Matemáticas/);
    assert.deepEqual(respuesta.body.tarea.ejercicios, []);
    assert.equal(respuesta.body.suscripcion.usadosHoy, 0);

    const historial = await conToken(request(app).get('/api/tareas'), token);
    assert.equal(historial.status, 200);
    assert.equal(historial.body.tareas.length, 0);
  });

  test('si la IA marca en alcance una tarea de otra materia, el servidor la trata como fuera de alcance', async () => {
    const otraMateria = crearGuiaValida({ materia: 'Ciencias Naturales' });
    const { app } = crearEntorno({ respuestasIA: [JSON.stringify(otraMateria)] });
    const { token } = await registrarPadre(app);

    const respuesta = await analizar(app, token);
    assert.equal(respuesta.status, 200);
    assert.equal(respuesta.body.tarea.fueraDeAlcance, true);
    assert.equal(respuesta.body.suscripcion.usadosHoy, 0);
  });

  test('tope de fuera de alcance: la 6ª del día responde LIMITE_FUERA_DE_ALCANCE y cuenta como análisis', async () => {
    const fuera = JSON.stringify(RESULTADO_FUERA_DE_ALCANCE);
    const { app } = crearEntorno({ respuestasIA: Array(6).fill(fuera) });
    const { token } = await registrarPadre(app);

    for (let i = 1; i <= 5; i += 1) {
      const respuesta = await analizar(app, token);
      assert.equal(respuesta.status, 200, `fuera de alcance ${i}`);
      assert.equal(respuesta.body.suscripcion.usadosHoy, 0);
    }

    const sexta = await analizar(app, token);
    assert.equal(sexta.status, 429);
    assert.equal(sexta.body.error.code, 'LIMITE_FUERA_DE_ALCANCE');
    assert.equal(sexta.body.error.details.limite, 5);
    assert.equal(sexta.body.error.details.fueraDeAlcanceHoy, 5);
    assert.equal(sexta.body.error.details.contadoComoAnalisis, true);
    assert.match(sexta.body.error.message, /matemáticas/i);

    const resumen = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(resumen.body.resumen.usadosHoy, 1);
    assert.equal(resumen.body.resumen.fueraDeAlcanceHoy, 5);
    assert.equal(resumen.body.resumen.limiteFueraDeAlcance, 5);

    // Una tarea de matemáticas sigue funcionando con el cupo restante.
    const valida = await analizar(app, token);
    assert.equal(valida.status, 201);
    assert.equal(valida.body.suscripcion.usadosHoy, 2);
  });

  test('el tope de fuera de alcance es configurable (MAX_FUERA_DE_ALCANCE_DIARIO)', async () => {
    const fuera = JSON.stringify(RESULTADO_FUERA_DE_ALCANCE);
    const { app } = crearEntorno({
      respuestasIA: [fuera, fuera],
      env: { MAX_FUERA_DE_ALCANCE_DIARIO: 1 },
    });
    const { token } = await registrarPadre(app);

    assert.equal((await analizar(app, token)).status, 200);
    const segunda = await analizar(app, token);
    assert.equal(segunda.status, 429);
    assert.equal(segunda.body.error.details.limite, 1);
  });

  test('fuera de alcance tampoco cuenta para el límite: tras dos avisos aún hay 2 análisis', async () => {
    const fuera = JSON.stringify(RESULTADO_FUERA_DE_ALCANCE);
    const { app } = crearEntorno({ respuestasIA: [fuera, fuera] });
    const { token } = await registrarPadre(app);

    assert.equal((await analizar(app, token)).status, 200);
    assert.equal((await analizar(app, token)).status, 200);
    assert.equal((await analizar(app, token)).status, 201);
    assert.equal((await analizar(app, token)).status, 201);
    assert.equal((await analizar(app, token)).status, 429);
  });

  test('la imagen nunca se guarda: la consulta solo tiene el resultado pedagógico', async () => {
    const { app, repositorios } = crearEntorno();
    const { token, padreId } = await registrarPadre(app);
    await analizar(app, token, { gradoEscolar: '4' });

    const [consulta] = await repositorios.consultaRepository.listarPorPadre(padreId);
    const texto = JSON.stringify(consulta);
    assert.equal(/imagen|buffer|nombreHijo|edad/i.test(Object.keys(consulta).join(',')), false);
    assert.equal(texto.includes(fotoJpeg.toString('base64').slice(0, 40)), false);
  });
});

describe('Borrar guías', () => {
  test('DELETE /tareas/:id borra solo la guía del dueño', async () => {
    const { app, repositorios } = crearEntorno();
    const duena = await registrarPadre(app);
    await hacerPremium(repositorios, duena.padreId);
    const otro = await registrarPadre(app);

    const guia = (await analizar(app, duena.token)).body.tarea;

    const ajeno = await conToken(request(app).delete(`/api/tareas/${guia.id}`), otro.token);
    assert.equal(ajeno.status, 404);
    assert.equal(await repositorios.consultaRepository.contarPorPadre(duena.padreId), 1);

    const sinToken = await request(app).delete(`/api/tareas/${guia.id}`);
    assert.equal(sinToken.status, 401);

    const propio = await conToken(request(app).delete(`/api/tareas/${guia.id}`), duena.token);
    assert.equal(propio.status, 200);
    assert.equal(propio.body.eliminadas, 1);

    const otraVez = await conToken(request(app).delete(`/api/tareas/${guia.id}`), duena.token);
    assert.equal(otraVez.status, 404);

    const idInvalido = await conToken(request(app).delete('/api/tareas/no-es-id'), duena.token);
    assert.equal(idInvalido.status, 404);

    const lista = await conToken(request(app).get('/api/tareas'), duena.token);
    assert.equal(lista.body.tareas.length, 0);
  });

  test('DELETE /tareas borra todo el historial del dueño y no el de otros', async () => {
    const { app, repositorios } = crearEntorno();
    const duena = await registrarPadre(app);
    await hacerPremium(repositorios, duena.padreId);
    const otro = await registrarPadre(app);
    await hacerPremium(repositorios, otro.padreId);

    await analizar(app, duena.token);
    await analizar(app, duena.token);
    await analizar(app, otro.token);

    const respuesta = await conToken(request(app).delete('/api/tareas'), duena.token);
    assert.equal(respuesta.status, 200);
    assert.equal(respuesta.body.eliminadas, 2);
    assert.equal(await repositorios.consultaRepository.contarPorPadre(duena.padreId), 0);
    assert.equal(await repositorios.consultaRepository.contarPorPadre(otro.padreId), 1);
  });

  test('un papá gratuito también puede borrar sus guías (son sus datos)', async () => {
    const { app, repositorios } = crearEntorno();
    const { token, padreId } = await registrarPadre(app);
    await analizar(app, token);

    const respuesta = await conToken(request(app).delete('/api/tareas'), token);
    assert.equal(respuesta.status, 200);
    assert.equal(respuesta.body.eliminadas, 1);
    assert.equal(await repositorios.consultaRepository.contarPorPadre(padreId), 0);
  });
});

describe('Resumen e historial', () => {
  test('GET /resumen devuelve plan, usadosHoy, limiteDiario y restantes', async () => {
    const { app } = crearEntorno();
    const { token } = await registrarPadre(app, { nombre: 'Laura' });
    await analizar(app, token);

    const respuesta = await conToken(request(app).get('/api/resumen'), token);
    assert.equal(respuesta.status, 200);
    const { resumen } = respuesta.body;
    assert.equal(resumen.nombrePadre, 'Laura');
    assert.equal(resumen.plan, 'GRATUITO');
    assert.equal(resumen.usadosHoy, 1);
    assert.equal(resumen.limiteDiario, 2);
    assert.equal(resumen.restantes, 1);
    assert.ok(resumen.reiniciaEn);
  });

  test('gratuito: el historial responde 403 PREMIUM_REQUERIDO', async () => {
    const { app } = crearEntorno();
    const { token } = await registrarPadre(app);
    const analisis = await analizar(app, token);

    const lista = await conToken(request(app).get('/api/tareas'), token);
    assert.equal(lista.status, 403);
    assert.equal(lista.body.error.code, 'PREMIUM_REQUERIDO');

    const detalle = await conToken(
      request(app).get(`/api/tareas/${analisis.body.tarea.id}`),
      token,
    );
    assert.equal(detalle.status, 403);
  });

  test('premium: lee su historial y no el de otros papás', async () => {
    const { app, repositorios } = crearEntorno();
    const premium = await registrarPadre(app);
    await hacerPremium(repositorios, premium.padreId);
    const otro = await registrarPadre(app);
    await hacerPremium(repositorios, otro.padreId);

    const propia = await analizar(app, premium.token);
    const ajena = await analizar(app, otro.token);

    const lista = await conToken(request(app).get('/api/tareas'), premium.token);
    assert.equal(lista.status, 200);
    assert.equal(lista.body.tareas.length, 1);
    assert.equal(lista.body.tareas[0].id, propia.body.tarea.id);

    const detalle = await conToken(
      request(app).get(`/api/tareas/${propia.body.tarea.id}`),
      premium.token,
    );
    assert.equal(detalle.status, 200);

    const deOtro = await conToken(
      request(app).get(`/api/tareas/${ajena.body.tarea.id}`),
      premium.token,
    );
    assert.equal(deOtro.status, 404);

    const idInvalido = await conToken(request(app).get('/api/tareas/no-es-un-id'), premium.token);
    assert.equal(idInvalido.status, 404);
  });
});
