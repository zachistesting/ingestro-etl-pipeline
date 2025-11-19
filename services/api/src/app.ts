import cors from "@fastify/cors";
import helmet from "@fastify/helmet";
import rateLimit from "@fastify/rate-limit";
import type { EnvConfig } from "@ingestro/config";
import { getLoggerConfig } from "@ingestro/logger";
import fastify, { type FastifyInstance } from "fastify";
import { initializeDatabase } from "./database.js";
import routes from "./routes/index.js";

export async function buildApp(config: EnvConfig): Promise<FastifyInstance> {
  const app = fastify({
    logger: getLoggerConfig(),
    bodyLimit: 1048576,
    requestTimeout: 30000,
  });

  app.decorate("config", config);

  // Security headers
  await app.register(helmet, {
    contentSecurityPolicy: {
      directives: {
        defaultSrc: ["'self'"],
        styleSrc: ["'self'", "'unsafe-inline'"],
        scriptSrc: ["'self'"],
        imgSrc: ["'self'", "data:", "https:"],
      },
    },
  });

  // Rate limiting
  await app.register(rateLimit, {
    max: 100, // 100 requests
    timeWindow: "1 minute", // per minute
  });

  // CORS - restrict origins in production
  await app.register(cors, {
    origin: config.CORS_ORIGIN === "*" ? true : config.CORS_ORIGIN.split(","),
    credentials: true,
  });

  // Decorate app with postgres connection (using postgres library)
  // Initialize database connection after config is loaded
  const postgres = initializeDatabase();
  app.decorate("pg", postgres);

  await app.register(routes);

  return app;
}
