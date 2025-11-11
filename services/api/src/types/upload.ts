export type UploadStatus = "pending" | "completed" | "failed" | "expired";

export type UploadMetadata = {
  id: string;
  fileName: string;
  customerId: string;
  contentType: string;
  key: string;
  status: UploadStatus;
  createdAt: Date;
  expiresAt: Date;
  totalSize?: number;
  completedAt?: Date;
  errorMessage?: string;
};

export type CreateUploadRequest = {
  fileName: string;
  customerId: string;
  contentType: string;
};

export type CreateUploadResponse = {
  uploadId: string;
  url: string;
  expiresAt: string;
};

export type GetUploadStatusResponse = {
  id: string;
  status: UploadStatus;
  fileName: string;
  key: string;
};
