import type { FastifyInstance, FastifyPluginAsync } from "fastify";
import type { Sql } from "postgres";
import { PostgresRecordsRepository } from "../repositories/recordsRepository.js";

const recordsRoutes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  const repository = new PostgresRecordsRepository(fastify.pg as Sql);

  fastify.get("/records", async (request) => {
    const query = request.query as {
      customerId?: string;
      startDate?: string;
      endDate?: string;
      s3Key?: string;
      page?: string;
      limit?: string;
      sortBy?: string;
      sortOrder?: "asc" | "desc";
    };

    return await repository.findWithPagination({
      customerId: query.customerId,
      startDate: query.startDate,
      endDate: query.endDate,
      s3Key: query.s3Key,
      page: query.page ? Number.parseInt(query.page) : 1,
      limit: query.limit ? Number.parseInt(query.limit) : 50,
      sortBy: query.sortBy || "processed_at",
      sortOrder: query.sortOrder || "desc",
    });
  });
};

export default recordsRoutes;
