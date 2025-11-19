#!/bin/bash

# Generate test file, upload to S3, and monitor orchestration flow in real-time
# Usage: ./scripts/monitor-orchestrator.sh [options]
# Example: ./scripts/monitor-orchestrator.sh --customer-id customer123 --rows 1000 --format csv --duration 60

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
BUCKET_NAME="${S3_BUCKET_NAME:-ingestro-bucket}"

# Resource names
STATE_MACHINE_NAME="ingestro-data-orchestrator-local-workflow"
QUEUE_NAME="ingestro-data-processor-local-file-chunk-processing-queue"
ENQUEUER_FUNCTION="ingestro-data-orchestrator-local-fileChunkEnqueuer"

# Default parameters
CUSTOMER_ID="test-customer-$(date +%s)"
MONITOR_DURATION=60
GENERATE_ARGS=""

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

# Help function
show_help() {
  cat << EOF
${CYAN}Orchestrator Monitor - Generate, Upload & Monitor${NC}

Usage:
  $0 [options]

Options:
  -c, --customer-id <id>    Customer ID (default: test-customer-<timestamp>)
  -d, --duration <seconds>  Monitoring duration in seconds (default: 60)
  -h, --help                Show this help message

Generate Options (passed to generate:data):
  -r, --rows <number>       Number of records to generate
  -s, --size <MB>           Target file size in megabytes
  -f, --format <type>       Output format: json or csv (default: json)
  -o, --output <path>       Output file path (default: auto-generated)

Examples:
  # Basic usage with defaults
  $0

  # Custom customer ID and rows
  $0 --customer-id customer123 --rows 1000 --format csv

  # Monitor for 120 seconds
  $0 --duration 120 --rows 5000 --format json

  # Generate by file size
  $0 --customer-id customer456 --size 10 --format csv --duration 90

EOF
}

# Parse named parameters
while [[ $# -gt 0 ]]; do
  case $1 in
    -c|--customer-id)
      CUSTOMER_ID="$2"
      shift 2
      ;;
    -d|--duration)
      MONITOR_DURATION="$2"
      shift 2
      ;;
    -r|--rows)
      GENERATE_ARGS="$GENERATE_ARGS --rows $2"
      shift 2
      ;;
    -s|--size)
      GENERATE_ARGS="$GENERATE_ARGS --size $2"
      shift 2
      ;;
    -f|--format)
      GENERATE_ARGS="$GENERATE_ARGS --format $2"
      shift 2
      ;;
    -o|--output)
      GENERATE_ARGS="$GENERATE_ARGS --output $2"
      shift 2
      ;;
    -h|--help)
      show_help
      exit 0
      ;;
    *)
      echo -e "${RED}Error: Unknown option: $1${NC}"
      echo ""
      show_help
      exit 1
      ;;
  esac
done

# Set default generate args if none provided
if [ -z "$GENERATE_ARGS" ]; then
  GENERATE_ARGS="--rows 100 --format csv"
fi

# Extract format from generate args for content type determination
FORMAT=""
if echo "$GENERATE_ARGS" | grep -q -- "--format"; then
  FORMAT=$(echo "$GENERATE_ARGS" | sed -n 's/.*--format[[:space:]]\+\([^[:space:]]*\).*/\1/p')
fi
if [ -z "$FORMAT" ]; then
  # Default to csv if not specified
  FORMAT="csv"
fi

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Orchestrator Monitor - Generate, Upload & Monitor${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Configuration:${NC}"
echo "  Customer ID: $CUSTOMER_ID"
echo "  Generate Args: $GENERATE_ARGS"
echo "  Format: $FORMAT"
echo "  Bucket: $BUCKET_NAME"
echo "  Monitor Duration: ${MONITOR_DURATION}s"
echo ""

# Step 1: Generate test file
echo -e "${YELLOW}Step 1: Generating test file...${NC}"
cd "$PROJECT_ROOT"

# Get timestamp of most recent file before generation
BEFORE_TIMESTAMP=$(stat -c %Y "$PROJECT_ROOT/test-data"/test-data-*.* 2>/dev/null | sort -n | tail -n1 || echo "0")

# Generate test data
if ! pnpm generate:data $GENERATE_ARGS > /dev/null 2>&1; then
  echo -e "${RED}✗ Failed to generate test data${NC}"
  exit 1
fi

# Find the most recently created/modified file
GENERATED_FILE=$(ls -t "$PROJECT_ROOT/test-data"/test-data-*.* 2>/dev/null | head -n1)

if [ -z "$GENERATED_FILE" ] || [ ! -f "$GENERATED_FILE" ]; then
  echo -e "${RED}✗ Could not find generated file${NC}"
  exit 1
fi

FILE_NAME=$(basename "$GENERATED_FILE")
S3_KEY="uploads/$CUSTOMER_ID/$FILE_NAME"

echo -e "${GREEN}✓ Generated: $FILE_NAME${NC}"
echo ""

# Step 2: Upload to S3 (this will trigger the S3 event)
echo -e "${YELLOW}Step 2: Uploading to S3...${NC}"

# Determine format from file extension (override if not set or incorrect)
if [[ "$GENERATED_FILE" == *.json ]]; then
  FORMAT="json"
elif [[ "$GENERATED_FILE" == *.csv ]]; then
  FORMAT="csv"
elif [ -z "$FORMAT" ]; then
  FORMAT="csv"  # Default fallback
fi

# Determine content type
if [[ "$FORMAT" == "csv" ]]; then
  CONTENT_TYPE="text/csv"
elif [[ "$FORMAT" == "json" ]]; then
  CONTENT_TYPE="application/json"
else
  CONTENT_TYPE="application/octet-stream"
fi

# Upload directly to S3
echo -e "${BLUE}Uploading to: s3://$BUCKET_NAME/$S3_KEY${NC}"
if ! aws s3 cp "$GENERATED_FILE" "s3://$BUCKET_NAME/$S3_KEY" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --content-type "$CONTENT_TYPE" \
  --no-verify-ssl 2>&1; then
  echo -e "${RED}✗ Failed to upload file to S3${NC}"
  echo ""
  echo -e "${YELLOW}Tip: Make sure LocalStack is running and the bucket exists${NC}"
  echo "  Run: pnpm docker:up"
  echo "  Or create bucket: aws s3 mb s3://$BUCKET_NAME --endpoint-url $ENDPOINT --region $REGION"
  exit 1
fi

echo -e "${GREEN}✓ Uploaded to S3: s3://$BUCKET_NAME/$S3_KEY${NC}"
echo ""

# Wait a moment for S3 event to trigger
echo -e "${YELLOW}Waiting for S3 event to trigger...${NC}"
sleep 3

# Get state machine ARN
STATE_MACHINE_ARN=$(aws stepfunctions list-state-machines \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null | \
  jq -r ".stateMachines[]? | select(.name == \"$STATE_MACHINE_NAME\") | .stateMachineArn" | head -1)

if [ -z "$STATE_MACHINE_ARN" ] || [ "$STATE_MACHINE_ARN" = "null" ]; then
  echo -e "${RED}✗ State machine '$STATE_MACHINE_NAME' not found${NC}"
  echo "  Deploy the orchestrator: pnpm deploy:orchestrator"
  exit 1
fi

# Get SQS queue URL
QUEUE_URL=$(aws sqs get-queue-url \
  --queue-name "$QUEUE_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output text 2>/dev/null || echo "")

if [ -z "$QUEUE_URL" ]; then
  echo -e "${RED}✗ SQS Queue not found: $QUEUE_NAME${NC}"
  exit 1
fi

# Find the latest execution (should be the one we just triggered)
echo -e "${YELLOW}Finding Step Function execution...${NC}"
sleep 2

LATEST_EXECUTION_ARN=$(aws stepfunctions list-executions \
  --state-machine-arn "$STATE_MACHINE_ARN" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --max-results 1 \
  --output json 2>/dev/null | \
  jq -r '.executions[0].executionArn // empty')

if [ -z "$LATEST_EXECUTION_ARN" ] || [ "$LATEST_EXECUTION_ARN" = "null" ]; then
  echo -e "${YELLOW}⚠ No execution found yet, monitoring will start anyway${NC}"
  LATEST_EXECUTION_ARN=""
fi

echo -e "${GREEN}✓ Starting real-time monitoring...${NC}"
echo ""
echo -e "${CYAN}Press Ctrl+C to stop monitoring early${NC}"
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Real-Time Monitor - File: $S3_KEY${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Initialize counters and tracking
LAST_ENQUEUER_COUNT=0
LAST_PROCESSOR_COUNT=0
LAST_QUEUE_VISIBLE=0
LAST_QUEUE_IN_FLIGHT=0
INITIAL_QUEUE_VISIBLE=0
PROCESSOR_FUNCTION="ingestro-data-processor-local-fileChunkProcessor"
PROCESSOR_LOG_GROUP="/aws/lambda/$PROCESSOR_FUNCTION"
ENQUEUER_FUNCTION="ingestro-data-orchestrator-local-fileChunkEnqueuer"
ENQUEUER_LOG_GROUP="/aws/lambda/$ENQUEUER_FUNCTION"

# Monitoring loop
START_TIME=$(date +%s)
END_TIME=$((START_TIME + MONITOR_DURATION))
LAST_LOG_TIME=$(date -u +%s)000  # Milliseconds since epoch for CloudWatch logs
LAST_ENQUEUER_LOG_TIME=$LAST_LOG_TIME

# Get initial queue depth
INITIAL_QUEUE_ATTR=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null || echo "{}")
INITIAL_QUEUE_VISIBLE=$(echo "$INITIAL_QUEUE_ATTR" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')

while [ $(date +%s) -lt $END_TIME ]; do
  CURRENT_TIME=$(date +%H:%M:%S)
  ELAPSED=$(( $(date +%s) - START_TIME ))

  echo -e "${YELLOW}[$CURRENT_TIME]${NC} Update (${ELAPSED}s elapsed)"
  echo ""

  # Step Function Execution Status
  if [ -n "$LATEST_EXECUTION_ARN" ]; then
    echo -e "${YELLOW}📊 Step Function Execution:${NC}"
    EXECUTION=$(aws stepfunctions describe-execution \
      --execution-arn "$LATEST_EXECUTION_ARN" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --output json 2>/dev/null || echo "{}")

    STATUS=$(echo "$EXECUTION" | jq -r '.status // "UNKNOWN"')
    START_DATE=$(echo "$EXECUTION" | jq -r '.startDate // "N/A"')

    case "$STATUS" in
      "RUNNING")
        STATUS_COLOR="${YELLOW}⏳"
        ;;
      "SUCCEEDED")
        STATUS_COLOR="${GREEN}✓"
        ;;
      "FAILED"|"ABORTED"|"TIMED_OUT")
        STATUS_COLOR="${RED}✗"
        ;;
      *)
        STATUS_COLOR="${BLUE}?"
        ;;
    esac

    echo -e "  Status: ${STATUS_COLOR} ${STATUS}${NC}"
    echo -e "  Started: ${BLUE}$START_DATE${NC}"

    # Get execution history to count fileChunkEnqueuer invocations
    # Use larger max-results to get all events
    HISTORY=$(aws stepfunctions get-execution-history \
      --execution-arn "$LATEST_EXECUTION_ARN" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --reverse-order \
      --max-results 1000 \
      --output json 2>/dev/null || echo "{}")

    # Try multiple methods to count fileChunkEnqueuer invocations
    # Method 1: LambdaFunctionSucceeded events
    ENQUEUER_INVOCATIONS=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "LambdaFunctionSucceeded" and (.lambdaFunctionSucceededEventDetails.functionName // "" | contains("fileChunkEnqueuer")))] | length')

    # Method 2: TaskStateExited events for InvokeChunkEnqueuer
    if [ -z "$ENQUEUER_INVOCATIONS" ] || [ "$ENQUEUER_INVOCATIONS" = "null" ] || [ "$ENQUEUER_INVOCATIONS" = "0" ]; then
      ENQUEUER_INVOCATIONS=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskStateExited" and (.stateExitedEventDetails.name // "" | contains("InvokeChunkEnqueuer")))] | length')
    fi

    # Method 3: TaskSucceeded events (LocalStack might use this)
    if [ -z "$ENQUEUER_INVOCATIONS" ] || [ "$ENQUEUER_INVOCATIONS" = "null" ] || [ "$ENQUEUER_INVOCATIONS" = "0" ]; then
      ENQUEUER_INVOCATIONS=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskSucceeded" and (.taskSucceededEventDetails.resource // "" | contains("fileChunkEnqueuer")))] | length')
    fi

    # Method 4: Count by task resource ARN
    if [ -z "$ENQUEUER_INVOCATIONS" ] || [ "$ENQUEUER_INVOCATIONS" = "null" ] || [ "$ENQUEUER_INVOCATIONS" = "0" ]; then
      ENQUEUER_INVOCATIONS=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskSucceeded" and (.taskSucceededEventDetails.resource // "" | contains("lambda:invoke")))] | length')
    fi

    if [ -z "$ENQUEUER_INVOCATIONS" ] || [ "$ENQUEUER_INVOCATIONS" = "null" ]; then
      ENQUEUER_INVOCATIONS=0
    fi

    # Count Lambda task started events as well (for in-progress)
    ENQUEUER_STARTED=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "LambdaFunctionStarted" and (.lambdaFunctionStartedEventDetails.functionName // "" | contains("fileChunkEnqueuer")))] | length')

    # Fallback: Count TaskStateEntered events
    if [ -z "$ENQUEUER_STARTED" ] || [ "$ENQUEUER_STARTED" = "null" ] || [ "$ENQUEUER_STARTED" = "0" ]; then
      ENQUEUER_STARTED=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskStateEntered" and (.stateEnteredEventDetails.name // "" | contains("InvokeChunkEnqueuer")))] | length')
    fi

    # Fallback: TaskStarted events
    if [ -z "$ENQUEUER_STARTED" ] || [ "$ENQUEUER_STARTED" = "null" ] || [ "$ENQUEUER_STARTED" = "0" ]; then
      ENQUEUER_STARTED=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskStarted" and (.taskStartedEventDetails.resource // "" | contains("lambda:invoke")))] | length')
    fi

    if [ -z "$ENQUEUER_STARTED" ] || [ "$ENQUEUER_STARTED" = "null" ]; then
      ENQUEUER_STARTED=0
    fi

    # Fallback: Track via CloudWatch logs if Step Function events don't work
    # Use Step Function execution start time to fetch logs (convert ISO 8601 to milliseconds since epoch)
    CURRENT_ENQUEUER_LOG_TIME=$(date -u +%s)000
    # If we have a start date, use it; otherwise use 5 minutes before monitoring started
    if [ -n "$START_DATE" ] && [ "$START_DATE" != "N/A" ]; then
      # Convert ISO 8601 date to milliseconds since epoch (works on Linux)
      # Format: 2025-11-10T01:16:01.202917+01:00 -> 2025-11-10T01:16:01
      START_DATE_CLEAN=$(echo "$START_DATE" | sed 's/\.[0-9]*//' | sed 's/[+-][0-9][0-9]:[0-9][0-9]$//')
      EXECUTION_START_TIME=$(date -u -d "$START_DATE_CLEAN" +%s 2>/dev/null || echo "")
      if [ -n "$EXECUTION_START_TIME" ] && [ "$EXECUTION_START_TIME" != "" ]; then
        EXECUTION_START_TIME_MS=$((EXECUTION_START_TIME * 1000))
        # Use execution start time minus 10 seconds to catch any early logs
        ENQUEUER_LOG_START_TIME=$((EXECUTION_START_TIME_MS - 10000))
      else
        # Fallback: 5 minutes before monitoring started
        ENQUEUER_LOG_START_TIME=$((LAST_ENQUEUER_LOG_TIME - 300000))
      fi
    else
      # Fallback: 5 minutes before monitoring started
      ENQUEUER_LOG_START_TIME=$((LAST_ENQUEUER_LOG_TIME - 300000))
    fi

    ENQUEUER_LOGS=$(aws logs filter-log-events \
      --log-group-name "$ENQUEUER_LOG_GROUP" \
      --start-time "$ENQUEUER_LOG_START_TIME" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --output json 2>/dev/null || echo "{}")

    ENQUEUER_LOG_INVOCATIONS=$(echo "$ENQUEUER_LOGS" | jq '[.events[]? | select(.message | contains("Successfully enqueued batch to SQS"))] | length')
    if [ -z "$ENQUEUER_LOG_INVOCATIONS" ] || [ "$ENQUEUER_LOG_INVOCATIONS" = "null" ]; then
      ENQUEUER_LOG_INVOCATIONS=0
    fi

    # Use the higher count (Step Function or CloudWatch logs)
    if [ "$ENQUEUER_LOG_INVOCATIONS" -gt "$ENQUEUER_INVOCATIONS" ]; then
      ENQUEUER_INVOCATIONS=$ENQUEUER_LOG_INVOCATIONS
    fi

    # Calculate delta
    ENQUEUER_DELTA=$((ENQUEUER_INVOCATIONS - LAST_ENQUEUER_COUNT))
    LAST_ENQUEUER_COUNT=$ENQUEUER_INVOCATIONS

    # Update last log time for next iteration
    LAST_ENQUEUER_LOG_TIME=$CURRENT_ENQUEUER_LOG_TIME

    echo -e "  fileChunkEnqueuer Invocations: ${BLUE}$ENQUEUER_INVOCATIONS${NC}"
    if [ "$ENQUEUER_DELTA" -gt 0 ]; then
      echo -e "    ${GREEN}+$ENQUEUER_DELTA since last check${NC}"
    fi
    if [ "$ENQUEUER_STARTED" -gt "$ENQUEUER_INVOCATIONS" ]; then
      IN_PROGRESS=$((ENQUEUER_STARTED - ENQUEUER_INVOCATIONS))
      echo -e "    ${YELLOW}$IN_PROGRESS in progress${NC}"
    fi
  else
    echo -e "${YELLOW}📊 Step Function Execution:${NC}"
    echo -e "  ${YELLOW}Waiting for execution to start...${NC}"

    # Try to find latest execution
    LATEST_EXECUTION_ARN=$(aws stepfunctions list-executions \
      --state-machine-arn "$STATE_MACHINE_ARN" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --max-results 1 \
      --output json 2>/dev/null | \
      jq -r '.executions[0].executionArn // empty')
  fi

  echo ""

  # SQS Queue Metrics
  echo -e "${YELLOW}📬 SQS Queue Depth:${NC}"
  ATTRIBUTES=$(aws sqs get-queue-attributes \
    --queue-url "$QUEUE_URL" \
    --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null || echo "{}")

  VISIBLE=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
  IN_FLIGHT=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessagesNotVisible // "0"')

  # Fallback: Estimate enqueuer invocations from SQS queue growth (each enqueuer sends 1 message)
  if [ "$ENQUEUER_INVOCATIONS" = "0" ] && [ "$VISIBLE" -gt "$INITIAL_QUEUE_VISIBLE" ]; then
    ESTIMATED_ENQUEUERS=$((VISIBLE + IN_FLIGHT - INITIAL_QUEUE_VISIBLE))
    if [ "$ESTIMATED_ENQUEUERS" -gt 0 ]; then
      echo -e "  ${YELLOW}Note: Estimated ${BLUE}~$ESTIMATED_ENQUEUERS${YELLOW} fileChunkEnqueuer invocations (from SQS queue growth)${NC}"
    fi
  fi

  # Calculate deltas
  VISIBLE_DELTA=$((VISIBLE - LAST_QUEUE_VISIBLE))
  IN_FLIGHT_DELTA=$((IN_FLIGHT - LAST_QUEUE_IN_FLIGHT))

  LAST_QUEUE_VISIBLE=$VISIBLE
  LAST_QUEUE_IN_FLIGHT=$IN_FLIGHT

  echo -e "  Visible: ${BLUE}$VISIBLE${NC}"
  if [ "$VISIBLE_DELTA" -gt 0 ]; then
    echo -e "    ${GREEN}+$VISIBLE_DELTA since last check${NC}"
  elif [ "$VISIBLE_DELTA" -lt 0 ]; then
    echo -e "    ${GREEN}$VISIBLE_DELTA (processed)${NC}"
  fi

  echo -e "  In-flight: ${YELLOW}$IN_FLIGHT${NC}"
  if [ "$IN_FLIGHT_DELTA" -gt 0 ]; then
    echo -e "    ${YELLOW}+$IN_FLIGHT_DELTA since last check${NC}"
  elif [ "$IN_FLIGHT_DELTA" -lt 0 ]; then
    echo -e "    ${GREEN}$IN_FLIGHT_DELTA (completed)${NC}"
  fi

  echo ""

  # Track fileChunkProcessor Lambda invocations via CloudWatch logs
  echo -e "${YELLOW}⚡ fileChunkProcessor Lambda:${NC}"

  # Get recent CloudWatch logs for fileChunkProcessor
  CURRENT_LOG_TIME=$(date -u +%s)000
  LOGS=$(aws logs filter-log-events \
    --log-group-name "$PROCESSOR_LOG_GROUP" \
    --start-time "$LAST_LOG_TIME" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null || echo "{}")

  # Count invocations and extract record counts
  PROCESSOR_INVOCATIONS=$(echo "$LOGS" | jq '[.events[]? | select(.message | contains("Processing SQS batch event"))] | length')
  if [ -z "$PROCESSOR_INVOCATIONS" ] || [ "$PROCESSOR_INVOCATIONS" = "null" ]; then
    PROCESSOR_INVOCATIONS=0
  fi

  # Extract record counts from logs
  TOTAL_RECORDS_PROCESSED=0
  PROCESSOR_DETAILS=""

  if [ "$PROCESSOR_INVOCATIONS" -gt 0 ]; then
    # Get record counts from "Successfully processed all SQS messages" logs
    # Pino logs are structured JSON - parse the entire log event
    PROCESSOR_LOG_EVENTS=$(echo "$LOGS" | jq -c '.events[]? | select(.message | contains("Successfully processed all SQS messages"))' 2>/dev/null || echo "")

    if [ -n "$PROCESSOR_LOG_EVENTS" ]; then
      PROCESSOR_INDEX=1
      while IFS= read -r log_event; do
        if [ -n "$log_event" ] && [ "$log_event" != "null" ] && [ "$log_event" != "" ]; then
          RECORD_COUNT=0
          MESSAGE_COUNT=0

          # Pino logs are JSON strings in the message field - parse it first
          # CloudWatch log event structure: { "message": "{\"level\":30,...}", "timestamp": ... }
          # The message field contains a JSON string that needs to be parsed
          RECORD_COUNT=$(echo "$log_event" | jq -r 'try (.message | fromjson | .totalInserted) // 0' 2>/dev/null || echo "0")
          MESSAGE_COUNT=$(echo "$log_event" | jq -r 'try (.message | fromjson | .messageCount) // 0' 2>/dev/null || echo "0")

          # Fallback: try top level of log event (if CloudWatch exposes it directly)
          if [ "$RECORD_COUNT" = "0" ] || [ "$RECORD_COUNT" = "null" ]; then
            RECORD_COUNT=$(echo "$log_event" | jq -r '.totalInserted // 0' 2>/dev/null || echo "0")
            MESSAGE_COUNT=$(echo "$log_event" | jq -r '.processedMessages // 0' 2>/dev/null || echo "0")
          fi

          # Fallback: extract from text using grep
          if [ "$RECORD_COUNT" = "0" ] || [ "$RECORD_COUNT" = "null" ]; then
            RECORD_COUNT=$(echo "$log_event" | grep -oE '"totalInserted":[0-9]+' | grep -oE '[0-9]+' | head -1 || echo "0")
            MESSAGE_COUNT=$(echo "$log_event" | grep -oE '"messageCount":[0-9]+' | grep -oE '[0-9]+' | head -1 || echo "0")
            if [ "$MESSAGE_COUNT" = "0" ]; then
              MESSAGE_COUNT=$(echo "$log_event" | grep -oE '"processedMessages":[0-9]+' | grep -oE '[0-9]+' | head -1 || echo "0")
            fi
          fi

          if [ "$RECORD_COUNT" != "0" ] && [ "$RECORD_COUNT" != "null" ]; then
            TOTAL_RECORDS_PROCESSED=$((TOTAL_RECORDS_PROCESSED + RECORD_COUNT))
            if [ -z "$PROCESSOR_DETAILS" ]; then
              PROCESSOR_DETAILS="  • Processor #$PROCESSOR_INDEX processed ${BLUE}$RECORD_COUNT${NC} records (from $MESSAGE_COUNT SQS messages)"
            else
              PROCESSOR_DETAILS="$PROCESSOR_DETAILS\n  • Processor #$PROCESSOR_INDEX processed ${BLUE}$RECORD_COUNT${NC} records (from $MESSAGE_COUNT SQS messages)"
            fi
            PROCESSOR_INDEX=$((PROCESSOR_INDEX + 1))
          fi
        fi
      done <<< "$PROCESSOR_LOG_EVENTS"
    fi
  fi

  PROCESSOR_DELTA=$((PROCESSOR_INVOCATIONS - LAST_PROCESSOR_COUNT))
  LAST_PROCESSOR_COUNT=$PROCESSOR_INVOCATIONS

  echo -e "  Total Invocations: ${BLUE}$PROCESSOR_INVOCATIONS${NC}"
  if [ "$PROCESSOR_DELTA" -gt 0 ]; then
    echo -e "    ${GREEN}+$PROCESSOR_DELTA new since last check${NC}"
  fi
  if [ "$TOTAL_RECORDS_PROCESSED" -gt 0 ]; then
    echo -e "  Total Records Processed: ${BLUE}$TOTAL_RECORDS_PROCESSED${NC}"
  fi

  if [ -n "$PROCESSOR_DETAILS" ]; then
    echo -e "  ${YELLOW}Recent Processors:${NC}"
    echo -e "$PROCESSOR_DETAILS"
  fi

  # Track fileChunkEnqueuer record counts from Step Function history and CloudWatch logs
  echo ""
  echo -e "${YELLOW}📤 fileChunkEnqueuer → SQS Messages:${NC}"

  # First, try to get details from CloudWatch logs (more reliable for LocalStack)
  ENQUEUER_LOG_DETAILS=""
  TOTAL_ENQUEUER_RECORDS=0
  ENQUEUER_INDEX=1

  # Check if ENQUEUER_LOGS has events (not just empty JSON object)
  ENQUEUER_LOGS_HAS_EVENTS=$(echo "$ENQUEUER_LOGS" | jq -r '.events | length // 0' 2>/dev/null || echo "0")

  if [ -n "$ENQUEUER_LOGS" ] && [ "$ENQUEUER_LOGS_HAS_EVENTS" != "0" ] && [ "$ENQUEUER_LOGS_HAS_EVENTS" != "null" ]; then
    # Extract record counts from CloudWatch logs
    # Pino logs are structured JSON - the entire log event is JSON
    # Get all "Sending batch to SQS" log events which contain recordCount
    ENQUEUER_SEND_EVENTS=$(echo "$ENQUEUER_LOGS" | jq -c '.events[]? | select(.message | contains("Sending batch to SQS"))' 2>/dev/null || echo "")

    if [ -n "$ENQUEUER_SEND_EVENTS" ]; then
      # Parse each log event - pino structured logs have recordCount in the message JSON
      while IFS= read -r log_event; do
        if [ -n "$log_event" ] && [ "$log_event" != "null" ] && [ "$log_event" != "" ]; then
          RECORD_COUNT=0

          # Pino logs are JSON strings in the message field - parse it first
          # CloudWatch log event structure: { "message": "{\"level\":30,...}", "timestamp": ... }
          # The message field contains a JSON string that needs to be parsed
          RECORD_COUNT=$(echo "$log_event" | jq -r 'try (.message | fromjson | .recordCount) // 0' 2>/dev/null || echo "0")

          # Fallback: try top level of log event (if CloudWatch exposes it directly)
          if [ "$RECORD_COUNT" = "0" ] || [ "$RECORD_COUNT" = "null" ]; then
            RECORD_COUNT=$(echo "$log_event" | jq -r '.recordCount // 0' 2>/dev/null || echo "0")
          fi

          # Fallback: extract from text using grep
          if [ "$RECORD_COUNT" = "0" ] || [ "$RECORD_COUNT" = "null" ]; then
            RECORD_COUNT=$(echo "$log_event" | grep -oE '"recordCount":[0-9]+' | grep -oE '[0-9]+' | head -1 || echo "0")
          fi

          # Default to 1 if we can't determine (each enqueuer processes one item from S3)
          if [ "$RECORD_COUNT" = "0" ] || [ "$RECORD_COUNT" = "null" ]; then
            RECORD_COUNT=1
          fi

          TOTAL_ENQUEUER_RECORDS=$((TOTAL_ENQUEUER_RECORDS + RECORD_COUNT))
          if [ -z "$ENQUEUER_LOG_DETAILS" ]; then
            ENQUEUER_LOG_DETAILS="  • Enqueuer #$ENQUEUER_INDEX received ${BLUE}$RECORD_COUNT${NC} record(s) from S3 file, sent to SQS (1 message)"
          else
            ENQUEUER_LOG_DETAILS="$ENQUEUER_LOG_DETAILS\n  • Enqueuer #$ENQUEUER_INDEX received ${BLUE}$RECORD_COUNT${NC} record(s) from S3 file, sent to SQS (1 message)"
          fi
          ENQUEUER_INDEX=$((ENQUEUER_INDEX + 1))
        fi
      done <<< "$ENQUEUER_SEND_EVENTS"
    fi

    # If we still don't have details, count successful enqueues and assume 1 record each
    if [ -z "$ENQUEUER_LOG_DETAILS" ] && [ "$ENQUEUER_LOG_INVOCATIONS" -gt 0 ]; then
      ENQUEUER_LOG_DETAILS="  • ${BLUE}$ENQUEUER_LOG_INVOCATIONS${NC} enqueuer(s) processed records from S3 file (1 record per enqueuer, 1 message each)"
      TOTAL_ENQUEUER_RECORDS=$ENQUEUER_LOG_INVOCATIONS
    fi
  fi

  # Fallback: Try Step Function history if CloudWatch logs don't have details
  if [ -z "$ENQUEUER_LOG_DETAILS" ] && [ -n "$LATEST_EXECUTION_ARN" ] && [ -n "$HISTORY" ]; then
    # Extract output from various event types to get record counts
    # Try LambdaFunctionSucceeded first
    ENQUEUER_OUTPUTS=$(echo "$HISTORY" | jq -r '[.events[]? | select(.type == "LambdaFunctionSucceeded" and (.lambdaFunctionSucceededEventDetails.functionName // "" | contains("fileChunkEnqueuer"))) | .lambdaFunctionSucceededEventDetails.output] | .[]' 2>/dev/null)

    # Fallback: Try TaskSucceeded events
    if [ -z "$ENQUEUER_OUTPUTS" ] || [ "$(echo "$ENQUEUER_OUTPUTS" | head -1)" = "null" ]; then
      ENQUEUER_OUTPUTS=$(echo "$HISTORY" | jq -r '[.events[]? | select(.type == "TaskSucceeded" and (.taskSucceededEventDetails.resource // "" | contains("lambda:invoke"))) | .taskSucceededEventDetails.output] | .[]' 2>/dev/null)
    fi

    # Fallback: Try TaskStateExited events
    if [ -z "$ENQUEUER_OUTPUTS" ] || [ "$(echo "$ENQUEUER_OUTPUTS" | head -1)" = "null" ]; then
      ENQUEUER_OUTPUTS=$(echo "$HISTORY" | jq -r '[.events[]? | select(.type == "TaskStateExited" and (.stateExitedEventDetails.name // "" | contains("InvokeChunkEnqueuer"))) | .stateExitedEventDetails.output] | .[]' 2>/dev/null)
    fi

    # Also get input to see how many records each enqueuer received from S3
    # Try LambdaFunctionStarted events for input
    ENQUEUER_INPUTS=$(echo "$HISTORY" | jq -r '[.events[]? | select(.type == "LambdaFunctionStarted" and (.lambdaFunctionStartedEventDetails.functionName // "" | contains("fileChunkEnqueuer"))) | .lambdaFunctionStartedEventDetails.input] | .[]' 2>/dev/null)

    # Fallback: Try TaskStarted events
    if [ -z "$ENQUEUER_INPUTS" ] || [ "$(echo "$ENQUEUER_INPUTS" | head -1)" = "null" ]; then
      ENQUEUER_INPUTS=$(echo "$HISTORY" | jq -r '[.events[]? | select(.type == "TaskStarted" and (.taskStartedEventDetails.resource // "" | contains("lambda:invoke"))) | .taskStartedEventDetails.input] | .[]' 2>/dev/null)
    fi

    # Fallback: Try TaskStateEntered events
    if [ -z "$ENQUEUER_INPUTS" ] || [ "$(echo "$ENQUEUER_INPUTS" | head -1)" = "null" ]; then
      ENQUEUER_INPUTS=$(echo "$HISTORY" | jq -r '[.events[]? | select(.type == "TaskStateEntered" and (.stateEnteredEventDetails.name // "" | contains("InvokeChunkEnqueuer"))) | .stateEnteredEventDetails.input] | .[]' 2>/dev/null)
    fi

    ENQUEUER_DETAILS=""

    # Process outputs first (what was sent to SQS)
    if [ -n "$ENQUEUER_OUTPUTS" ] && [ -z "$ENQUEUER_LOG_DETAILS" ]; then
      while IFS= read -r output; do
        if [ -n "$output" ] && [ "$output" != "null" ] && [ "$output" != "" ]; then
          # Try to parse as JSON
          RECORD_COUNT=$(echo "$output" | jq -r '.recordCount // 0' 2>/dev/null || echo "0")
          MESSAGE_COUNT=$(echo "$output" | jq -r '.messageCount // 0' 2>/dev/null || echo "0")

          # Fallback: extract from text if JSON parsing fails
          if [ "$RECORD_COUNT" = "0" ] || [ "$RECORD_COUNT" = "null" ]; then
            RECORD_COUNT=$(echo "$output" | grep -oE '"recordCount":[0-9]+' | grep -oE '[0-9]+' | head -1 || echo "0")
            MESSAGE_COUNT=$(echo "$output" | grep -oE '"messageCount":[0-9]+' | grep -oE '[0-9]+' | head -1 || echo "0")
          fi

          if [ "$RECORD_COUNT" != "0" ] && [ "$RECORD_COUNT" != "null" ]; then
            TOTAL_ENQUEUER_RECORDS=$((TOTAL_ENQUEUER_RECORDS + RECORD_COUNT))
            if [ -z "$ENQUEUER_DETAILS" ]; then
              ENQUEUER_DETAILS="  • Enqueuer #$ENQUEUER_INDEX sent ${BLUE}$RECORD_COUNT${NC} records to SQS (1 message)"
            else
              ENQUEUER_DETAILS="$ENQUEUER_DETAILS\n  • Enqueuer #$ENQUEUER_INDEX sent ${BLUE}$RECORD_COUNT${NC} records to SQS (1 message)"
            fi
            ENQUEUER_INDEX=$((ENQUEUER_INDEX + 1))
          fi
        fi
      done <<< "$ENQUEUER_OUTPUTS"
    fi

    # If we have inputs but no outputs, use inputs to show what was received from S3
    if [ -z "$ENQUEUER_DETAILS" ] && [ -n "$ENQUEUER_INPUTS" ]; then
      while IFS= read -r input; do
        if [ -n "$input" ] && [ "$input" != "null" ] && [ "$input" != "" ]; then
          # Parse input to get records array length
          RECORDS_RECEIVED=$(echo "$input" | jq -r '.records | length // 0' 2>/dev/null || echo "0")

          # Fallback: extract from text
          if [ "$RECORDS_RECEIVED" = "0" ] || [ "$RECORDS_RECEIVED" = "null" ]; then
            RECORDS_RECEIVED=$(echo "$input" | grep -oE '"records":\[.*\]' | grep -oE '\[.*\]' | jq 'length' 2>/dev/null || echo "1")
          fi

          # Default to 1 if we can't determine (each enqueuer processes one item from S3)
          if [ "$RECORDS_RECEIVED" = "0" ] || [ "$RECORDS_RECEIVED" = "null" ]; then
            RECORDS_RECEIVED=1
          fi

          TOTAL_ENQUEUER_RECORDS=$((TOTAL_ENQUEUER_RECORDS + RECORDS_RECEIVED))
          if [ -z "$ENQUEUER_DETAILS" ]; then
            ENQUEUER_DETAILS="  • Enqueuer #$ENQUEUER_INDEX received ${BLUE}$RECORDS_RECEIVED${NC} record(s) from S3 file, sent to SQS (1 message)"
          else
            ENQUEUER_DETAILS="$ENQUEUER_DETAILS\n  • Enqueuer #$ENQUEUER_INDEX received ${BLUE}$RECORDS_RECEIVED${NC} record(s) from S3 file, sent to SQS (1 message)"
          fi
          ENQUEUER_INDEX=$((ENQUEUER_INDEX + 1))
        fi
      done <<< "$ENQUEUER_INPUTS"
    fi

    # Use CloudWatch log details if available, otherwise use Step Function details
    if [ -n "$ENQUEUER_LOG_DETAILS" ]; then
      echo -e "$ENQUEUER_LOG_DETAILS"
      if [ "$TOTAL_ENQUEUER_RECORDS" -gt 0 ]; then
        echo -e "  ${GREEN}Total records enqueued: $TOTAL_ENQUEUER_RECORDS${NC}"
      fi
    elif [ -n "$ENQUEUER_DETAILS" ]; then
      echo -e "$ENQUEUER_DETAILS"
      if [ "$TOTAL_ENQUEUER_RECORDS" -gt 0 ]; then
        echo -e "  ${GREEN}Total records enqueued: $TOTAL_ENQUEUER_RECORDS${NC}"
      fi
    else
      # Fallback: Estimate from SQS queue growth
      if [ "$VISIBLE" -gt "$INITIAL_QUEUE_VISIBLE" ] || [ "$IN_FLIGHT" -gt 0 ]; then
        ESTIMATED_MESSAGES=$((VISIBLE + IN_FLIGHT - INITIAL_QUEUE_VISIBLE))
        if [ "$ESTIMATED_MESSAGES" -gt 0 ]; then
          echo -e "  ${YELLOW}Estimated ${BLUE}$ESTIMATED_MESSAGES${YELLOW} messages enqueued (from SQS queue growth)${NC}"
          echo -e "  ${YELLOW}Note: Each enqueuer sends 1 message with records from S3 file${NC}"
        else
          echo -e "  ${YELLOW}No enqueuer details found yet${NC}"
        fi
      else
        echo -e "  ${YELLOW}No enqueuer details found yet${NC}"
      fi
    fi
  fi

  echo ""
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo ""

  # Update last log time for next iteration
  LAST_LOG_TIME=$CURRENT_LOG_TIME

  sleep 2
done

echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Monitoring Complete${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Final status
if [ -n "$LATEST_EXECUTION_ARN" ]; then
  EXECUTION=$(aws stepfunctions describe-execution \
    --execution-arn "$LATEST_EXECUTION_ARN" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null || echo "{}")

  STATUS=$(echo "$EXECUTION" | jq -r '.status // "UNKNOWN"')
  echo -e "${YELLOW}Final Status:${NC}"
  echo -e "  Step Function: ${BLUE}$STATUS${NC}"

  HISTORY=$(aws stepfunctions get-execution-history \
    --execution-arn "$LATEST_EXECUTION_ARN" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --reverse-order \
    --max-results 100 \
    --output json 2>/dev/null || echo "{}")

  FINAL_ENQUEUER_COUNT=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "LambdaFunctionSucceeded" and (.lambdaFunctionSucceededEventDetails.functionName // "" | contains("fileChunkEnqueuer")))] | length')

  # Fallback: Count TaskStateExited events
  if [ -z "$FINAL_ENQUEUER_COUNT" ] || [ "$FINAL_ENQUEUER_COUNT" = "null" ] || [ "$FINAL_ENQUEUER_COUNT" = "0" ]; then
    FINAL_ENQUEUER_COUNT=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskStateExited" and (.stateExitedEventDetails.name // "" | contains("InvokeChunkEnqueuer")))] | length')
  fi

  if [ -z "$FINAL_ENQUEUER_COUNT" ] || [ "$FINAL_ENQUEUER_COUNT" = "null" ]; then
    FINAL_ENQUEUER_COUNT=0
  fi

  echo -e "  fileChunkEnqueuer Invocations: ${BLUE}$FINAL_ENQUEUER_COUNT${NC}"
fi

ATTRIBUTES=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null || echo "{}")

FINAL_VISIBLE=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
FINAL_IN_FLIGHT=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessagesNotVisible // "0"')

echo -e "  SQS Queue - Visible: ${BLUE}$FINAL_VISIBLE${NC} | In-flight: ${YELLOW}$FINAL_IN_FLIGHT${NC}"
echo ""
echo -e "${GREEN}✓ Done!${NC}"
echo ""
echo -e "${BLUE}Generated file: $GENERATED_FILE${NC}"
echo -e "${BLUE}S3 location: s3://$BUCKET_NAME/$S3_KEY${NC}"

