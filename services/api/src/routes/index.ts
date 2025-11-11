import type { FastifyInstance, FastifyPluginAsync } from "fastify";
import healthRoutes from "./health.js";
import recordsRoutes from "./recordsRoutes.js";
import uploadRoutes from "./uploadRoutes.js";

const routes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  await fastify.register(healthRoutes);
  await fastify.register(uploadRoutes);
  await fastify.register(recordsRoutes);
};

export default routes;
