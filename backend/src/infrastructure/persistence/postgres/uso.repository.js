function formatearDia(dia) {
  if (dia instanceof Date) {
    return dia.toISOString().slice(0, 10);
  }
  return String(dia).slice(0, 10);
}

function mapearUso(fila) {
  if (!fila) return null;
  return {
    padreId: String(fila.padre_id),
    dia: formatearDia(fila.dia),
    contador: Number(fila.contador ?? 0),
    fueraDeAlcance: Number(fila.fuera_de_alcance ?? 0),
  };
}

export function crearUsoRepository(pool) {
  return {
    async reservar({ padreId, dia, limite }) {
      const id = String(padreId);
      if (limite <= 0) {
        const actual = await this.obtener({ padreId: id, dia });
        return { permitido: false, contador: actual?.contador ?? 0 };
      }

      const { rows } = await pool.query(
        `INSERT INTO uso_diario (padre_id, dia, contador)
         VALUES ($1, $2, 1)
         ON CONFLICT (padre_id, dia) DO UPDATE
           SET contador = uso_diario.contador + 1
           WHERE uso_diario.contador < $3
         RETURNING contador`,
        [id, dia, limite],
      );

      if (rows.length > 0) {
        return { permitido: true, contador: Number(rows[0].contador) };
      }

      const actual = await this.obtener({ padreId: id, dia });
      return { permitido: false, contador: actual?.contador ?? limite };
    },

    async liberar({ padreId, dia }) {
      await pool.query(
        `UPDATE uso_diario
         SET contador = contador - 1
         WHERE padre_id = $1 AND dia = $2 AND contador > 0`,
        [String(padreId), dia],
      );
    },

    async registrarFueraDeAlcance({ padreId, dia, limite }) {
      const id = String(padreId);
      if (limite <= 0) {
        const actual = await this.obtener({ padreId: id, dia });
        return { permitido: false, contador: actual?.fueraDeAlcance ?? 0 };
      }

      const { rows } = await pool.query(
        `INSERT INTO uso_diario (padre_id, dia, fuera_de_alcance)
         VALUES ($1, $2, 1)
         ON CONFLICT (padre_id, dia) DO UPDATE
           SET fuera_de_alcance = uso_diario.fuera_de_alcance + 1
           WHERE uso_diario.fuera_de_alcance < $3
         RETURNING fuera_de_alcance`,
        [id, dia, limite],
      );

      if (rows.length > 0) {
        return { permitido: true, contador: Number(rows[0].fuera_de_alcance) };
      }

      const actual = await this.obtener({ padreId: id, dia });
      return { permitido: false, contador: actual?.fueraDeAlcance ?? limite };
    },

    async obtener({ padreId, dia }) {
      const { rows } = await pool.query(
        `SELECT padre_id, dia, contador, fuera_de_alcance
         FROM uso_diario
         WHERE padre_id = $1 AND dia = $2`,
        [String(padreId), dia],
      );
      return mapearUso(rows[0]);
    },
  };
}
