import { S3Service, createS3Client } from "@ingestro/aws";
import type { FastifyInstance, FastifyPluginAsync } from "fastify";
import type { Sql } from "postgres";
import { PostgresUploadRepository } from "../repositories/uploadRepository.js";
import { UploadService } from "../services/uploadService.js";

const uploadRoutes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  const s3Service = new S3Service(createS3Client());
  const repository = new PostgresUploadRepository(fastify.pg as Sql);
  const uploadService = new UploadService(s3Service, repository, fastify.config.S3_BUCKET_NAME);

  fastify.decorate("uploadService", uploadService);

  fastify.post(
    "/upload",
    {
      schema: {
        body: {
          type: "object",
          required: ["fileName", "customerId", "contentType"],
          properties: {
            fileName: { type: "string" },
            customerId: { type: "string" },
            contentType: {
              type: "string",
              enum: ["application/json", "text/csv"],
            },
          },
        },
      },
    },
    async (request) => {
      const { fileName, customerId, contentType } = request.body as {
        fileName: string;
        customerId: string;
        contentType: string;
      };

      return await fastify.uploadService.createUploadUrl({
        fileName,
        customerId,
        contentType,
      });
    },
  );

  fastify.get("/upload/:uploadId/status", async (request, reply) => {
    const { uploadId } = request.params as { uploadId: string };

    const status = await fastify.uploadService.getUploadStatus(uploadId);
    if (!status) {
      return reply.code(404).send({ error: "Upload not found" });
    }

    return status;
  });
};

export default uploadRoutes;
