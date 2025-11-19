import type { Context, SQSEvent } from "aws-lambda";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { handler } from "./handler";

const { mockInsertRecords, mockInsertBadRecords, mockParseSQSMessageBody } = vi.hoisted(() => ({
  mockInsertRecords: vi.fn(),
  mockInsertBadRecords: vi.fn(),
  mockParseSQSMessageBody: vi.fn(),
}));

vi.mock("./database", () => ({
  insertRecords: mockInsertRecords,
  insertBadRecords: mockInsertBadRecords,
}));

vi.mock("./sqsRecordProcessor", () => ({
  parseSQSMessageBody: mockParseSQSMessageBody,
}));

vi.mock("@ingestro/logger", () => ({
  createLogger: () => ({
    child: () => ({
      info: vi.fn(),
      error: vi.fn(),
    }),
  }),
}));

function createSQSEvent(records: Array<{ body: string; messageId: string }>): SQSEvent {
  return {
    Records: records.map((r) => ({
      messageId: r.messageId,
      receiptHandle: "receipt",
      body: r.body,
      attributes: {
        ApproximateReceiveCount: "1",
        SentTimestamp: "1234567890000",
        SenderId: "test-sender",
        ApproximateFirstReceiveTimestamp: "1234567890000",
      },
      messageAttributes: {},
      md5OfBody: "md5",
      eventSource: "aws:sqs",
      eventSourceARN: "arn:aws:sqs:eu-central-1:123456789012:queue",
      awsRegion: "eu-central-1",
    })),
  };
}

function createMockContext(): Context {
  return {
    callbackWaitsForEmptyEventLoop: false,
    functionName: "test-function",
    functionVersion: "1",
    invokedFunctionArn: "arn:aws:lambda:eu-central-1:123456789012:function:test",
    memoryLimitInMB: "128",
    awsRequestId: "test-request-id",
    logGroupName: "test-log-group",
    logStreamName: "test-log-stream",
    getRemainingTimeInMillis: () => 30000,
    done: () => {},
    fail: () => {},
    succeed: () => {},
  };
}

describe("handler", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mockInsertRecords.mockResolvedValue(0);
    mockInsertBadRecords.mockResolvedValue(0);
  });

  it("processes valid records", async () => {
    mockParseSQSMessageBody.mockReturnValue({
      records: [{ id: 1, name: "test" }],
      metadata: { customerId: "customer1", s3Key: "key1" },
    });

    const event = createSQSEvent([{ body: '{"records": [{"id": 1}]}', messageId: "msg1" }]);

    const result = await handler(event, createMockContext(), () => {});

    expect(result?.statusCode).toBe(200);
    expect(result?.processedMessages).toBe(1);
    expect(mockInsertRecords).toHaveBeenCalledWith([{ id: 1, name: "test" }], "customer1", "key1");
  });

  it("handles empty records", async () => {
    mockParseSQSMessageBody.mockReturnValue({
      records: [],
      metadata: { customerId: "customer1" },
    });

    const event = createSQSEvent([{ body: '{"records": []}', messageId: "msg1" }]);

    const result = await handler(event, createMockContext(), () => {});

    expect(result?.statusCode).toBe(200);
    expect(mockInsertRecords).not.toHaveBeenCalled();
  });

  it("throws error on parse failure", async () => {
    mockParseSQSMessageBody.mockImplementation(() => {
      throw new Error("Parse error");
    });

    const event = createSQSEvent([{ body: "invalid", messageId: "msg1" }]);

    await expect(handler(event, createMockContext(), () => {})).rejects.toThrow();
  });
});
