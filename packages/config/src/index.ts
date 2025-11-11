import { type EnvConfig, envSchema, fastifyEnvSchema } from "./schema.js";

export function getConfig(): EnvConfig {
  return envSchema.parse(process.env);
}

export type PostgresConfig = {
  host: string;
  port: number;
  database: string;
  user: string;
  password: string;
};

export type AWSConfig = {
  region: string;
  endpoint: string;
  credentials: {
    accessKeyId: string;
    secretAccessKey: string;
  };
};

export function getAWSConfig(): AWSConfig {
  const config = getConfig();
  // Prefer AWS_ENDPOINT_URL (provided by LocalStack) over AWS_ENDPOINT
  const endpoint = process.env.AWS_ENDPOINT_URL || config.AWS_ENDPOINT;
  return {
    region: config.AWS_REGION,
    endpoint,
    credentials: {
      accessKeyId: config.AWS_ACCESS_KEY_ID,
      secretAccessKey: config.AWS_SECRET_ACCESS_KEY,
    },
  };
}

export function getPostgresConfig(): PostgresConfig {
  const config = getConfig();
  return {
    host: config.POSTGRES_HOST,
    port: config.POSTGRES_PORT,
    database: config.POSTGRES_DB,
    user: config.POSTGRES_USER,
    password: config.POSTGRES_PASSWORD,
  };
}

export { envSchema, fastifyEnvSchema, type EnvConfig };
