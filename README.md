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
- Docker & Docker Compose (for local development)
- AWS CLI configured with profile `ingestro` (for dev deployment)
  ```bash
  aws configure --profile ingestro
  export AWS_PROFILE=ingestro
  ```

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

**Deployment (Local):**
- `pnpm deploy:infra` - Deploy infrastructure (S3) to LocalStack
- `pnpm deploy:processor` - Deploy processor Lambda to LocalStack
- `pnpm deploy:orchestrator` - Deploy orchestrator Lambda to LocalStack
- `pnpm setup:s3-trigger` - Set up S3 → Lambda trigger (LocalStack only)

**Deployment (AWS Dev):**
- `pnpm deploy:dev` - Deploy all services to AWS dev stage (includes database setup)
- `pnpm deploy:dev:infra` - Deploy infrastructure to AWS dev
- `pnpm deploy:dev:processor` - Deploy processor Lambda to AWS dev
- `pnpm deploy:dev:orchestrator` - Deploy orchestrator Lambda to AWS dev
- `pnpm db:rds:setup` - Set up RDS database and schema (runs automatically in `deploy:dev`)

**Note:** For AWS dev deployment:
- Set `AWS_PROFILE=ingestro` (export AWS_PROFILE=ingestro)
- Create `.env.dev` file with:
  - `POSTGRES_HOST=ingestrodb.c188ccoemu9t.eu-central-1.rds.amazonaws.com`
  - `POSTGRES_DB=ingestrodb`
  - `POSTGRES_USER=postgres`
  - `POSTGRES_PASSWORD` (your RDS password)
  - `S3_BUCKET_NAME=ingestro-bucket`
  - `AWS_REGION=eu-central-1`
  - **Do NOT set** `AWS_ENDPOINT`, `AWS_ACCESS_KEY_ID`, or `AWS_SECRET_ACCESS_KEY` (uses AWS_PROFILE/IAM)
- The deploy scripts automatically use `.env.dev` when deploying with `--stage dev`
- Database tables are created automatically during `deploy:dev` via `db:rds:setup`
- **For uploads:** Start API with `pnpm dev:api:dev` (sets `STAGE=dev` to use AWS S3)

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
- `pnpm upload:local` - Generate and upload test data (local/LocalStack)
- `pnpm upload:dev` - Generate and upload test data (AWS dev)
  - **Requires:** API running with `pnpm dev:api:dev` (uses AWS dev S3)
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

**Local (Docker):**
- Adminer: `http://localhost:8080`
- System: PostgreSQL
- Server: `postgres`
- User/Pass: `postgres`/`postgres`
- Database: `ingestro`

**RDS (AWS Dev):**
- **Using Adminer:** Open `http://localhost:8080` (Adminer from docker-compose)
  - System: PostgreSQL
  - Server: `ingestrodb.c188ccoemu9t.eu-central-1.rds.amazonaws.com`
  - Username: `postgres`
  - Password: [set when creating RDS instance - check your notes or reset via AWS]
  - Database: `postgres` (default) or `ingestrodb` (if created)
- **Using CLI:** `pnpm db:rds` (requires `psql` installed)
- **Get RDS info:** `pnpm db:rds:info` (shows username, endpoint, etc.)

**Finding RDS Credentials:**
- Username: `postgres` (from `pnpm db:rds:info`)
- Password: Set when creating RDS instance (AWS doesn't store it)
- To reset password: `aws rds modify-db-instance --db-instance-identifier ingestrodb --master-user-password NEW_PASSWORD --apply-immediately --profile ingestro`

**Setting up RDS database:**
1. Add credentials to `.env.dev`:
   ```
   POSTGRES_HOST=ingestrodb.c188ccoemu9t.eu-central-1.rds.amazonaws.com
   POSTGRES_PORT=5432
   POSTGRES_DB=ingestrodb
   POSTGRES_USER=postgres
   POSTGRES_PASSWORD=your_password_here
   ```
2. Run `pnpm db:rds:setup` to create database and schema
3. Connect via Adminer or `pnpm db:rds`

## Environment Variables

The project uses stage-specific environment files:
- `.env.local` - For local development with LocalStack (default)
- `.env.dev` - For AWS dev stage deployment

**Setup:**
- Copy `.env.example` to `.env.local` for local development
- Copy `.env.example` to `.env.dev` and update with dev-specific values (RDS endpoint, etc.)

The Serverless Framework automatically loads the appropriate `.env.{stage}` file based on the deployment stage.

**Application:**
- `NODE_ENV` - `development` or `production`
- `PORT` - API port (default: 3000)
- `LOG_LEVEL` - Logging level (default: `info`)
- `CORS_ORIGIN` - CORS allowed origins (default: `*`)

**PostgreSQL:**
- `POSTGRES_HOST` - Database host
  - Local: `localhost` or Docker service name `ingestro-postgres`
  - Dev: RDS endpoint `ingestrodb.c188ccoemu9t.eu-central-1.rds.amazonaws.com`
- `POSTGRES_PORT` - Database port (default: `5432`)
- `POSTGRES_DB` - Database name (default: `ingestro`)
- `POSTGRES_USER` - Database user (default: `postgres`)
- `POSTGRES_PASSWORD` - Database password (default: `postgres`)
- `POSTGRES_SERVICE_NAME` - Docker service name for Lambdas in local (default: `ingestro-postgres`)
- `POSTGRES_SERVICE_PORT` - Docker service port (default: `5432`)

**AWS/LocalStack:**
- `AWS_REGION` - AWS region (default: `eu-central-1`)
- `AWS_PROFILE` - AWS CLI profile name (default: empty, set to `ingestro` for dev deployment)
- `AWS_ACCESS_KEY_ID` - Access key (LocalStack only, default: `test`)
- `AWS_SECRET_ACCESS_KEY` - Secret key (LocalStack only, default: `test`)
- `S3_BUCKET_NAME` - S3 bucket name (default: `ingestro-bucket`)
- `AWS_ENDPOINT` - For host services (LocalStack only, default: `http://localhost:4566`)
- `LAMBDA_AWS_ENDPOINT` - For Lambda containers (LocalStack only, default: `http://ingestro-localstack:4566`)
- `SQS_QUEUE_URL` - SQS queue URL (LocalStack: auto-generated, Dev: from CloudFormation outputs)
- `LOCALSTACK_HOST` - LocalStack host (default: `localhost`)
- `LOCALSTACK_PORT` - LocalStack port (default: 4566)
- `LOCALSTACK_SERVICE_NAME` - Docker service name (default: `ingestro-localstack`)
- `S3_TRIGGER` - Set to `false` to skip S3 trigger setup (default: `false`, very slow in LocalStack)

**Note:** For AWS dev deployment:
- Do not set `AWS_ENDPOINT`, `AWS_ACCESS_KEY_ID`, or `AWS_SECRET_ACCESS_KEY` (use IAM roles)
- Set `AWS_PROFILE=ingestro` or use `--aws-profile ingestro` with serverless commands
- S3 triggers are automatically configured by Serverless Framework (no manual setup needed)
