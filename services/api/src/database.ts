import { getPostgresConfig } from "@ingestro/config";
import { createLogger } from "@ingestro/logger";
import createPostgres from "postgres";

const logger = createLogger("api:database");

export const postgres = createPostgres({
  ...getPostgresConfig(),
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

postgres`SELECT 1`
  .then(() => {
    logger.info("PostgreSQL connection established");
  })
  .catch((err) => {
    logger.error({ error: err }, "Failed to connect to PostgreSQL");
  });
