#!/bin/bash

# Trigger dataTrigger Lambda with a custom S3 event and monitor execution in real-time
# Usage: ./scripts/trigger-data-trigger.sh <s3-key> [monitor_duration]
# Example: ./scripts/trigger-data-trigger.sh uploads/customer123/file.csv 60

set -e

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
BUCKET_NAME="${S3_BUCKET_NAME:-ingestro-bucket}"
LAMBDA_NAME="${LAMBDA_NAME:-ingestro-data-orchestrator-local-dataTrigger}"
MONITOR_DURATION="${2:-60}"

# Resource names
STATE_MACHINE_NAME="ingestro-data-orchestrator-local-workflow"
QUEUE_NAME="ingestro-data-processor-local-file-chunk-processing-queue"
ENQUEUER_FUNCTION="ingestro-data-orchestrator-local-fileChunkEnqueuer"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

# Check if S3 key is provided
if [ -z "$1" ]; then
  echo -e "${RED}Error: S3 key is required${NC}"
  echo "Usage: $0 <s3-key> [monitor_duration]"
  echo "Example: $0 uploads/customer123/file.csv 60"
  exit 1
fi

S3_KEY="$1"

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Triggering dataTrigger and Monitoring Execution${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Configuration:${NC}"
echo "  Lambda: $LAMBDA_NAME"
echo "  Bucket: $BUCKET_NAME"
echo "  Key: $S3_KEY"
echo "  Monitor Duration: ${MONITOR_DURATION}s"
echo ""

# Construct S3 event payload
EVENT_PAYLOAD=$(cat <<EOF
{
  "Records": [
    {
      "eventVersion": "2.1",
      "eventSource": "aws:s3",
      "awsRegion": "$REGION",
      "eventTime": "$(date -u +%Y-%m-%dT%H:%M:%S.000Z)",
      "eventName": "ObjectCreated:Put",
      "s3": {
        "s3SchemaVersion": "1.0",
        "configurationId": "test-config",
        "bucket": {
          "name": "$BUCKET_NAME",
          "arn": "arn:aws:s3:::$BUCKET_NAME"
        },
        "object": {
          "key": "$S3_KEY",
          "size": 1024,
          "eTag": "test-etag"
        }
      }
    }
  ]
}
EOF
)

echo -e "${YELLOW}Invoking dataTrigger Lambda...${NC}"

# Invoke the Lambda function
RESPONSE=$(aws lambda invoke \
  --function-name "$LAMBDA_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --payload "$EVENT_PAYLOAD" \
  --cli-binary-format raw-in-base64-out \
  /dev/stdout 2>&1)

# Check if invocation was successful
if [ $? -ne 0 ]; then
  echo -e "${RED}✗ Failed to invoke Lambda${NC}"
  echo "$RESPONSE"
  exit 1
fi

echo -e "${GREEN}✓ Lambda invoked successfully${NC}"
echo ""

# Wait a moment for Step Function to start
sleep 2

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

# Initialize counters
LAST_ENQUEUER_COUNT=0
LAST_QUEUE_VISIBLE=0
LAST_QUEUE_IN_FLIGHT=0

# Monitoring loop
START_TIME=$(date +%s)
END_TIME=$((START_TIME + MONITOR_DURATION))

while [ $(date +%s) -lt $END_TIME ]; do
  clear
  CURRENT_TIME=$(date +%H:%M:%S)
  ELAPSED=$(( $(date +%s) - START_TIME ))

  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${CYAN}  Real-Time Monitor - $CURRENT_TIME (${ELAPSED}s elapsed)${NC}"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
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
    HISTORY=$(aws stepfunctions get-execution-history \
      --execution-arn "$LATEST_EXECUTION_ARN" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --reverse-order \
      --max-results 100 \
      --output json 2>/dev/null || echo "{}")

    # Count Lambda task succeeded events for fileChunkEnqueuer
    ENQUEUER_INVOCATIONS=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "LambdaFunctionSucceeded" and (.lambdaFunctionSucceededEventDetails.functionName // "" | contains("fileChunkEnqueuer")))] | length')

    # Fallback: Count TaskStateExited events for InvokeChunkEnqueuer task
    if [ -z "$ENQUEUER_INVOCATIONS" ] || [ "$ENQUEUER_INVOCATIONS" = "null" ] || [ "$ENQUEUER_INVOCATIONS" = "0" ]; then
      ENQUEUER_INVOCATIONS=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskStateExited" and (.stateExitedEventDetails.name // "" | contains("InvokeChunkEnqueuer")))] | length')
    fi

    if [ -z "$ENQUEUER_INVOCATIONS" ] || [ "$ENQUEUER_INVOCATIONS" = "null" ]; then
      ENQUEUER_INVOCATIONS=0
    fi

    # Count Lambda task started events as well (for in-progress)
    ENQUEUER_STARTED=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "LambdaFunctionStarted" and (.lambdaFunctionStartedEventDetails.functionName // "" | contains("fileChunkEnqueuer")))] | length')

    # Fallback: Count TaskStateEntered events
    if [ -z "$ENQUEUER_STARTED" ] || [ "$ENQUEUER_STARTED" = "null" ]; then
      ENQUEUER_STARTED=$(echo "$HISTORY" | jq '[.events[]? | select(.type == "TaskStateEntered" and (.stateEnteredEventDetails.name // "" | contains("InvokeChunkEnqueuer")))] | length')
    fi

    if [ -z "$ENQUEUER_STARTED" ] || [ "$ENQUEUER_STARTED" = "null" ]; then
      ENQUEUER_STARTED=0
    fi

    # Calculate delta
    ENQUEUER_DELTA=$((ENQUEUER_INVOCATIONS - LAST_ENQUEUER_COUNT))
    LAST_ENQUEUER_COUNT=$ENQUEUER_INVOCATIONS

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
  echo -e "${CYAN}Refreshing in 2s... (${ELAPSED}s / ${MONITOR_DURATION}s)${NC}"

  sleep 2
done

clear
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

