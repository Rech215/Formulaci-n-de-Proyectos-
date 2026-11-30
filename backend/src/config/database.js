import mongoose from 'mongoose';
import pg from 'pg';

import { env } from './env.js';

const { Pool } = pg;

export let pool = null;

export function obtenerPool(connectionString = env.DATABASE_URL) {
  if (!connectionString) return null;
  if (!pool) {
    pool = new Pool({
      connectionString,
      ssl: { rejectUnauthorized: false },
    });
  }
  return pool;
}

/**
 * Conexión a la base de datos (PostgreSQL si existe DATABASE_URL, o MongoDB).
 *
 * La URI se registra sin credenciales para evitar filtrar secretos en logs.
 */
export async function conectarBaseDeDatos(uri, logger) {
  if (env.DATABASE_URL) {
    const pgPool = obtenerPool(env.DATABASE_URL);
    await pgPool.query('SELECT 1');
    const destino = env.DATABASE_URL.replace(/\/\/[^@]+@/, '//***@');
    logger.info({ destino }, 'Conexión a PostgreSQL establecida');

    pgPool.on('error', (error) => {
      logger.error({ error: error.message }, 'Error de conexión con PostgreSQL');
    });

    return pgPool;
  }

  mongoose.set('strictQuery', true);

  await mongoose.connect(uri, {
    serverSelectionTimeoutMS: 10000,
  });

  const destino = uri.replace(/\/\/[^@]+@/, '//***@');
  logger.info({ destino }, 'Conexión a MongoDB establecida');

  mongoose.connection.on('error', (error) => {
    logger.error({ error: error.message }, 'Error de conexión con MongoDB');
  });

  return mongoose.connection;
}

export async function desconectarBaseDeDatos(logger) {
  if (pool) {
    await pool.end();
    pool = null;
    logger.info('Conexión a PostgreSQL cerrada');
    return;
  }
  await mongoose.disconnect();
  logger.info('Conexión a MongoDB cerrada');
}
