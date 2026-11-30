const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const COLUMNAS = `
  id,
  padre_id,
  grado_escolar,
  mensaje,
  materia,
  tema,
  grado_estimado,
  para_el_papa,
  ejemplo_parecido,
  ejercicios,
  para_el_nino,
  estado,
  modelo_ia,
  duracion_ms,
  creado_en
`;

function mapearConsulta(fila) {
  if (!fila) return null;
  return {
    _id: String(fila.id),
    padreId: String(fila.padre_id),
    gradoEscolar: fila.grado_escolar ?? '',
    mensaje: fila.mensaje ?? '',
    materia: fila.materia ?? '',
    tema: fila.tema ?? '',
    gradoEstimado: fila.grado_estimado ?? '',
    paraElPapa: fila.para_el_papa ?? {
      queEstaAprendiendo: '',
      comoLoEnsenaLaEscuela: '',
      erroresComunes: [],
    },
    ejemploParecido: fila.ejemplo_parecido ?? {
      planteamiento: '',
      pasos: [],
    },
    ejercicios: Array.isArray(fila.ejercicios) ? fila.ejercicios : [],
    paraElNino: fila.para_el_nino ?? '',
    estado: fila.estado ?? 'COMPLETADA',
    modeloIA: fila.modelo_ia ?? '',
    duracionMs: Number(fila.duracion_ms ?? 0),
    creadoEn: fila.creado_en ? new Date(fila.creado_en) : new Date(),
  };
}

export function crearConsultaRepository(pool) {
  return {
    async crear(datos) {
      const { rows } = await pool.query(
        `INSERT INTO consultas (
           padre_id,
           grado_escolar,
           mensaje,
           materia,
           tema,
           grado_estimado,
           para_el_papa,
           ejemplo_parecido,
           ejercicios,
           para_el_nino,
           estado,
           modelo_ia,
           duracion_ms
         )
         VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb, $8::jsonb, $9::jsonb, $10, $11, $12, $13)
         RETURNING ${COLUMNAS}`,
        [
          String(datos.padreId),
          datos.gradoEscolar ?? '',
          datos.mensaje ?? '',
          datos.materia,
          datos.tema ?? '',
          datos.gradoEstimado ?? '',
          JSON.stringify(datos.paraElPapa ?? {}),
          JSON.stringify(datos.ejemploParecido ?? {}),
          JSON.stringify(datos.ejercicios ?? []),
          datos.paraElNino ?? '',
          datos.estado ?? 'COMPLETADA',
          datos.modeloIA ?? '',
          datos.duracionMs ?? 0,
        ],
      );
      return mapearConsulta(rows[0]);
    },

    async listarPorPadre(padreId, { limite = 50, salto = 0 } = {}) {
      if (!UUID_REGEX.test(String(padreId))) return [];
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS}
         FROM consultas
         WHERE padre_id = $1
         ORDER BY creado_en DESC
         LIMIT $2 OFFSET $3`,
        [String(padreId), Math.min(limite, 100), salto],
      );
      return rows.map(mapearConsulta);
    },

    async buscarPorIdYPadre(consultaId, padreId) {
      if (!UUID_REGEX.test(String(consultaId)) || !UUID_REGEX.test(String(padreId))) {
        return null;
      }
      const { rows } = await pool.query(
        `SELECT ${COLUMNAS}
         FROM consultas
         WHERE id = $1 AND padre_id = $2`,
        [String(consultaId), String(padreId)],
      );
      return mapearConsulta(rows[0]);
    },

    async contarPorPadre(padreId) {
      if (!UUID_REGEX.test(String(padreId))) return 0;
      const { rows } = await pool.query(
        'SELECT COUNT(*)::int AS total FROM consultas WHERE padre_id = $1',
        [String(padreId)],
      );
      return rows[0]?.total ?? 0;
    },

    async eliminarPorIdYPadre(consultaId, padreId) {
      if (!UUID_REGEX.test(String(consultaId)) || !UUID_REGEX.test(String(padreId))) {
        return 0;
      }
      const { rowCount } = await pool.query(
        'DELETE FROM consultas WHERE id = $1 AND padre_id = $2',
        [String(consultaId), String(padreId)],
      );
      return rowCount ?? 0;
    },

    async eliminarPorPadre(padreId) {
      if (!UUID_REGEX.test(String(padreId))) return 0;
      const { rowCount } = await pool.query(
        'DELETE FROM consultas WHERE padre_id = $1',
        [String(padreId)],
      );
      return rowCount ?? 0;
    },
  };
}
