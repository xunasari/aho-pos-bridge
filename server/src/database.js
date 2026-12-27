import dotenv from 'dotenv';
import pg from 'pg';

dotenv.config();

const { Pool } = pg;

export function resolveDbSchema(env = process.env) {
  const configured = env.DB_SCHEMA?.trim();
  const schema = configured || (env.DATABASE_URL?.trim() ? 'pos' : 'public');
  if (!/^[a-zA-Z_][a-zA-Z0-9_]*$/.test(schema)) {
    throw new Error(`Invalid DB_SCHEMA identifier: "${schema}"`);
  }
  return schema;
}

export function buildDbConfigFromEnv(env = process.env) {
  const databaseUrl = env.DATABASE_URL?.trim();
  const sslMode = (env.PGSSLMODE || '').trim().toLowerCase();
  const dbSsl = (env.DATABASE_SSL || '').trim().toLowerCase();

  if (databaseUrl) {
    const lowerUrl = databaseUrl.toLowerCase();
    const isLocalHost =
      lowerUrl.includes('localhost') || lowerUrl.includes('127.0.0.1');
    const explicitDisable =
      sslMode === 'disable' ||
      dbSsl === 'false' ||
      lowerUrl.includes('sslmode=disable');
    const explicitRequire =
      sslMode === 'require' ||
      dbSsl === 'true' ||
      lowerUrl.includes('sslmode=require') ||
      lowerUrl.includes('supabase.') ||
      lowerUrl.includes('render.com');

    const useSsl = !explicitDisable && (explicitRequire || !isLocalHost);

    return {
      connectionString: databaseUrl,
      ssl: useSsl ? { rejectUnauthorized: false } : undefined,
      max: Number(env.PG_POOL_MAX || 15),
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: Number(env.PG_CONNECT_TIMEOUT_MS || 10000),
    };
  }

  const useLocalSsl = sslMode === 'require' || dbSsl === 'true';
  return {
    host: env.DB_HOST || env.PGHOST || '127.0.0.1',
    port: Number(env.DB_PORT || env.PGPORT || 5432),
    database: env.DB_NAME || env.PGDATABASE,
    user: env.DB_USER || env.PGUSER,
    password: env.DB_PASSWORD || env.PGPASSWORD,
    ssl: useLocalSsl ? { rejectUnauthorized: false } : undefined,
    max: Number(env.PG_POOL_MAX || 20),
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: Number(env.PG_CONNECT_TIMEOUT_MS || 5000),
  };
}

export const db = new Pool(buildDbConfigFromEnv());

db.on('error', (error) => {
  console.error('PostgreSQL pool error:', error);
});
