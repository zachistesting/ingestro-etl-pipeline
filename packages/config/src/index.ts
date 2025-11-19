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
  endpoint?: string;
  credentials?: {
    accessKeyId: string;
    secretAccessKey: string;
  };
};

export function getAWSConfig(): AWSConfig {
  const config = getConfig();

  const stage = process.env.STAGE || "local";
  const endpoint =
    stage === "local" ? process.env.AWS_ENDPOINT_URL || config.AWS_ENDPOINT : config.AWS_ENDPOINT;

  const awsConfig: AWSConfig = {
    region: config.AWS_REGION,
  };

  if (endpoint) {
    awsConfig.endpoint = endpoint;
  }

  // Only use explicit credentials for local stage (LocalStack), and never in Lambda
  // Lambda functions should always use IAM roles for authentication
  const isLambda = !!process.env.AWS_LAMBDA_FUNCTION_NAME;
  if (!isLambda && stage === "local" && config.AWS_ACCESS_KEY_ID && config.AWS_SECRET_ACCESS_KEY) {
    awsConfig.credentials = {
      accessKeyId: config.AWS_ACCESS_KEY_ID,
      secretAccessKey: config.AWS_SECRET_ACCESS_KEY,
    };
  }

  return awsConfig;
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
