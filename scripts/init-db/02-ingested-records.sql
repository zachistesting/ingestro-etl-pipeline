-- Ingested Records Table
-- Stores successfully processed records with conflict detection

CREATE TABLE IF NOT EXISTS ingested_records (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id VARCHAR(255) NOT NULL,
    content_hash VARCHAR(64) NOT NULL,
    record_data JSONB NOT NULL,
    s3_key VARCHAR(500),
    processed_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    metadata JSONB
);

-- Create unique constraint on customer_id and content_hash for conflict detection
CREATE UNIQUE INDEX IF NOT EXISTS idx_ingested_records_customer_hash
    ON ingested_records(customer_id, content_hash);

-- Create indexes for query performance
CREATE INDEX IF NOT EXISTS idx_ingested_records_customer_id
    ON ingested_records(customer_id);

CREATE INDEX IF NOT EXISTS idx_ingested_records_processed_at
    ON ingested_records(processed_at DESC);

CREATE INDEX IF NOT EXISTS idx_ingested_records_s3_key
    ON ingested_records(s3_key);

