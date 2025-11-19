import type { EnvConfig } from "@ingestro/config";
import fastify, { type FastifyInstance } from "fastify";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import uploadRoutes from "./uploadRoutes";

const { mockS3ClientSend, mockGetPresignedUploadUrl, mockGetObjectMetadata, mockPostgresQuery } =
  vi.hoisted(() => ({
    mockS3ClientSend: vi.fn(),
    mockGetPresignedUploadUrl: vi.fn(),
    mockGetObjectMetadata: vi.fn(),
    mockPostgresQuery: vi.fn(),
  }));

vi.mock("@ingestro/aws", () => ({
  S3Service: class {
    getPresignedUploadUrl = mockGetPresignedUploadUrl;
    getObjectMetadata = mockGetObjectMetadata;
  },
  createS3Client: vi.fn().mockImplementation(() => ({
    send: mockS3ClientSend,
  })),
}));

function createTestApp(): FastifyInstance {
  const app = fastify({
    logger: false,
  });

  const testConfig: EnvConfig = {
    NODE_ENV: "test",
    PORT: 3000,
    LOG_LEVEL: "info",
    CORS_ORIGIN: "*",
    POSTGRES_HOST: "localhost",
    POSTGRES_PORT: 5432,
    POSTGRES_DB: "test",
    POSTGRES_USER: "test",
    POSTGRES_PASSWORD: "test",
    AWS_REGION: "eu-central-1",
    AWS_ENDPOINT: "http://localhost:4566",
    AWS_ACCESS_KEY_ID: "test",
    AWS_SECRET_ACCESS_KEY: "test",
    S3_BUCKET_NAME: "test-bucket",
  };

  app.decorate("config", testConfig);
  app.decorate(
    "pg",
    vi.fn((strings: TemplateStringsArray, ...values: unknown[]) => {
      return mockPostgresQuery(strings, values);
    }),
  );
  app.register(uploadRoutes);

  return app;
}

function mockUpload(uploadId: string, overrides: Record<string, unknown> = {}) {
  const now = new Date();
  return [
    {
      id: uploadId,
      file_name: "test.json",
      customer_id: "test-customer-123",
      content_type: "application/json",
      s3_key: "uploads/test-customer-123/123-test.json",
      bucket_name: "test-bucket",
      status: "pending",
      total_size: null,
      expires_at: new Date(now.getTime() + 3600 * 1000).toISOString(),
      created_at: now.toISOString(),
      updated_at: now.toISOString(),
      completed_at: null,
      error_message: null,
      ...overrides,
    },
  ];
}

async function setupUploadTest(app: FastifyInstance): Promise<string> {
  mockGetPresignedUploadUrl.mockResolvedValue("https://s3.example.com/upload-url");
  mockPostgresQuery.mockResolvedValue([]);
  const response = await app.inject({
    method: "POST",
    url: "/upload",
    payload: {
      fileName: "test.json",
      customerId: "test-customer-123",
      contentType: "application/json",
    },
  });
  return response.json().uploadId;
}

describe("GET /upload/:uploadId/status", () => {
  let app: FastifyInstance;
  let uploadId: string;

  beforeEach(async () => {
    mockGetPresignedUploadUrl.mockResolvedValue("https://s3.example.com/upload-url");
    mockPostgresQuery.mockResolvedValue([]);
    app = createTestApp();
    await app.ready();

    uploadId = await setupUploadTest(app);
  });

  afterEach(async () => {
    await app.close();
    vi.clearAllMocks();
  });

  it("returns 404 when uploadId does not exist", async () => {
    mockPostgresQuery.mockResolvedValueOnce([]);

    const response = await app.inject({
      method: "GET",
      url: "/upload/non-existent-id/status",
    });

    expect(response.statusCode).toBe(404);
    const body = response.json();
    expect(body).toHaveProperty("error", "Upload not found");
  });

  it("updates status to completed when file exists in S3", async () => {
    const lastModified = new Date("2025-11-08T21:42:01Z");
    mockGetObjectMetadata.mockResolvedValueOnce({
      exists: true,
      lastModified,
    });
    mockPostgresQuery
      .mockResolvedValueOnce(mockUpload(uploadId, { status: "pending" }))
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce(mockUpload(uploadId, { status: "completed" }));

    const response = await app.inject({
      method: "GET",
      url: `/upload/${uploadId}/status`,
    });

    expect(response.statusCode).toBe(200);
    expect(response.json().status).toBe("completed");
  });
});

describe("POST /upload", () => {
  let app: FastifyInstance;

  beforeEach(() => {
    mockGetPresignedUploadUrl.mockResolvedValue("https://s3.example.com/upload-url");
    mockPostgresQuery.mockResolvedValue([]);
    app = createTestApp();
  });

  afterEach(async () => {
    await app.close();
    vi.clearAllMocks();
  });

  it("creates upload URL with valid file", async () => {
    const response = await app.inject({
      method: "POST",
      url: "/upload",
      payload: {
        fileName: "test.json",
        customerId: "test-customer-123",
        contentType: "application/json",
      },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json();
    expect(body).toHaveProperty("uploadId");
    expect(body).toHaveProperty("url", "https://s3.example.com/upload-url");
    expect(body).toHaveProperty("expiresAt");
  });

  it("rejects invalid content type", async () => {
    const response = await app.inject({
      method: "POST",
      url: "/upload",
      payload: {
        fileName: "test.json",
        customerId: "test-customer-123",
        contentType: "text/plain",
      },
    });

    expect(response.statusCode).toBe(400);
  });
});
