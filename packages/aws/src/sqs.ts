import { SQSClient } from "@aws-sdk/client-sqs";
import { type AWSConfig, getAWSConfig } from "@ingestro/config";

export const createSQSClient = (config: AWSConfig = getAWSConfig()): SQSClient =>
  new SQSClient(config);
