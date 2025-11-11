import { getConfig } from "@ingestro/config";
import "dotenv/config";
import { buildApp } from "./app.js";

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
