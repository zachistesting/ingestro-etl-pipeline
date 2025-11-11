import { SendMessageBatchCommand } from "@aws-sdk/client-sqs";
import { createSQSClient } from "@ingestro/aws";
import { createLogger } from "@ingestro/logger";
import type { Handler } from "aws-lambda";

const logger = createLogger("data-orchestrator:enqueuer");

interface EnqueuerEvent {
  customerId: string;
  s3Key?: string;
  records: Record<string, unknown>[];
}

const SQS_BATCH_SIZE = 10;

export const handler: Handler<EnqueuerEvent> = async (event) => {
  const { customerId, s3Key, records } = event;
  const queueUrl = process.env.SQS_QUEUE_URL;

  if (!queueUrl) {
    throw new Error("SQS_QUEUE_URL environment variable is required");
  }

  // Step Functions Distributed Map always sends arrays, but defensive check for safety
  const recordsArray = Array.isArray(records) ? records : [records];
  const eventLogger = logger.child({ customerId, recordCount: recordsArray.length });

  if (recordsArray.length === 0) {
    eventLogger.warn("Received empty records array, skipping");
    return { success: true, messageCount: 0 };
  }

  try {
    const sqsClient = createSQSClient();

    // Create message batches (SQS limit: 10 messages per batch)
    const messageBatches: Array<{ Id: string; MessageBody: string }[]> = [];
    for (let i = 0; i < recordsArray.length; i += SQS_BATCH_SIZE) {
      const batch = recordsArray.slice(i, i + SQS_BATCH_SIZE);
      const messages = batch.map((record, index) => ({
        Id: `${i + index}`,
        MessageBody: JSON.stringify({
          records: [record],
          metadata: {
            customerId,
            s3Key,
          },
        }),
      }));
      messageBatches.push(messages);
    }

    eventLogger.info({ batchCount: messageBatches.length }, "Sending batches to SQS");

    // Send all batches
    await Promise.all(
      messageBatches.map((batch) =>
        sqsClient.send(
          new SendMessageBatchCommand({
            QueueUrl: queueUrl,
            Entries: batch,
          }),
        ),
      ),
    );

    eventLogger.info("Successfully enqueued all batches to SQS");

    return {
      success: true,
      messageCount: recordsArray.length,
      recordCount: recordsArray.length,
    };
  } catch (error) {
    eventLogger.error({ error }, "Failed to enqueue batches to SQS");
    throw error;
  }
};
