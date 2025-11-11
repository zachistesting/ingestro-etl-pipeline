-- Bad Records Table
-- Stores invalid records that failed processing

CREATE TABLE IF NOT EXISTS bad_records (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id VARCHAR(255),
    record_data JSONB NOT NULL,
    error_message TEXT,
    error_type VARCHAR(100),
    s3_key VARCHAR(500),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Create indexes for query performance
CREATE INDEX IF NOT EXISTS idx_bad_records_customer_id
    ON bad_records(customer_id);

CREATE INDEX IF NOT EXISTS idx_bad_records_created_at
    ON bad_records(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_bad_records_error_type
    ON bad_records(error_type);

CREATE INDEX IF NOT EXISTS idx_bad_records_s3_key
    ON bad_records(s3_key);

