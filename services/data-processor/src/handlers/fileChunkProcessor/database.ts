import { getPostgresConfig } from "@ingestro/config";
import { createLogger } from "@ingestro/logger";
import { createHash } from "node:crypto";
import createPostgres from "postgres";
import { normalizeDates } from "./dateNormalizer";
import { trimStrings } from "./stringNormalizer";

const logger = createLogger("data-processor:database");

const postgres = createPostgres({
  ...getPostgresConfig(),
  ssl: { rejectUnauthorized: false },
  max: 2,
  idle_timeout: 5,
  connect_timeout: 2,
  max_lifetime: 60 * 30,
});

function computeContentHash(normalizedRecord: Record<string, unknown>): string {
  const jsonString = JSON.stringify(normalizedRecord);
  return createHash("sha256").update(jsonString).digest("hex");
}

export async function insertRecords(
  records: Record<string, unknown>[],
  customerId?: string,
  s3Key?: string,
  batchSize = 5000,
): Promise<number> {
  if (records.length === 0) {
    return 0;
  }

  let insertedCount = 0;

  for (let i = 0; i < records.length; i += batchSize) {
    const batch = records.slice(i, i + batchSize);

    const preparedRecords = batch.map((record) => {
      const trimmedRecord = trimStrings(record) as Record<string, unknown>;
      const normalizedRecord = normalizeDates(trimmedRecord) as Record<string, unknown>;
      const contentHash = computeContentHash(normalizedRecord);
      const finalCustomerId = customerId || "unknown";

      return {
        customer_id: finalCustomerId,
        content_hash: contentHash,
        record_data: normalizedRecord,
        s3_key: s3Key || null,
      };
    });

    const result = await postgres`
      INSERT INTO ingested_records ${postgres(
        preparedRecords.map((r) => ({
          customer_id: r.customer_id,
          content_hash: r.content_hash,
          record_data: r.record_data as any,
          s3_key: r.s3_key,
        })),
        "customer_id",
        "content_hash",
        "record_data",
        "s3_key",
      )}
      ON CONFLICT (customer_id, content_hash) DO NOTHING
    `;

    insertedCount += result.count || 0;
    logger.debug(
      {
        insertedCount,
        totalRecords: records.length,
        batchNumber: Math.floor(i / batchSize) + 1,
        attempted: batch.length,
        skipped: batch.length - (result.count || 0),
      },
      "Inserted database batch",
    );
  }

  logger.debug({ insertedCount, totalRecords: records.length }, "Completed all database inserts");

  return insertedCount;
}

export async function insertBadRecords(
  records: Array<{ record: Record<string, unknown>; error: string; errorType: string }>,
  customerId?: string,
  s3Key?: string,
): Promise<number> {
  if (records.length === 0) {
    return 0;
  }

  const finalCustomerId = customerId || "unknown";

  const preparedRecords = records.map(({ record, error, errorType }) => ({
    customer_id: finalCustomerId,
    record_data: record as any,
    error_message: error,
    error_type: errorType,
    s3_key: s3Key || null,
  }));

  const result = await postgres`
    INSERT INTO bad_records ${postgres(
      preparedRecords,
      "customer_id",
      "record_data",
      "error_message",
      "error_type",
      "s3_key",
    )}
  `;

  return result.count || 0;
}
