import type { Sql } from "postgres";
import type { UploadMetadata } from "../types/upload.js";

export interface UploadRepository {
  save(metadata: UploadMetadata, bucketName: string): Promise<void>;
  findById(id: string): Promise<UploadMetadata | undefined>;
  update(id: string, updates: Partial<UploadMetadata>): Promise<void>;
}

export class PostgresUploadRepository implements UploadRepository {
  constructor(private postgres: Sql) {}

  async save(metadata: UploadMetadata, bucketName: string): Promise<void> {
    await this.postgres`
      INSERT INTO s3_uploads (
        id, file_name, customer_id, content_type, s3_key, bucket_name,
        status, total_size, expires_at, created_at, updated_at,
        completed_at, error_message
      ) VALUES (
        ${metadata.id},
        ${metadata.fileName},
        ${metadata.customerId},
        ${metadata.contentType},
        ${metadata.key},
        ${bucketName},
        ${metadata.status},
        ${metadata.totalSize || null},
        ${metadata.expiresAt},
        ${metadata.createdAt},
        ${metadata.createdAt},
        ${metadata.completedAt || null},
        ${metadata.errorMessage || null}
      )
    `;
  }

  async findById(id: string): Promise<UploadMetadata | undefined> {
    const result = await this.postgres`
      SELECT
        id, file_name, customer_id, content_type, s3_key, bucket_name,
        status, total_size, expires_at, created_at, updated_at,
        completed_at, error_message
      FROM s3_uploads
      WHERE id = ${id}
    `;

    if (result.length === 0) {
      return undefined;
    }

    return this.mapRowToMetadata(result[0]);
  }

  async update(id: string, updates: Partial<UploadMetadata>): Promise<void> {
    if (updates.status !== undefined) {
      await this.postgres`UPDATE s3_uploads SET status = ${updates.status} WHERE id = ${id}`;
    }
    if (updates.totalSize !== undefined) {
      await this.postgres`UPDATE s3_uploads SET total_size = ${updates.totalSize} WHERE id = ${id}`;
    }
    if (updates.completedAt !== undefined) {
      await this
        .postgres`UPDATE s3_uploads SET completed_at = ${updates.completedAt} WHERE id = ${id}`;
    }
    if (updates.errorMessage !== undefined) {
      await this
        .postgres`UPDATE s3_uploads SET error_message = ${updates.errorMessage} WHERE id = ${id}`;
    }
  }

  private mapRowToMetadata(row: Record<string, unknown>): UploadMetadata {
    return {
      id: row.id as string,
      fileName: row.file_name as string,
      customerId: row.customer_id as string,
      contentType: row.content_type as string,
      key: row.s3_key as string,
      status: row.status as UploadMetadata["status"],
      totalSize: (row.total_size as number | null) ?? undefined,
      createdAt: new Date(row.created_at as string),
      expiresAt: new Date(row.expires_at as string),
      completedAt: row.completed_at ? new Date(row.completed_at as string) : undefined,
      errorMessage: (row.error_message as string | null) ?? undefined,
    };
  }
}
