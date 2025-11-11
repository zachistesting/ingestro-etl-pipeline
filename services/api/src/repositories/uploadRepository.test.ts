import type { Sql } from "postgres";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { PostgresUploadRepository } from "./uploadRepository.js";

const { mockPostgresQuery } = vi.hoisted(() => ({
  mockPostgresQuery: vi.fn(),
}));

function createTestRepository(): PostgresUploadRepository {
  const mockPostgres = vi.fn((strings: TemplateStringsArray, ...values: unknown[]) => {
    return mockPostgresQuery(strings, values);
  }) as unknown as Sql;
  return new PostgresUploadRepository(mockPostgres);
}

describe("PostgresUploadRepository", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  describe("save", () => {
    it("inserts metadata into database", async () => {
      const repository = createTestRepository();
      const metadata = {
        id: "test-id",
        fileName: "test.json",
        customerId: "test-customer-123",
        contentType: "application/json",
        key: "uploads/123-test.json",
        status: "pending" as const,
        createdAt: new Date("2025-11-08T20:00:00Z"),
        expiresAt: new Date("2025-11-08T21:00:00Z"),
      };

      mockPostgresQuery.mockResolvedValue([]);

      await repository.save(metadata, "test-bucket");

      expect(mockPostgresQuery).toHaveBeenCalled();
      const call = mockPostgresQuery.mock.calls[0];
      expect(call[0][0]).toContain("INSERT INTO s3_uploads");
      expect(call[1]).toContain(metadata.id);
    });
  });

  describe("findById", () => {
    it("maps database row to UploadMetadata", async () => {
      const repository = createTestRepository();
      const now = new Date("2025-11-08T20:00:00Z");
      mockPostgresQuery.mockResolvedValue([
        {
          id: "test-id",
          file_name: "test.json",
          customer_id: "test-customer-123",
          content_type: "application/json",
          s3_key: "uploads/123-test.json",
          bucket_name: "ingestro-bucket",
          status: "pending",
          total_size: 1024,
          expires_at: new Date("2025-11-08T21:00:00Z"),
          created_at: now,
          updated_at: now,
          completed_at: null,
          error_message: null,
        },
      ]);

      const result = await repository.findById("test-id");

      expect(result).toEqual({
        id: "test-id",
        fileName: "test.json",
        customerId: "test-customer-123",
        contentType: "application/json",
        key: "uploads/123-test.json",
        status: "pending",
        totalSize: 1024,
        createdAt: now,
        expiresAt: new Date("2025-11-08T21:00:00Z"),
        completedAt: undefined,
        errorMessage: undefined,
      });
    });
  });

  describe("update", () => {
    it("updates status", async () => {
      const repository = createTestRepository();
      mockPostgresQuery.mockResolvedValue([]);

      await repository.update("test-id", { status: "completed" });

      expect(mockPostgresQuery).toHaveBeenCalledTimes(1);
      const call = mockPostgresQuery.mock.calls[0];
      expect(call[0][0]).toContain("UPDATE s3_uploads SET status");
      expect(call[1][0]).toBe("completed");
      expect(call[1][1]).toBe("test-id");
    });

    it("updates multiple fields with separate queries", async () => {
      const repository = createTestRepository();
      mockPostgresQuery.mockResolvedValue([]);

      await repository.update("test-id", {
        status: "completed",
        totalSize: 2048,
        completedAt: new Date("2025-11-08T21:00:00Z"),
      });

      expect(mockPostgresQuery).toHaveBeenCalledTimes(3);
      expect(mockPostgresQuery.mock.calls[0][0][0]).toContain("UPDATE s3_uploads SET status");
      expect(mockPostgresQuery.mock.calls[1][0][0]).toContain("UPDATE s3_uploads SET total_size");
      expect(mockPostgresQuery.mock.calls[2][0][0]).toContain("UPDATE s3_uploads SET completed_at");
    });
  });
});
