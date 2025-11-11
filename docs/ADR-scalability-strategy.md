# ADR: Scalability Strategy - Step Functions with Distributed Map

## Context

System must handle millions of rows without memory issues. Need parallel processing that scales automatically.

## Decision

Use **AWS Step Functions with Distributed Map** for parallel file processing.

**Configuration:**
- `MaxConcurrency: 50` - Limit concurrent workers (50 for Localstack, remove in production)
- `ItemBatcher: MaxItemsPerBatch: 1000` - Batch rows (disabled in LocalStack, enable in production)
- `ItemReader` - Stream and parse CSV/JSON from S3
- `ExecutionType: STANDARD` - Cost-effective

**Why:**
- No memory limits (streams from S3)
- Automatic parallelization
- Scales with file size
- Cost-effective ($0.025 per 1K state transitions)

## Alternatives Considered

- **Direct Lambda:** Rejected - memory/timeout limits
- **ECS Fargate:** Rejected - too complex/expensive
- **AWS Batch:** Rejected - too complex/expensive
- **SQS Fan-Out:** Rejected - still has Lambda memory limits
- **Kinesis:** Rejected - overkill for batch processing

## Consequences

**Pros:** Automatic scaling, no memory limits, built-in orchestration, native AWS integration

**Cons:** AWS vendor lock-in, Step Functions costs, LocalStack limitations (ItemBatcher not supported yet)

## Implementation

**Location:** `services/data-orchestrator/serverless.yml`

**Flow:**
1. S3 upload → `dataTrigger` Lambda
2. Lambda → Step Functions execution
3. Step Functions reads file via `ItemReader`
4. Batches rows (ItemBatcher disabled in LocalStack)
5. Invokes `fileChunkEnqueuer` Lambda per batch (max 50 concurrent)
6. Lambda workers → SQS
7. Processor Lambda → PostgreSQL

**Note:** ItemBatcher is commented out due to LocalStack limitations. Enable in production AWS.

## References

- [AWS Step Functions Distributed Map](https://docs.aws.amazon.com/step-functions/latest/dg/use-dist-map-orchestrate-large-scale-parallel-workloads.html)

