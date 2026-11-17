import assert from 'node:assert/strict';
import test from 'node:test';

import {
  diaActual,
  limiteDiarioDelPlan,
  planEfectivo,
  reiniciaEn,
} from '../src/domain/suscripcion.js';

test('el día de uso se calcula con la hora de la Ciudad de México', () => {
  // 23:30 del 17 de noviembre en CDMX (UTC-6).
  assert.equal(diaActual(new Date('2026-11-18T05:30:00Z')), '2026-11-17');
  // 00:00 del 18 en CDMX.
  assert.equal(diaActual(new Date('2026-11-18T06:00:00Z')), '2026-11-18');
});

test('reiniciaEn apunta a la siguiente medianoche de CDMX', () => {
  assert.equal(
    reiniciaEn(new Date('2026-11-17T18:00:00Z')).toISOString(),
    '2026-11-18T06:00:00.000Z',
  );
  assert.equal(
    reiniciaEn(new Date('2026-12-31T23:00:00Z')).toISOString(),
    '2027-01-01T06:00:00.000Z',
  );
});

test('límites diarios: 2 gratuito y 10 Premium', () => {
  assert.equal(limiteDiarioDelPlan('GRATUITO'), 2);
  assert.equal(limiteDiarioDelPlan('PREMIUM'), 10);
  assert.equal(limiteDiarioDelPlan('DESCONOCIDO'), 2);
});

test('un Premium vencido o expirado cuenta como gratuito', () => {
  const ahora = new Date('2026-11-17T12:00:00Z');
  assert.equal(planEfectivo({ plan: 'PREMIUM', estado: 'ACTIVA', fechaRenovacion: null }, ahora), 'PREMIUM');
  assert.equal(planEfectivo({ plan: 'PREMIUM', estado: 'ACTIVA', fechaRenovacion: '2026-11-01' }, ahora), 'GRATUITO');
  assert.equal(planEfectivo({ plan: 'PREMIUM', estado: 'EXPIRADA' }, ahora), 'GRATUITO');
  assert.equal(planEfectivo(null, ahora), 'GRATUITO');
});
