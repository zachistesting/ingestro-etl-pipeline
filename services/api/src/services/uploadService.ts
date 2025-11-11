import { randomUUID } from "node:crypto";
import type { S3Service } from "@ingestro/aws";
import { createLogger } from "@ingestro/logger";
import type { UploadRepository } from "../repositories/uploadRepository.js";
import type {
  CreateUploadRequest,
  CreateUploadResponse,
  GetUploadStatusResponse,
  UploadMetadata,
} from "../types/upload.js";
import { sanitizeFileName } from "../utils/sanitizeFileName.js";
import { validateFileType } from "../utils/validateFileType.js";

const logger = createLogger("api:upload-service");

export class UploadService {
  constructor(
    private s3Service: S3Service,
    private repository: UploadRepository,
    private bucketName: string,
  ) {}

  async getUploadStatus(uploadId: string): Promise<GetUploadStatusResponse | null> {
    const metadata = await this.repository.findById(uploadId);
    if (!metadata) {
      return null;
    }

    // If status is pending, check if file exists in S3 and update status
    if (metadata.status === "pending") {
      try {
        const metadataResult = await this.s3Service.getObjectMetadata(
          this.bucketName,
          metadata.key,
        );

        if (metadataResult?.exists && metadataResult.lastModified) {
          await this.repository.update(uploadId, {
            status: "completed",
            completedAt: metadataResult.lastModified,
          });
          return {
            id: metadata.id,
            status: "completed",
            fileName: metadata.fileName,
            key: metadata.key,
          };
        }
      } catch (error) {
        logger.error({ error, key: metadata.key }, "Error checking S3 object metadata");
      }
    }

    return {
      id: metadata.id,
      status: metadata.status,
      fileName: metadata.fileName,
      key: metadata.key,
    };
  }

  async createUploadUrl(request: CreateUploadRequest): Promise<CreateUploadResponse> {
    const { fileName, customerId, contentType } = request;

    validateFileType(fileName, contentType);
    const sanitizedFileName = sanitizeFileName(fileName);

    const uploadId = randomUUID();
    const timestamp = Date.now();
    const key = `uploads/${customerId}/${timestamp}-${sanitizedFileName}`;
    const expiresIn = 3600;
    const expiresAt = new Date(Date.now() + expiresIn * 1000);

    const url = await this.s3Service.getPresignedUploadUrl(
      this.bucketName,
      key,
      contentType,
      expiresIn,
      { customerId },
    );

    const metadata: UploadMetadata = {
      id: uploadId,
      fileName: sanitizedFileName,
      customerId,
      contentType,
      key,
      status: "pending",
      createdAt: new Date(),
      expiresAt,
    };

    await this.repository.save(metadata, this.bucketName);

    return {
      uploadId,
      url,
      expiresAt: expiresAt.toISOString(),
    };
  }
}
