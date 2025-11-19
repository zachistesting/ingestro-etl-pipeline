import { ListObjectsV2Command } from "@aws-sdk/client-s3";
import { createS3Client } from "@ingestro/aws";
import type { FastifyInstance, FastifyPluginAsync } from "fastify";

type HealthStatus = "ok" | "error";
type HealthCheckResult = {
  status: HealthStatus;
  error?: string;
};

function getErrorMessage(error: unknown): string {
  if (error instanceof Error) {
    return error.message;
  }
  return String(error);
}

function isLocalStackEndpoint(endpoint?: string): boolean {
  if (!endpoint) return false;
  return (
    endpoint.includes("localhost") ||
    endpoint.includes("127.0.0.1") ||
    endpoint.includes("localstack") ||
    endpoint.includes(":4566")
  );
}

async function checkDatabase(postgres: FastifyInstance["pg"]): Promise<HealthCheckResult> {
  try {
    await postgres`SELECT 1`;
    return { status: "ok" };
  } catch (error) {
    return { status: "error", error: getErrorMessage(error) };
  }
}

async function checkS3(bucketName: string, endpoint: string): Promise<HealthCheckResult> {
  const isLocalStack = isLocalStackEndpoint(endpoint);

  try {
    const s3Client = createS3Client();
    await s3Client.send(new ListObjectsV2Command({ Bucket: bucketName, MaxKeys: 0 }), {
      requestTimeout: 5000,
    });
    return { status: "ok" };
  } catch (error) {
    const err = error as { $metadata?: { httpStatusCode?: number } };
    const statusCode = err.$metadata?.httpStatusCode;
    const message = getErrorMessage(error);

    if (statusCode === 403) {
      const errorMsg = isLocalStack
        ? `Bucket '${bucketName}' may not exist (LocalStack returns 403 for missing buckets)`
        : `Access denied to bucket '${bucketName}'`;
      return { status: "error", error: errorMsg };
    }

    if (statusCode === 404) {
      return { status: "error", error: `Bucket '${bucketName}' does not exist` };
    }

    return { status: "error", error: message };
  }
}

function buildReadyResponse(
  checks: Record<string, HealthCheckResult>,
  logger: FastifyInstance["log"],
) {
  const services: Record<string, HealthStatus> = {};
  const errors: Record<string, string> = {};

  for (const [name, result] of Object.entries(checks)) {
    services[name] = result.status;
    if (result.error) {
      errors[name] = result.error;
      logger.error({ error: result.error }, `${name} health check failed`);
    }
  }

  const allHealthy = Object.values(services).every((status) => status === "ok");

  return {
    status: allHealthy ? "ready" : "not ready",
    timestamp: new Date().toISOString(),
    services,
    ...(Object.keys(errors).length > 0 && { errors }),
  };
}

const healthRoutes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  fastify.get("/health", async () => {
    return { status: "ok", timestamp: new Date().toISOString() };
  });

  fastify.get("/health/ready", async () => {
    const config = fastify.config;

    const [database, s3] = await Promise.all([
      checkDatabase(fastify.pg),
      checkS3(config.S3_BUCKET_NAME, config.AWS_ENDPOINT || ""),
    ]);

    return buildReadyResponse({ database, s3 }, fastify.log);
  });
};

export default healthRoutes;
