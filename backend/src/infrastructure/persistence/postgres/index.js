import { crearConsultaRepository } from './consulta.repository.js';
import { crearPadreRepository } from './padre.repository.js';
import { crearSuscripcionRepository } from './suscripcion.repository.js';
import { crearUsoRepository } from './uso.repository.js';

export function crearRepositoriosPostgres(pool) {
  return {
    padreRepository: crearPadreRepository(pool),
    suscripcionRepository: crearSuscripcionRepository(pool),
    usoRepository: crearUsoRepository(pool),
    consultaRepository: crearConsultaRepository(pool),
  };
}
