import { getPostgresConfig } from "@ingestro/config";
import { createLogger } from "@ingestro/logger";
import createPostgres, { type Sql } from "postgres";

const logger = createLogger("api:database");

let postgresInstance: Sql | null = null;

export function initializeDatabase(): Sql {
  if (!postgresInstance) {
    const config = getPostgresConfig();
    logger.info({ host: config.host, database: config.database }, "Creating PostgreSQL connection");
    postgresInstance = createPostgres({
      ...config,
      ssl: { rejectUnauthorized: false }, // For dev - use proper CA cert for production
      max: 10,
      idle_timeout: 30,
      connect_timeout: 10,
      max_lifetime: 60 * 30,
      onnotice: () => {},
      connection: {
        application_name: "ingestro-api",
      },
      transform: {
        undefined: null,
      },
    });

    postgresInstance`SELECT 1`
      .then(() => {
        logger.info(
          { host: config.host, database: config.database },
          "PostgreSQL connection established",
        );
      })
      .catch((err) => {
        logger.error(
          { error: err, host: config.host, database: config.database },
          "Failed to connect to PostgreSQL",
        );
      });
  }
  return postgresInstance;
}
