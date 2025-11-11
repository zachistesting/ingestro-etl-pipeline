import type { SQSRecord } from "aws-lambda";

export interface ProcessedRecordBatch {
  records: Record<string, unknown>[];
  metadata?: {
    customerId?: string;
    s3Key?: string;
  };
}

export function parseSQSMessageBody(record: SQSRecord): ProcessedRecordBatch {
  try {
    const batch: ProcessedRecordBatch = JSON.parse(record.body);

    if (!Array.isArray(batch.records)) {
      throw new Error('Message body must contain a "records" array');
    }

    return batch;
  } catch (error) {
    throw new Error(
      `Failed to parse SQS message body: ${error instanceof Error ? error.message : String(error)}`,
    );
  }
}
