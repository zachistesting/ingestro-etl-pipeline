# Upload Flow Test Scripts

Scripts to test the upload flow end-to-end.

## Prerequisites

- API server running on `http://localhost:3000` (or set `API_URL` environment variable)
- `curl` installed
- `jq` installed (optional, for pretty JSON output)

## Scripts

### `generate-and-upload.sh` - Generate Data and Upload

Generates test data using the data generator and then uploads it:
1. Generates test data with provided arguments
2. Creates upload URL via API
3. Uploads file to S3 using presigned URL
4. Checks upload status

**Usage:**
```bash
./generate-and-upload.sh [customer_id] [generate-args...]
```

**Examples:**
```bash
# Default: 1000 rows CSV, uses default customer: test-customer-123
./generate-and-upload.sh

# With customer ID
./generate-and-upload.sh customer-123

# Custom rows and format
./generate-and-upload.sh customer-123 --rows 5000 --format csv
./generate-and-upload.sh customer-123 --size 10 --format json

# With custom output path
./generate-and-upload.sh customer-123 --rows 10000 --format csv --output my-test.csv
```

### `test-upload.sh` - Full Upload Flow

Tests the complete upload flow for an existing file:
1. Creates upload URL via API
2. Uploads file to S3 using presigned URL
3. Checks upload status

**Usage:**
```bash
./test-upload.sh <file_path> [customer_id] [content_type]
```

**Examples:**
```bash
# Auto-detect content type from extension (uses default customer: test-customer-123)
./test-upload.sh sample-data.csv
./test-upload.sh sample-data.json

# With customer ID
./test-upload.sh sample-data.csv customer-123
./test-upload.sh sample-data.json customer-123

# Explicitly specify content type
./test-upload.sh myfile.csv customer-123 text/csv
./test-upload.sh myfile.json customer-123 application/json
```

### `create-upload.sh` - Create Upload URL Only

Creates an upload URL and returns the presigned URL for manual upload.

**Usage:**
```bash
./create-upload.sh <file_name> [customer_id] <content_type>
```

**Example:**
```bash
./create-upload.sh test-data.csv customer-123 text/csv
# Or without customer_id (uses default: test-customer-123)
./create-upload.sh test-data.csv text/csv
```

### `test-status.sh` - Check Upload Status

Checks the status of an existing upload.

**Usage:**
```bash
./test-status.sh <upload_id>
```

**Example:**
```bash
./test-status.sh 123e4567-e89b-12d3-a456-426614174000
```

## Quick Start

### Using pnpm commands (recommended):

```bash
# Generate data and upload (default: 1000 rows CSV, uses default customer: test-customer-123)
pnpm upload:test

# Generate and upload with customer ID
pnpm upload:test customer-123

# Generate and upload with custom arguments
pnpm upload:test customer-123 --rows 5000 --format csv
pnpm upload:test customer-123 --size 10 --format json
pnpm upload:test customer-123 --rows 10000 --format csv --output custom-file.csv

# Quick shortcuts for common formats (uses default customer: test-customer-123)
pnpm upload:test:csv    # Generate 1000 rows CSV and upload
pnpm upload:test:json  # Generate 1000 rows JSON and upload

# Upload an existing file (without generating)
pnpm upload:test:file <file_path> [customer_id] [content_type]

# Create upload URL only
pnpm upload:create <file_name> [customer_id] <content_type>

# Check upload status
pnpm upload:status <upload_id>
```

**Generate script arguments:**
- `--rows <number>` - Number of records to generate
- `--size <MB>` - Target file size in megabytes
- `--format <type>` - Output format: `json` or `csv` (default: `json`)
- `--output <path>` - Output file path (default: auto-generated in `test-data/`)

### Using scripts directly:

1. Make scripts executable:
```bash
chmod +x scripts/upload-data/*.sh
```

2. Test with sample data:
```bash
# Test CSV upload (uses default customer: test-customer-123)
cd scripts/upload-data
./test-upload.sh sample-data.csv

# Test JSON upload with customer ID
./test-upload.sh sample-data.json customer-123
```

3. Or use your own files:
```bash
./test-upload.sh /path/to/your/file.csv customer-123
```

## Environment Variables

- `API_URL` - API base URL (default: `http://localhost:3000`)

**Example:**
```bash
API_URL=http://localhost:3000 ./test-upload.sh sample-data.csv
```

## Manual Upload Flow

If you want to do it step by step:

1. **Create upload URL:**
```bash
./create-upload.sh myfile.csv customer-123 text/csv
# Or without customer_id (uses default: test-customer-123)
./create-upload.sh myfile.csv text/csv
```

2. **Upload file using the presigned URL:**
```bash
curl -X PUT "<presigned_url>" \
  -H "Content-Type: text/csv" \
  -T myfile.csv
```

3. **Check status:**
```bash
./test-status.sh <upload_id>
```

## Supported Content Types

- `application/json` - For JSON files
- `text/csv` - For CSV files

## Troubleshooting

- **Connection refused**: Make sure the API server is running
- **404 Not Found**: Check that the upload ID is correct
- **Upload failed**: Verify the presigned URL hasn't expired (default: 1 hour)
- **Status stuck on "pending"**: Wait a moment and check again, or verify the file was uploaded to S3

