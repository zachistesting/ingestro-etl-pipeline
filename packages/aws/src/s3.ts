import { Readable } from "node:stream";
import {
  GetObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { type AWSConfig, getAWSConfig } from "@ingestro/config";

export class S3Service {
  constructor(private client: S3Client) {}

  async getObjectStream(bucket: string, key: string): Promise<Readable> {
    const response = await this.client.send(
      new GetObjectCommand({
        Bucket: bucket,
        Key: key,
      }),
    );

    if (!(response.Body instanceof Readable)) {
      throw new Error("S3 response body is not a readable stream");
    }

    return response.Body;
  }

  async getPresignedUploadUrl(
    bucket: string,
    key: string,
    contentType: string,
    expiresIn = 3600,
    metadata?: Record<string, string>,
  ): Promise<string> {
    const command = new PutObjectCommand({
      Bucket: bucket,
      Key: key,
      ContentType: contentType,
      Metadata: metadata,
    });

    return getSignedUrl(this.client, command, { expiresIn });
  }

  async getObjectMetadata(
    bucket: string,
    key: string,
  ): Promise<{ exists: boolean; lastModified?: Date }> {
    try {
      const response = await this.client.send(
        new HeadObjectCommand({
          Bucket: bucket,
          Key: key,
        }),
      );
      return {
        exists: true,
        lastModified: response.LastModified,
      };
    } catch (error) {
      const err = error as { $metadata?: { httpStatusCode?: number } };
      if (err.$metadata?.httpStatusCode === 404) {
        return { exists: false };
      }
      throw error;
    }
  }
}

export const createS3Client = (config: AWSConfig = getAWSConfig()): S3Client =>
  new S3Client({
    ...config,
    forcePathStyle: true, // Required for LocalStack
  });
