import type { S3Service } from "@ingestro/aws";
import { beforeEach, describe, expect, it, vi } from "vitest";
import type { UploadRepository } from "../repositories/uploadRepository.js";
import { UploadService } from "./uploadService.js";

const {
  mockGetPresignedUploadUrl,
  mockGetObjectMetadata,
  mockRepositorySave,
  mockRepositoryFindById,
  mockRepositoryUpdate,
} = vi.hoisted(() => ({
  mockGetPresignedUploadUrl: vi.fn(),
  mockGetObjectMetadata: vi.fn(),
  mockRepositorySave: vi.fn(),
  mockRepositoryFindById: vi.fn(),
  mockRepositoryUpdate: vi.fn(),
}));

const mockS3Service = {
  getPresignedUploadUrl: mockGetPresignedUploadUrl,
  getObjectMetadata: mockGetObjectMetadata,
} as unknown as S3Service;

const mockRepository: UploadRepository = {
  save: mockRepositorySave,
  findById: mockRepositoryFindById,
  update: mockRepositoryUpdate,
};

describe("UploadService", () => {
  let service: UploadService;

  beforeEach(() => {
    service = new UploadService(mockS3Service, mockRepository, "test-bucket");
    vi.clearAllMocks();
  });

  describe("createUploadUrl", () => {
    it("creates upload and returns presigned URL", async () => {
      mockGetPresignedUploadUrl.mockResolvedValue("https://s3.example.com/upload-url");

      const result = await service.createUploadUrl({
        fileName: "test.json",
        customerId: "test-customer-123",
        contentType: "application/json",
      });

      expect(result).toHaveProperty("uploadId");
      expect(result).toHaveProperty("url", "https://s3.example.com/upload-url");
      expect(result).toHaveProperty("expiresAt");

      expect(mockRepositorySave).toHaveBeenCalledWith(
        expect.objectContaining({
          status: "pending",
          fileName: "test.json",
          customerId: "test-customer-123",
          contentType: "application/json",
        }),
        "test-bucket",
      );
    });
  });

  describe("getUploadStatus", () => {
    it("returns null when upload not found", async () => {
      mockRepositoryFindById.mockResolvedValue(undefined);

      const status = await service.getUploadStatus("non-existent-id");
      expect(status).toBeNull();
    });

    it("updates status to completed when file exists in S3", async () => {
      const uploadId = "test-upload-id";
      const lastModified = new Date("2025-11-08T21:42:01Z");
      mockRepositoryFindById.mockResolvedValue({
        id: uploadId,
        fileName: "test.json",
        customerId: "test-customer-123",
        contentType: "application/json",
        key: "uploads/test-customer-123/123-test.json",
        status: "pending",
        createdAt: new Date(),
        expiresAt: new Date(),
      });
      mockGetObjectMetadata.mockResolvedValue({
        exists: true,
        lastModified,
      });

      const status = await service.getUploadStatus(uploadId);

      expect(status?.status).toBe("completed");
      expect(mockRepositoryUpdate).toHaveBeenCalledWith(uploadId, {
        status: "completed",
        completedAt: lastModified,
      });
    });
  });
});
