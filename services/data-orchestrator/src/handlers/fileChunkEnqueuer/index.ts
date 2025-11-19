import { SendMessageBatchCommand } from "@aws-sdk/client-sqs";
import { createSQSClient } from "@ingestro/aws";
import { createLogger } from "@ingestro/logger";
import type { Handler } from "aws-lambda";

const logger = createLogger("data-orchestrator:enqueuer");

interface EnqueuerEvent {
  customerId?: string;
  s3Key?: string;
  records?: Record<string, unknown>[];
  // Distributed Map with BatchInput structure
  BatchInput?: {
    customerId: string;
    s3Key: string;
  };
  Items?: Record<string, unknown>[];
}

const RECORDS_PER_MESSAGE = 10;
const MESSAGES_PER_BATCH = 10;

export const handler: Handler<EnqueuerEvent> = async (event) => {
  const queueUrl = process.env.SQS_QUEUE_URL;

  if (!queueUrl) {
    throw new Error("SQS_QUEUE_URL environment variable is required");
  }

  // Normalize input from Distributed Map (BatchInput) or direct invocation
  let customerId = event.customerId;
  let s3Key = event.s3Key;
  let records = event.records;

  if (event.BatchInput && event.Items) {
    customerId = event.BatchInput.customerId;
    s3Key = event.BatchInput.s3Key;
    records = event.Items;
  }

  if (!customerId) {
    logger.error({ event }, "Missing customerId in event");
    throw new Error("customerId is required");
  }

  const recordsArray = Array.isArray(records) ? records : records ? [records] : [];
  const eventLogger = logger.child({ customerId, recordCount: recordsArray.length });

  if (recordsArray.length === 0) {
    eventLogger.warn("Received empty records array, skipping");
    return { success: true, messageCount: 0 };
  }

  try {
    const sqsClient = createSQSClient();
    const messages: Array<{ Id: string; MessageBody: string }> = [];

    for (let i = 0; i < recordsArray.length; i += RECORDS_PER_MESSAGE) {
      const batch = recordsArray.slice(i, i + RECORDS_PER_MESSAGE);
      messages.push({
        Id: `${messages.length}`,
        MessageBody: JSON.stringify({
          records: batch,
          metadata: { customerId, s3Key },
        }),
      });
    }

    eventLogger.info(
      { messageCount: messages.length, recordCount: recordsArray.length },
      "Sending batches to SQS",
    );

    const sendPromises = [];
    for (let i = 0; i < messages.length; i += MESSAGES_PER_BATCH) {
      const batch = messages.slice(i, i + MESSAGES_PER_BATCH);
      sendPromises.push(
        sqsClient.send(
          new SendMessageBatchCommand({
            QueueUrl: queueUrl,
            Entries: batch,
          }),
        ),
      );
    }
    await Promise.all(sendPromises);

    eventLogger.info("Successfully enqueued all batches to SQS");

    return {
      success: true,
      messageCount: messages.length,
      recordCount: recordsArray.length,
    };
  } catch (error) {
    eventLogger.error({ error }, "Failed to enqueue batches to SQS");
    throw error;
  }
};
