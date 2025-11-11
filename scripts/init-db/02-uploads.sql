-- S3 Uploads Tracking Table

CREATE TABLE IF NOT EXISTS s3_uploads (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    file_name VARCHAR(255) NOT NULL,
    customer_id VARCHAR(255) NOT NULL,
    content_type VARCHAR(100) NOT NULL,
    s3_key VARCHAR(500) NOT NULL,
    bucket_name VARCHAR(255) NOT NULL,
    s3_upload_id VARCHAR(255),
    status VARCHAR(50) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'failed', 'expired')),
    total_size BIGINT,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMP WITH TIME ZONE,
    error_message TEXT
);

CREATE INDEX IF NOT EXISTS idx_s3_uploads_status ON s3_uploads(status);
CREATE INDEX IF NOT EXISTS idx_s3_uploads_created_at ON s3_uploads(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_s3_uploads_expires_at ON s3_uploads(expires_at);
CREATE INDEX IF NOT EXISTS idx_s3_uploads_customer_id ON s3_uploads(customer_id);

-- Trigger for updated_at column (function not defined, skipping for now)
-- DROP TRIGGER IF EXISTS update_s3_uploads_updated_at ON s3_uploads;
-- CREATE TRIGGER update_s3_uploads_updated_at
--     BEFORE UPDATE ON s3_uploads
--     FOR EACH ROW
--     EXECUTE FUNCTION update_updated_at_column();

