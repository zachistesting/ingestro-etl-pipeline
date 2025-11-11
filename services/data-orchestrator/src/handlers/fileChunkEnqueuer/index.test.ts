import type { Context } from "aws-lambda";
import { describe, expect, it, vi } from "vitest";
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
  it("handles empty records array", async () => {
    process.env.SQS_QUEUE_URL = "http://test-queue";
    const result = await handler(
      {
        customerId: "test-customer",
        records: [],
      },
      {} as Context,
      () => {},
    );
    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(0);
  });

  it("processes records and sends to SQS", async () => {
    process.env.SQS_QUEUE_URL = "http://test-queue";
    mockSend.mockClear();

    const result = await handler(
      {
        customerId: "test-customer",
        s3Key: "test-key",
        records: [{ id: 1, name: "test" }],
      },
      {} as Context,
      () => {},
    );

    expect(result.success).toBe(true);
    expect(result.messageCount).toBe(1);
    expect(mockSend).toHaveBeenCalled();
  });
});
