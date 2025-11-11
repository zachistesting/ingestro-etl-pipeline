# Data Ingestion Pipeline

# Overview

We need to design a scalable data ingestion system to handle CSV and JSON file uploads from our enterprise customers.

The system needs to be able to process millions of rows efficiently using AWS Step Functions with Distributed Map, SQS and Lambdas. The ingestion needs to be idempotent and fault tolerant.

### Key Features

- REST API for file uploads
- Parallel processing of large files
- JSONB storage
- Data fetching

# Database Layer

We need to use PostgreSQL with JSONB storage for flexible schemas. Three main tables:

- `ingested_records` - will store processed data (id, customer_id, content_hash, record_data JSONB, s3_key, processed_at)
- `bad_records` - will store failed records (id, customer_id, record_data JSONB, error_message, error_type, s3_key, created_at)
- `s3_uploads` - will track file uploads (id, file_name, customer_id, s3_key, status, created_at, expires_at)

We need a unique constraint on (customer_id, content_hash) for idempotent ingestion. Indexes on customer_id, processed_at, and s3_key for query performance.

# Infrastructure

We need an infrastructure folder that uses Serverless Framework to provision shared AWS resources. It will set up the S3 bucket that all services use. This keeps shared infrastructure separate from service-specific resources.

# **System Architecture**

The system will consist of three main services (API, Orchestrator, and Processor) that work together to process data files.

### API Service Layer

REST API for file uploads and querying processed records.

- File upload with pre-signed S3 URLs
- Track upload status in database
- Data fetching with sorting, pagination and filtering

**Tech:** Fastify, Node.js, TypeScript. Will run as a standard web service, not serverless.

**Future considerations:**
- S3 multipart upload for very large files (out of scope for now)
- Authentication and authorization
- Enterprise SSO integration

![API Sequence Diagram](images/api-sequence-diagram.png)

### Data Orchestration Layer

- Lambda trigger will listen on S3 events and invoke Step Function
- Step Functions with Distributed Map will process files in parallel
- ItemBatcher will batch 1000 rows per worker (currently disabled - see Implementation Notes)
- Lambda workers will process batches and send to SQS
- SQS message payload size needs to be <= 1MiB to maximize data rows per message (validation not yet implemented - see Future Improvements)

**Tech:** Serverless Framework, LocalStack for local development. Lambda functions will handle S3 events and Step Functions orchestration.

**Pattern:** Queue-Based Load Leveling. Flow: LambdaTrigger -> SFN -> LambdaWorkers -> SQS Queue

Concurrency and retry will be handled at Step Functions level, so we don't need p-queue or similar libraries.

**Implementation Notes:**
- ItemBatcher is currently commented out in `serverless.yml` because LocalStack does not fully support this feature. In production AWS, ItemBatcher should be enabled to batch 1000 rows per worker for efficiency.

![Orchestratior Sequence Diagram](images/orchestrator-sequence-diagram.png)

### Data Processing Layer

- SQS will trigger processor Lambda
- Maximum Concurrency: 100 (to not overwhelm database)
- BatchSize: 100 (each Lambda will pull 100 messages)
- Process each batch: normalize dates to ISO 8601, trim strings, validate data
- Construct two arrays: validated records and failed records
- Bulk write validated records to `ingested_records` using conflict handling (content hash)
- Bulk write failed records to `bad_records`

**Tech:** Serverless Framework, LocalStack for local development. Lambda functions will consume from SQS and write to PostgreSQL.

![Processor Sequence Diagram](images/processor-sequence-diagram.png)

# Data Flow

1. Client will request upload via API
2. API will generate presigned S3 URL (expires in 1 hour)
3. Client will upload file directly to S3
4. S3 will trigger Orchestrator Lambda on file upload
5. Lambda will start Step Functions execution with file metadata
6. Step Functions will read file from S3 (ItemBatcher disabled in LocalStack, processes one row at a time)
7. Lambda workers will send records to SQS (one record per message currently; payload size validation not yet implemented)
8. Processor Lambda will consume SQS messages (100 per batch, max 100 concurrent)
9. Processor will validate/normalize data, split into valid/failed arrays
10. Bulk write valid records to ingested_records, failed to bad_records

# Key Components

**Three Services:**
- API Service - will handle file upload requests and data queries
- Orchestrator Service - will process large files via Step Functions
- Processor Service - will consume SQS messages and write to database

**AWS Services:**
- S3 - file storage
- Step Functions - orchestration with Distributed Map
- SQS - message queue for load leveling
- Lambda - serverless compute

**Database:**
- PostgreSQL with JSONB for flexible record storage
- Content hash for idempotent ingestion
- Separate tables for valid and failed records

# Implementation Overview

**Monorepo Structure:**
- Three services in `services/` folder (api, data-orchestrator, data-processor)
- Shared packages in `packages/` folder (logger, config, aws)
- Infrastructure folder for shared AWS resources
- Scripts folder for database initialization

**Service Setup:**
- API service will run as standard web service (Fastify)
- Orchestrator and Processor services will use Serverless Framework
- LocalStack for local AWS service emulation
- Docker Compose for local PostgreSQL

**Key Configuration:**
- Step Functions: MaxConcurrency 50 (removed in Production), ItemBatcher 1000 rows (disabled in LocalStack)
- Processor Lambda: MaxConcurrency 100, BatchSize 100
- Database: Connection pooling (max 2 per Lambda), batch inserts of 5000 records

**Future Improvements:**
- **SQS Message Size Validation**: Implement payload size validation to ensure messages stay within 1MiB limit. This would batch multiple records per SQS message when possible, maximizing throughput while respecting AWS SQS quotas. Currently, one record is sent per SQS message.

# Deployment Overview

**Local Development:**
- Docker Compose for PostgreSQL and LocalStack
- Serverless Framework with LocalStack plugin for AWS services
- API service will run locally with hot reload
- All services will connect to local PostgreSQL and LocalStack

**Staging/Production:**
- Serverless Framework will deploy to AWS
- Infrastructure folder will deploy shared resources first (S3 Bucket)
- Services will deploy in order: Processor (creates SQS), Orchestrator (uses SQS), API
- Environment variables via Parameter Store and Secrets Manager (Out of Scope)
