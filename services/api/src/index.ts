import { getConfig } from "@ingestro/config";
import { config as dotenvConfig } from "dotenv";
import { buildApp } from "./app.js";

import { dirname, join } from "node:path";
// Load stage-specific env file (.env.local or .env.dev)
// Path is relative to project root (../../ from services/api)
import { fileURLToPath } from "node:url";
const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
// From services/api/src, go up 3 levels to project root
const projectRoot = join(__dirname, "../../..");
const stage = process.env.STAGE || "local";
const envPath = join(projectRoot, `.env.${stage}`);
const result = dotenvConfig({ path: envPath });
if (result.error) {
  console.warn(`[API] Warning: Could not load ${envPath}:`, result.error.message);
} else if (result.parsed) {
  console.log(`[API] Loaded ${Object.keys(result.parsed).length} variables from ${envPath}`);
}

const start = async () => {
  try {
    const config = getConfig();
    const app = await buildApp(config);

    const port = config.PORT;
    const host = "0.0.0.0";

    await app.listen({ port, host });

    app.log.info(`Server listening on http://${host}:${port}`);

    // Graceful shutdown
    const shutdown = async (signal: string) => {
      app.log.info(`Received ${signal}, closing server...`);
      await app.close();
      process.exit(0);
    };

    process.once("SIGINT", () => shutdown("SIGINT"));
    process.once("SIGTERM", () => shutdown("SIGTERM"));
  } catch (error) {
    const errorMessage = error instanceof Error ? error.message : String(error);
    console.error("Error starting server:", errorMessage);
    process.exit(1);
  }
};

start();
