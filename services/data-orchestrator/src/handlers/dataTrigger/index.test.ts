import type { StartExecutionCommand } from "@aws-sdk/client-sfn";
import type { Context, S3Event, S3EventRecord } from "aws-lambda";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { handler } from "./index";

const { mockSend } = vi.hoisted(() => ({
  mockSend: vi.fn(),
}));

vi.mock("@ingestro/aws", () => ({
  createSFNClient: vi.fn().mockImplementation(() => ({
    send: mockSend,
  })),
}));

const STEP_FUNCTION_ARN = "arn:aws:states:eu-central-1:123456789012:stateMachine:test-workflow";

function createS3Record(key: string, bucket = "test-bucket"): S3EventRecord {
  return {
    eventVersion: "2.1",
    eventSource: "aws:s3",
    awsRegion: "eu-central-1",
    eventTime: "2025-01-01T00:00:00.000Z",
    eventName: "ObjectCreated:Put",
    userIdentity: { principalId: "test-principal" },
    requestParameters: { sourceIPAddress: "127.0.0.1" },
    responseElements: {
      "x-amz-request-id": "test-request-id",
      "x-amz-id-2": "test-id-2",
    },
    s3: {
      s3SchemaVersion: "1.0",
      configurationId: "test",
      bucket: {
        name: bucket,
        ownerIdentity: { principalId: "test" },
        arn: `arn:aws:s3:::${bucket}`,
      },
      object: {
        key,
        size: 1024,
        eTag: "test-etag",
        sequencer: "test-sequencer",
      },
    },
  };
}

function createS3Event(keys: string | string[]): S3Event {
  const keyArray = Array.isArray(keys) ? keys : [keys];
  return {
    Records: keyArray.map((key) => createS3Record(key)),
  };
}

describe("dataTrigger handler", () => {
  const originalEnv = process.env;

  beforeEach(() => {
    vi.clearAllMocks();
    process.env = { ...originalEnv, STEP_FUNCTION_ARN };
    mockSend.mockResolvedValue({ executionArn: "test-execution-arn" });
  });

  afterEach(() => {
    process.env = originalEnv;
  });

  it("starts Step Function execution for S3 event", async () => {
    const event = createS3Event("uploads/customer123/file.csv");

    await handler(event, {} as Context, () => {});

    expect(mockSend).toHaveBeenCalledOnce();
    const command = mockSend.mock.calls[0][0] as StartExecutionCommand;
    expect(command.input.stateMachineArn).toBe(STEP_FUNCTION_ARN);

    const input = JSON.parse(command.input.input as string);
    expect(input).toEqual({
      s3Bucket: "test-bucket",
      s3Key: "uploads/customer123/file.csv",
      customerId: "customer123",
      fileType: "csv",
    });
  });

  it("throws error when STEP_FUNCTION_ARN is missing", async () => {
    process.env.STEP_FUNCTION_ARN = undefined;
    const event = createS3Event("uploads/customer123/file.csv");

    await expect(handler(event, {} as Context, () => {})).rejects.toThrow(
      "STEP_FUNCTION_ARN environment variable is required",
    );
  });

  it("processes multiple S3 records", async () => {
    const event = createS3Event(["uploads/customer1/file1.csv", "uploads/customer2/file2.json"]);

    await handler(event, {} as Context, () => {});

    expect(mockSend).toHaveBeenCalledTimes(2);
  });
});
