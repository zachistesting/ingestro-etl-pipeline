import { z } from "zod";
import { zodToJsonSchema } from "zod-to-json-schema";

const appSchema = z.object({
  NODE_ENV: z.enum(["development", "production", "test"]).default("development"),
  PORT: z.coerce.number().default(3000),
  LOG_LEVEL: z.string().default("info"),
});

const corsSchema = z.object({
  CORS_ORIGIN: z.string().default("*"),
});

const postgresSchema = z.object({
  POSTGRES_HOST: z.string().default("localhost"),
  POSTGRES_PORT: z.coerce.number().default(5432),
  POSTGRES_DB: z.string().default("ingestro"),
  POSTGRES_USER: z.string().default("postgres"),
  POSTGRES_PASSWORD: z.string().default("postgres"),
});

const awsSchema = z.object({
  AWS_REGION: z.string().default("eu-central-1"),
  AWS_ENDPOINT: z.string().default("http://localhost:4566"),
  AWS_ACCESS_KEY_ID: z.string().default("test"),
  AWS_SECRET_ACCESS_KEY: z.string().default("test"),
  S3_BUCKET_NAME: z.string().default("ingestro-bucket"),
  STEP_FUNCTION_ARN: z.string().optional(),
});

export const envSchema = z.object({
  ...appSchema.shape,
  ...corsSchema.shape,
  ...postgresSchema.shape,
  ...awsSchema.shape,
});

export type EnvConfig = z.infer<typeof envSchema>;

export const fastifyEnvSchema = {
  ...zodToJsonSchema(envSchema, { target: "jsonSchema7" }),
  required: ["PORT", "NODE_ENV"],
};
