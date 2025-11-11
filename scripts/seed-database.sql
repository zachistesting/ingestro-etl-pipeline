-- Seed database with test data for pagination and filter testing

-- Insert 50 test records with different customers, s3_keys, and dates
DO $$
DECLARE
    i INTEGER;
    customer_id_val VARCHAR;
    s3_key_val VARCHAR;
    record_data JSONB;
    content_hash_val VARCHAR;
    processed_at_val TIMESTAMP WITH TIME ZONE;
    customers TEXT[] := ARRAY['customer-001', 'customer-002', 'customer-003'];
    s3_keys TEXT[] := ARRAY[
        'uploads/customer-001/file1.csv',
        'uploads/customer-001/file2.json',
        'uploads/customer-002/file1.csv',
        'uploads/customer-003/file1.json'
    ];
BEGIN
    FOR i IN 0..49 LOOP
        customer_id_val := customers[1 + (i % array_length(customers, 1))];
        s3_key_val := s3_keys[1 + (i % array_length(s3_keys, 1))];
        processed_at_val := NOW() - (i || ' minutes')::INTERVAL;

        record_data := jsonb_build_object(
            'id', 'record-' || lpad(i::TEXT, 4, '0'),
            'name', 'Test Record ' || i,
            'value', i * 10,
            'timestamp', processed_at_val::TEXT,
            'category', CASE (i % 3)
                WHEN 0 THEN 'A'
                WHEN 1 THEN 'B'
                ELSE 'C'
            END
        );

        content_hash_val := encode(sha256(record_data::TEXT::bytea), 'hex');

        INSERT INTO ingested_records (
            customer_id,
            content_hash,
            record_data,
            s3_key,
            processed_at
        ) VALUES (
            customer_id_val,
            content_hash_val,
            record_data,
            s3_key_val,
            processed_at_val
        )
        ON CONFLICT (customer_id, content_hash) DO NOTHING;
    END LOOP;
END $$;

SELECT 'Seeded ' || COUNT(*) || ' records' FROM ingested_records;

