import { SFNClient } from "@aws-sdk/client-sfn";
import { type AWSConfig, getAWSConfig } from "@ingestro/config";

export const createSFNClient = (config: AWSConfig = getAWSConfig()): SFNClient =>
  new SFNClient(config);
