#!/bin/bash

# Lightweight monitoring for Lambda executions and SQS queue
# Usage: ./monitor-execution.sh [duration_seconds]

set -e

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
DURATION="${1:-30}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

# Resource names
STATE_MACHINE_NAME="ingestro-data-orchestrator-local-workflow"
QUEUE_NAME="ingestro-data-processor-local-file-chunk-processing-queue"
ENQUEUER_FUNCTION="ingestro-data-orchestrator-local-fileChunkEnqueuer"
PROCESSOR_FUNCTION="ingestro-data-processor-local-fileChunkProcessor"

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Execution Monitor (${DURATION}s)${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Get state machine ARN
STATE_MACHINE_ARN=$(aws stepfunctions list-state-machines \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null | \
  jq -r ".stateMachines[]? | select(.name == \"$STATE_MACHINE_NAME\") | .stateMachineArn" | head -1)

# Get SQS queue URL
QUEUE_URL=$(aws sqs get-queue-url \
  --queue-name "$QUEUE_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output text 2>/dev/null || echo "")

START_TIME=$(date +%s)
END_TIME=$((START_TIME + DURATION))

# Check if running in background (not attached to TTY)
if [ -t 1 ]; then
  USE_CLEAR=true
else
  USE_CLEAR=false
fi

while [ $(date +%s) -lt $END_TIME ]; do
  if [ "$USE_CLEAR" = "true" ]; then
    clear
  else
    echo ""  # Just add spacing when in background
  fi
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${CYAN}  Monitor - $(date +%H:%M:%S)${NC}"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo ""

  # Step Functions Summary
  if [ -n "$STATE_MACHINE_ARN" ]; then
    echo -e "${YELLOW}📊 Step Functions:${NC}"
    EXECUTIONS=$(aws stepfunctions list-executions \
      --state-machine-arn "$STATE_MACHINE_ARN" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --max-results 100 \
      --output json 2>/dev/null || echo "{}")

    TOTAL=$(echo "$EXECUTIONS" | jq '.executions | length // 0')
    RUNNING=$(echo "$EXECUTIONS" | jq '[.executions[]? | select(.status == "RUNNING")] | length // 0')
    SUCCEEDED=$(echo "$EXECUTIONS" | jq '[.executions[]? | select(.status == "SUCCEEDED")] | length // 0')
    FAILED=$(echo "$EXECUTIONS" | jq '[.executions[]? | select(.status == "FAILED")] | length // 0')

    echo -e "  Total: ${BLUE}$TOTAL${NC} | ${GREEN}✓ $SUCCEEDED${NC} | ${YELLOW}⏳ $RUNNING${NC} | ${RED}✗ $FAILED${NC}"

    # Show latest 3 executions
    if [ "$TOTAL" -gt 0 ]; then
      echo ""
      echo -e "  ${YELLOW}Latest:${NC}"
      echo "$EXECUTIONS" | jq -r '.executions[0:3][]? | "    • \(.status) - \(.startDate)"' 2>/dev/null || echo "    (none)"
    fi
  else
    echo -e "${RED}⚠ Step Functions not found${NC}"
  fi

  echo ""

  # SQS Queue Metrics
  if [ -n "$QUEUE_URL" ]; then
    echo -e "${YELLOW}📬 SQS Queue:${NC}"
    ATTRIBUTES=$(aws sqs get-queue-attributes \
      --queue-url "$QUEUE_URL" \
      --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --output json 2>/dev/null || echo "{}")

    VISIBLE=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
    IN_FLIGHT=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessagesNotVisible // "0"')

    echo -e "  Visible: ${BLUE}$VISIBLE${NC} | In-flight: ${YELLOW}$IN_FLIGHT${NC}"
  else
    echo -e "${RED}⚠ SQS Queue not found${NC}"
  fi

  echo ""

  # Lambda Status
  echo -e "${YELLOW}⚡ Lambdas:${NC}"

  ENQUEUER_EXISTS=$(aws lambda get-function \
    --function-name "$ENQUEUER_FUNCTION" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null | jq -r '.Configuration.FunctionName // empty' || echo "")

  PROCESSOR_EXISTS=$(aws lambda get-function \
    --function-name "$PROCESSOR_FUNCTION" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null | jq -r '.Configuration.FunctionName // empty' || echo "")

  if [ -n "$ENQUEUER_EXISTS" ]; then
    echo -e "  ${GREEN}✓${NC} $ENQUEUER_FUNCTION"
  else
    echo -e "  ${RED}✗${NC} $ENQUEUER_FUNCTION"
  fi

  if [ -n "$PROCESSOR_EXISTS" ]; then
    echo -e "  ${GREEN}✓${NC} $PROCESSOR_FUNCTION"
  else
    echo -e "  ${RED}✗${NC} $PROCESSOR_FUNCTION"
  fi

  if [ "$USE_CLEAR" = "true" ]; then
    echo ""
    echo -e "${CYAN}Refreshing in 3s... (Ctrl+C to stop)${NC}"
  fi
  sleep 3
done

if [ "$USE_CLEAR" = "true" ]; then
  echo ""
  echo -e "${GREEN}Done!${NC}"
fi

