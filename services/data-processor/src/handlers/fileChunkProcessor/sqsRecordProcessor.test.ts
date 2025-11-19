import type { SQSRecord } from "aws-lambda";
import { describe, expect, it } from "vitest";
import { parseSQSMessageBody } from "./sqsRecordProcessor";

function createSQSRecord(body: string): SQSRecord {
  return {
    messageId: "test-message-id",
    receiptHandle: "test-receipt",
    body,
    attributes: {
      ApproximateReceiveCount: "1",
      SentTimestamp: "1234567890000",
      SenderId: "test-sender",
      ApproximateFirstReceiveTimestamp: "1234567890000",
    },
    messageAttributes: {},
    md5OfBody: "test-md5",
    eventSource: "aws:sqs",
    eventSourceARN: "arn:aws:sqs:eu-central-1:123456789012:test-queue",
    awsRegion: "eu-central-1",
  };
}

describe("parseSQSMessageBody", () => {
  it("parses valid message body", () => {
    const body = JSON.stringify({
      records: [{ id: 1, name: "test" }],
      metadata: { customerId: "customer1", s3Key: "key1" },
    });
    const record = createSQSRecord(body);

    const result = parseSQSMessageBody(record);

    expect(result.records).toHaveLength(1);
    expect(result.records[0]).toEqual({ id: 1, name: "test" });
    expect(result.metadata?.customerId).toBe("customer1");
  });

  it("throws error for invalid JSON", () => {
    const record = createSQSRecord("invalid json");

    expect(() => parseSQSMessageBody(record)).toThrow("Failed to parse SQS message body");
  });
});
