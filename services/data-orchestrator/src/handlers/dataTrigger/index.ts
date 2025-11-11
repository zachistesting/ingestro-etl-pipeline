import { StartExecutionCommand } from "@aws-sdk/client-sfn";
import { createSFNClient } from "@ingestro/aws";
import type { S3Event, S3Handler } from "aws-lambda";

const extractCustomerId = (key: string): string => key.split("/")[1] || "unknown";

const extractFileType = (key: string): string => key.split(".").pop()?.toLowerCase() || "unknown";

export const handler: S3Handler = async (event: S3Event) => {
  const stepFunctionArn = process.env.STEP_FUNCTION_ARN;
  if (!stepFunctionArn) {
    throw new Error("STEP_FUNCTION_ARN environment variable is required");
  }

  const sfnClient = createSFNClient();

  await Promise.all(
    event.Records.map(async (record) => {
      const bucket = record.s3.bucket.name;
      // Decode URL-encoded S3 key (spaces may be encoded as + or %20)
      const key = decodeURIComponent(record.s3.object.key.replace(/\+/g, " "));

      await sfnClient.send(
        new StartExecutionCommand({
          stateMachineArn: stepFunctionArn,
          input: JSON.stringify({
            s3Bucket: bucket,
            s3Key: key,
            customerId: extractCustomerId(key),
            fileType: extractFileType(key),
          }),
        }),
      );
    }),
  );
};
