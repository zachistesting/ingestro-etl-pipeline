import type { EnvConfig } from "@ingestro/config";
import type { Sql } from "postgres";
import "fastify";
import type { UploadService } from "../services/uploadService.js";

declare module "fastify" {
  interface FastifyInstance {
    config: EnvConfig;
    uploadService: UploadService;
    pg: Sql;
  }
}
