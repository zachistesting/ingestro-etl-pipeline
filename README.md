# Ingestro ETL Pipeline

Case study for Ingestro Staff Engineer Position - A modern ETL pipeline built with pnpm workspaces monorepo architecture.

## Documentation

- [Design Document](./docs/DESIGN_DOC.md) - System architecture and design decisions
- [Scalability Strategy ADR](./docs/ADR-scalability-strategy.md) - Architecture Decision Record for scalability approach

## Tech Stack

- **Runtime**: Node.js 20
- **Framework**: Fastify 5
- **Language**: TypeScript
- **Testing**: Vitest
- **Linting/Formatting**: Biome.js
- **Database**: PostgreSQL 16
- **Message Queue**: AWS SQS (LocalStack)
- **Storage**: AWS S3 (LocalStack)
- **Compute**: AWS Lambda (LocalStack)
- **Package Manager**: pnpm with workspaces
- **Containerization**: Docker & Docker Compose


## Prerequisites

- Node.js 20+
- pnpm (install: `npm install -g pnpm`)
- Docker & Docker Compose

## Quick Start

```bash
pnpm deploy:local
```

Installs dependencies, resets Docker, deploys infrastructure and Lambdas. S3 trigger setup is skipped by default (`S3_TRIGGER=false`). Enable with `S3_TRIGGER=true` (very slow in LocalStack).

## Run Services

```bash
# API (hot reload with tsx watch)
cd services/api && pnpm dev

# Lambdas (redeploy on changes with serverless --watch)
cd services/data-processor && pnpm dev
cd services/data-orchestrator && pnpm dev
```

## Commands

**Setup:**
- `pnpm deploy:local` - Full setup (install, docker reset, deploy all)
- `pnpm docker:up` - Start Docker services
- `pnpm docker:down` - Stop Docker services
- `pnpm docker:reset` - Reset and restart Docker

**Deployment:**
- `pnpm deploy:infra` - Deploy infrastructure (S3, SQS)
- `pnpm deploy:processor` - Deploy processor Lambda
- `pnpm deploy:orchestrator` - Deploy orchestrator Lambda
- `pnpm setup:s3-trigger` - Set up S3 → Lambda trigger

**Development:**
- `pnpm dev` - Deploy and start API
- `pnpm dev:api` - Start API only
- `pnpm build` - Build all services
- `pnpm test` - Run all tests
- `pnpm test:watch` - Run tests in watch mode
- `pnpm test:ui` - Run tests with UI
- `pnpm lint` - Lint all services
- `pnpm lint:fix` - Fix linting issues
- `pnpm format` - Format code

**Testing:**
- `pnpm generate:data` - Generate test data files
- `pnpm upload:test` - Generate and upload test data
- `pnpm upload:test:monitor` - Upload and monitor processing
- `pnpm upload:file` - Upload specific file
- `pnpm upload:status` - Check upload status

**Monitoring:**
- `pnpm monitor:orchestrator` - Monitor orchestrator (SFN, SQS, Lambdas)
- `pnpm monitor` - Monitor Step Function execution
- `pnpm check:sfn` - Check Step Function executions
- `pnpm tail:sfn` - Tail Step Function logs
- `pnpm trigger:data` - Manually trigger data trigger Lambda
- `pnpm sqs:send` - Send test messages to SQS
- `pnpm sqs:purge` - Purge SQS queue

## API Endpoints

**Health:**
- `GET /health` - Health check
- `GET /health/ready` - Readiness check

**Upload:**
- `POST /upload` - Create presigned S3 upload URL
  Body: `{ fileName, customerId, contentType }`
- `GET /upload/:uploadId/status` - Get upload status

**Records:**
- `GET /records` - Query ingested records
  Query: `customerId`, `startDate`, `endDate`, `s3Key`, `page`, `limit`, `sortBy`, `sortOrder`

## Services

**API** (`services/api`) - Fastify REST API
- Run: `cd services/api && pnpm dev`

**Data Processor** (`services/data-processor`) - SQS → PostgreSQL Lambda
- Deploy: `pnpm deploy:processor`

**Data Orchestrator** (`services/data-orchestrator`) - S3 → Step Functions → SQS Lambda
- Deploy: `pnpm deploy:orchestrator`
- Setup trigger: `pnpm setup:s3-trigger` (only if `S3_TRIGGER=true`)

## Docker

- Start: `docker compose up -d`
- Logs: `docker compose logs -f`
- Stop: `docker compose down`
- Reset: `docker compose down -v`

## Database

Adminer: `http://localhost:8080`
- System: PostgreSQL
- Server: `postgres`
- User/Pass: `postgres`/`postgres`
- Database: `ingestro`

## Environment Variables

Copy `.env.example` to `.env`

**Application:**
- `NODE_ENV` - `development` or `production`
- `PORT` - API port (default: 3000)
- `LOG_LEVEL` - Logging level (default: `info`)
- `CORS_ORIGIN` - CORS allowed origins (default: `*`)

**PostgreSQL:**
- `POSTGRES_HOST` - For host services (default: `localhost`)
- `POSTGRES_PORT` - Database port (default: 5432)
- `POSTGRES_DB` - Database name (default: `ingestro`)
- `POSTGRES_USER` - Database user (default: `postgres`)
- `POSTGRES_PASSWORD` - Database password (default: `postgres`)
- `POSTGRES_SERVICE_NAME` - Docker service name for Lambdas (default: `ingestro-postgres`)
- `POSTGRES_SERVICE_PORT` - Docker service port (default: 5432)

**AWS/LocalStack:**
- `AWS_REGION` - AWS region (default: `eu-central-1`)
- `AWS_ACCESS_KEY_ID` - Access key (default: `test` for LocalStack)
- `AWS_SECRET_ACCESS_KEY` - Secret key (default: `test` for LocalStack)
- `S3_BUCKET_NAME` - S3 bucket name (default: `ingestro-bucket`)
- `AWS_ENDPOINT` - For host services (default: `http://localhost:4566`)
- `LAMBDA_AWS_ENDPOINT` - For Lambda containers (default: `http://ingestro-localstack:4566`)
- `LOCALSTACK_HOST` - LocalStack host (default: `localhost`)
- `LOCALSTACK_PORT` - LocalStack port (default: 4566)
- `LOCALSTACK_SERVICE_NAME` - Docker service name (default: `ingestro-localstack`)
- `S3_TRIGGER` - Set to `false` to skip S3 trigger setup (default: `false`, very slow in LocalStack)
