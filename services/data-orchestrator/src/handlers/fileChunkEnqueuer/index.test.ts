import type { Context } from "aws-lambda";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { handler } from "./index";

const { mockSend } = vi.hoisted(() => ({
  mockSend: vi.fn().mockResolvedValue({}),
}));

vi.mock("@ingestro/aws", () => ({
  createSQSClient: vi.fn().mockImplementation(() => ({
    send: mockSend,
  })),
}));

vi.mock("@ingestro/logger", () => ({
  createLogger: () => ({
    child: () => ({
      warn: vi.fn(),
      info: vi.fn(),
      error: vi.fn(),
    }),
  }),
}));

describe("fileChunkEnqueuer handler", () => {
  beforeEach(() => {
    process.env.SQS_QUEUE_URL = "http://test-queue";
    mockSend.mockClear();
  });

  it("handles empty records array", async () => {
    const result = await handler(
      { customerId: "test-customer", records: [] },
      {} as Context,
      () => {},
    );
    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(0);
    expect(mockSend).not.toHaveBeenCalled();
  });

  it("batches 1 record into 1 message", async () => {
    const result = await handler(
      {
        customerId: "test-customer",
        s3Key: "test-key",
        records: [{ id: 1 }],
      },
      {} as Context,
      () => {},
    );

    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(1);
    expect(result.recordCount).toBe(1);
    expect(mockSend).toHaveBeenCalledTimes(1);
    const call = mockSend.mock.calls[0][0];
    expect(call.input.Entries).toHaveLength(1);
    expect(JSON.parse(call.input.Entries[0].MessageBody).records).toHaveLength(1);
  });

  it("batches 10 records into 1 message", async () => {
    const records = Array.from({ length: 10 }, (_, i) => ({ id: i }));
    const result = await handler({ customerId: "test-customer", records }, {} as Context, () => {});

    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(1);
    expect(result.recordCount).toBe(10);
    expect(mockSend).toHaveBeenCalledTimes(1);
    const call = mockSend.mock.calls[0][0];
    expect(call.input.Entries).toHaveLength(1);
    expect(JSON.parse(call.input.Entries[0].MessageBody).records).toHaveLength(10);
  });

  it("batches 11 records into 2 messages", async () => {
    const records = Array.from({ length: 11 }, (_, i) => ({ id: i }));
    const result = await handler({ customerId: "test-customer", records }, {} as Context, () => {});

    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(2);
    expect(result.recordCount).toBe(11);
    expect(mockSend).toHaveBeenCalledTimes(1);
    const call = mockSend.mock.calls[0][0];
    expect(call.input.Entries).toHaveLength(2);
    expect(JSON.parse(call.input.Entries[0].MessageBody).records).toHaveLength(10);
    expect(JSON.parse(call.input.Entries[1].MessageBody).records).toHaveLength(1);
  });

  it("batches 1000 records into 100 messages with 10 API batches", async () => {
    const records = Array.from({ length: 1000 }, (_, i) => ({ id: i }));
    const result = await handler({ customerId: "test-customer", records }, {} as Context, () => {});

    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(100);
    expect(result.recordCount).toBe(1000);
    expect(mockSend).toHaveBeenCalledTimes(10);
  });

  it("throws error when SQS_QUEUE_URL is missing", async () => {
    const originalUrl = process.env.SQS_QUEUE_URL;
    process.env.SQS_QUEUE_URL = "";
    await expect(
      handler({ customerId: "test", records: [{ id: 1 }] }, {} as Context, () => {}),
    ).rejects.toThrow("SQS_QUEUE_URL environment variable is required");
    process.env.SQS_QUEUE_URL = originalUrl;
  });
});
