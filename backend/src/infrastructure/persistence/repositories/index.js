/**
 * Punto único de acceso a datos.
 *
 * El resto del backend solo conoce estas interfaces (padre, suscripción, uso,
 * consulta). Para cambiar de motor de base de datos basta con escribir otra
 * función como `crearRepositoriosMongo` con los mismos métodos; ver también
 * `memoria.js`, que implementa el mismo contrato sin base de datos.
 */
import { crearConsultaRepository } from './consulta.repository.js';
import { crearPadreRepository } from './padre.repository.js';
import { crearSuscripcionRepository } from './suscripcion.repository.js';
import { crearUsoRepository } from './uso.repository.js';

export function crearRepositoriosMongo() {
  return {
    padreRepository: crearPadreRepository(),
    suscripcionRepository: crearSuscripcionRepository(),
    usoRepository: crearUsoRepository(),
    consultaRepository: crearConsultaRepository(),
  };
}
