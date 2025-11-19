import { createLogger } from '@ingestro/logger';
import type { Handler, SQSEvent } from 'aws-lambda';
import { insertBadRecords, insertRecords } from './database';
import { parseSQSMessageBody } from './sqsRecordProcessor';

const logger = createLogger('data-processor:handler');

interface ProcessingResult {
  statusCode: number;
  processedMessages: number;
  totalInserted: number;
}

export const handler: Handler<SQSEvent, ProcessingResult> = async (event) => {
  const batchLogger = logger.child({
    recordCount: event.Records.length,
    requestId: event.Records[0]?.messageId,
  });

  batchLogger.info('Processing SQS batch event');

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
      // Extract metadata from first batch (all batches from same file have same metadata)
      if (batch.metadata && customerId === undefined) {
        customerId = batch.metadata.customerId;
        s3Key = batch.metadata.s3Key;
      }
    } catch (error) {
      parseErrors.push({
        messageId: record.messageId,
        reason: error instanceof Error ? error.message : String(error),
      });
      batchLogger.error(
        { messageId: record.messageId, error },
        'Failed to parse SQS message'
      );
    }
  }

  if (parseErrors.length > 0) {
    batchLogger.error(
      { parseErrors, errorCount: parseErrors.length },
      'Failed to parse some SQS messages'
    );
    throw new Error(
      `Failed to parse ${parseErrors.length} of ${event.Records.length} messages`
    );
  }

  const validatedRecords: Record<string, unknown>[] = [];
  const failedRecords: Array<{
    record: Record<string, unknown>;
    error: string;
    errorType: string;
  }> = [];

  for (const record of allRecords) {
    if (
      typeof record === 'object' &&
      record !== null &&
      !Array.isArray(record)
    ) {
      validatedRecords.push(record);
    } else {
      failedRecords.push({
        record,
        error: 'Invalid record format',
        errorType: 'VALIDATION_ERROR',
      });
    }
  }

  let totalInserted = 0;
  let totalBadRecords = 0;

  try {
    if (validatedRecords.length > 0) {
      totalInserted = await insertRecords(validatedRecords, customerId, s3Key);
    }
    if (failedRecords.length > 0) {
      totalBadRecords = await insertBadRecords(
        failedRecords,
        customerId,
        s3Key
      );
    }

    batchLogger.info(
      {
        totalInserted,
        totalBadRecords,
        totalRecords: allRecords.length,
        messageCount: event.Records.length,
      },
      'Successfully processed all SQS messages'
    );
  } catch (error) {
    batchLogger.error(
      { error, recordCount: allRecords.length },
      'Failed to insert records into database'
    );
    throw error;
  }

  return {
    statusCode: 200,
    processedMessages: event.Records.length,
    totalInserted,
  };
};
