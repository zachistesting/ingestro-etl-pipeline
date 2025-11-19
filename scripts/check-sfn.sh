#!/bin/bash

# Check Step Function executions in LocalStack
# Usage: ./scripts/check-sfn.sh [state-machine-name]

set -e

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
STATE_MACHINE_NAME="${1:-ingestro-data-orchestrator-local-workflow}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

# Check if jq is available
if command -v jq &> /dev/null; then
  USE_JQ=true
else
  USE_JQ=false
  echo -e "${YELLOW}Note: jq not found. Output will be in raw JSON format.${NC}"
  echo "  Install jq for better formatting: sudo apt-get install jq"
  echo ""
fi

echo -e "${BLUE}Step Function Execution Checker${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Check if LocalStack is running
echo -e "${YELLOW}0. Checking LocalStack connection...${NC}"
if ! curl -s -f "$ENDPOINT/_localstack/health" > /dev/null 2>&1; then
  echo -e "  ${RED}LocalStack is not running or not accessible at $ENDPOINT${NC}"
  echo "  Start LocalStack: pnpm dev:deps"
  exit 1
fi
echo -e "  ${GREEN}✓ LocalStack is running${NC}"
echo ""

# List state machines
echo -e "${YELLOW}1. Listing state machines...${NC}"
STATE_MACHINES=$(aws stepfunctions list-state-machines \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null || echo "{}")

if [ "$USE_JQ" = true ]; then
  echo "$STATE_MACHINES" | jq -r '.stateMachines[]? | "  • \(.name) - \(.stateMachineArn)"' || echo "  No state machines found"
else
  echo "$STATE_MACHINES" | grep -o '"name":"[^"]*"' | sed 's/"name":"/  • /' | sed 's/"$//' || echo "  No state machines found"
fi

echo ""

# Get state machine ARN
echo -e "${YELLOW}2. Finding state machine: $STATE_MACHINE_NAME${NC}"
if [ "$USE_JQ" = true ]; then
  STATE_MACHINE_ARN=$(echo "$STATE_MACHINES" | jq -r ".stateMachines[]? | select(.name == \"$STATE_MACHINE_NAME\") | .stateMachineArn" | head -1)
else
  STATE_MACHINE_ARN=$(echo "$STATE_MACHINES" | grep -A 5 "\"name\":\"$STATE_MACHINE_NAME\"" | grep -o '"stateMachineArn":"[^"]*"' | sed 's/"stateMachineArn":"//' | sed 's/"$//' | head -1)
fi

if [ -z "$STATE_MACHINE_ARN" ] || [ "$STATE_MACHINE_ARN" = "null" ]; then
  echo -e "  ${RED}State machine '$STATE_MACHINE_NAME' not found${NC}"
  echo ""
  echo "Available state machines:"
  if [ "$USE_JQ" = true ]; then
    AVAILABLE=$(echo "$STATE_MACHINES" | jq -r '.stateMachines[]? | "  • \(.name)"' 2>/dev/null)
    if [ -z "$AVAILABLE" ]; then
      echo "  None"
    else
      echo "$AVAILABLE"
    fi
  else
    AVAILABLE=$(echo "$STATE_MACHINES" | grep -o '"name":"[^"]*"' | sed 's/"name":"/  • /' | sed 's/"$//' 2>/dev/null)
    if [ -z "$AVAILABLE" ]; then
      echo "  None"
    else
      echo "$AVAILABLE"
    fi
  fi
  echo ""
  echo -e "${YELLOW}Tip:${NC} Deploy the data-orchestrator service to create the Step Function:"
  echo "  Run: pnpm deploy:data-orchestrator"
  echo "  Or deploy everything: pnpm deploy:local"
  exit 1
fi

echo "  Found: $STATE_MACHINE_ARN"
echo ""

# List executions
echo -e "${YELLOW}3. Recent executions:${NC}"
EXECUTIONS=$(aws stepfunctions list-executions \
  --state-machine-arn "$STATE_MACHINE_ARN" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --max-results 10 \
  --output json 2>/dev/null || echo "{}")

if [ "$USE_JQ" = true ]; then
  EXECUTION_COUNT=$(echo "$EXECUTIONS" | jq '.executions | length // 0')
else
  EXECUTION_COUNT=$(echo "$EXECUTIONS" | grep -o '"executions"' | wc -l || echo "0")
fi

if [ "$EXECUTION_COUNT" -eq 0 ]; then
  echo "  No executions found"
  echo ""
  echo -e "${YELLOW}Tip:${NC} Upload a file to S3 to trigger the Step Function"
  echo "  Run: pnpm upload:test"
  exit 0
fi

if [ "$USE_JQ" = true ]; then
  echo "$EXECUTIONS" | jq -r '.executions[]? | "  • \(.name) - Status: \(.status) - Started: \(.startDate)"'
else
  echo "$EXECUTIONS" | grep -o '"name":"[^"]*"' | sed 's/"name":"/  • /' | sed 's/"$//'
  echo "$EXECUTIONS" | grep -o '"status":"[^"]*"' | sed 's/"status":"/    Status: /' | sed 's/"$//'
fi

echo ""

# Get latest execution details
if [ "$USE_JQ" = true ]; then
  LATEST_EXECUTION_ARN=$(echo "$EXECUTIONS" | jq -r '.executions[0].executionArn // empty')
else
  LATEST_EXECUTION_ARN=$(echo "$EXECUTIONS" | grep -o '"executionArn":"[^"]*"' | head -1 | sed 's/"executionArn":"//' | sed 's/"$//')
fi

if [ -n "$LATEST_EXECUTION_ARN" ] && [ "$LATEST_EXECUTION_ARN" != "null" ]; then
  echo -e "${YELLOW}4. Latest execution details:${NC}"
  EXECUTION_DETAILS=$(aws stepfunctions describe-execution \
    --execution-arn "$LATEST_EXECUTION_ARN" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null || echo "{}")

  if [ "$USE_JQ" = true ]; then
    echo "$EXECUTION_DETAILS" | jq '{
      status: .status,
      startDate: .startDate,
      stopDate: .stopDate,
      input: .input,
      output: .output,
      error: .error,
      cause: .cause
    }'
  else
    echo "$EXECUTION_DETAILS" | grep -E '"status"|"startDate"|"stopDate"|"input"|"output"|"error"|"cause"' | head -10
  fi

  echo ""
  echo -e "${YELLOW}5. Execution history (last 10 events):${NC}"
  HISTORY=$(aws stepfunctions get-execution-history \
    --execution-arn "$LATEST_EXECUTION_ARN" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output json 2>/dev/null || echo "{}")

  if [ "$USE_JQ" = true ]; then
    echo "$HISTORY" | jq -r '.events[]? | "  [\(.timestamp)] \(.type) - \(.id)"' | head -10
  else
    echo "$HISTORY" | grep -E '"type"|"timestamp"|"id"' | head -20
  fi
fi

echo ""
echo -e "${GREEN}Done!${NC}"

