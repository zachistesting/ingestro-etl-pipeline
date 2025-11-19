import { createLogger } from "@ingestro/logger";
import type { Handler, SQSEvent } from "aws-lambda";
import { insertBadRecords, insertRecords } from "./database";
import { parseSQSMessageBody } from "./sqsRecordProcessor";

const logger = createLogger("data-processor:handler");

interface ProcessingResult {
  statusCode: number;
  processedMessages: number;
  totalInserted: number;
}

interface ParsedData {
  records: Record<string, unknown>[];
  customerId?: string;
  s3Key?: string;
}

function parseRecords(event: SQSEvent): ParsedData {
  const allRecords: Record<string, unknown>[] = [];
  const parseErrors: Array<{ messageId: string; reason: string }> = [];
  let customerId: string | undefined;
  let s3Key: string | undefined;

  for (const record of event.Records) {
    try {
      const batch = parseSQSMessageBody(record);
      if (batch.records.length > 0) {
        allRecords.push(...batch.records);
      }
      if (batch.metadata && customerId === undefined) {
        customerId = batch.metadata.customerId;
        s3Key = batch.metadata.s3Key;
      }
    } catch (error) {
      parseErrors.push({
        messageId: record.messageId,
        reason: error instanceof Error ? error.message : String(error),
      });
    }
  }

  if (parseErrors.length > 0) {
    throw new Error(`Failed to parse ${parseErrors.length} of ${event.Records.length} messages`);
  }

  return { records: allRecords, customerId, s3Key };
}

function validateRecords(records: Record<string, unknown>[]) {
  const validated: Record<string, unknown>[] = [];
  const failed: Array<{ record: Record<string, unknown>; error: string; errorType: string }> = [];

  for (const record of records) {
    if (typeof record === "object" && record !== null && !Array.isArray(record)) {
      validated.push(record);
    } else {
      failed.push({
        record,
        error: "Invalid record format",
        errorType: "VALIDATION_ERROR",
      });
    }
  }

  return { validated, failed };
}

async function insertAllRecords(
  validated: Record<string, unknown>[],
  failed: Array<{ record: Record<string, unknown>; error: string; errorType: string }>,
  customerId?: string,
  s3Key?: string,
) {
  let totalInserted = 0;
  let totalBadRecords = 0;

  if (validated.length > 0) {
    totalInserted = await insertRecords(validated, customerId, s3Key);
  }
  if (failed.length > 0) {
    totalBadRecords = await insertBadRecords(failed, customerId, s3Key);
  }

  return { totalInserted, totalBadRecords };
}

export const handler: Handler<SQSEvent, ProcessingResult> = async (event) => {
  const batchLogger = logger.child({
    recordCount: event.Records.length,
    requestId: event.Records[0]?.messageId,
  });

  batchLogger.info("Processing SQS batch event");

  const { records, customerId, s3Key } = parseRecords(event);
  const { validated, failed } = validateRecords(records);

  try {
    const { totalInserted, totalBadRecords } = await insertAllRecords(
      validated,
      failed,
      customerId,
      s3Key,
    );

    batchLogger.info(
      {
        totalInserted,
        totalBadRecords,
        totalRecords: records.length,
        messageCount: event.Records.length,
      },
      "Successfully processed all SQS messages",
    );

    return {
      statusCode: 200,
      processedMessages: event.Records.length,
      totalInserted,
    };
  } catch (error) {
    batchLogger.error(
      { error, recordCount: records.length },
      "Failed to insert records into database",
    );
    throw error;
  }
};
