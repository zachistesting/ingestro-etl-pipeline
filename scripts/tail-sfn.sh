#!/bin/bash

# Tail Step Function executions in real-time
# Usage: ./scripts/tail-sfn.sh [state-machine-name]

set -e

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
STATE_MACHINE_NAME="${1:-ingestro-data-orchestrator-local-workflow}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

# Get state machine ARN
STATE_MACHINES=$(aws stepfunctions list-state-machines \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null || echo "{}")

STATE_MACHINE_ARN=$(echo "$STATE_MACHINES" | jq -r ".stateMachines[]? | select(.name == \"$STATE_MACHINE_NAME\") | .stateMachineArn" | head -1)

if [ -z "$STATE_MACHINE_ARN" ] || [ "$STATE_MACHINE_ARN" = "null" ]; then
  echo -e "${RED}State machine '$STATE_MACHINE_NAME' not found${NC}"
  exit 1
fi

echo -e "${CYAN}Tailing Step Function: $STATE_MACHINE_NAME${NC}"
echo -e "${CYAN}Press Ctrl+C to stop${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Get initial executions to mark as seen
INITIAL_EXECUTIONS=$(aws stepfunctions list-executions \
  --state-machine-arn "$STATE_MACHINE_ARN" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --max-results 10 \
  --output json 2>/dev/null || echo "{}")

SEEN_EXECUTIONS=$(echo "$INITIAL_EXECUTIONS" | jq -r '.executions[]?.executionArn // empty' | sort)

if [ -n "$SEEN_EXECUTIONS" ]; then
  echo -e "${YELLOW}Existing executions (will show updates):${NC}"
  echo "$INITIAL_EXECUTIONS" | jq -r '.executions[]? | "  • \(.name) - \(.status)"'
  echo ""
fi

while true; do
  EXECUTIONS=$(aws stepfunctions list-executions \
    --state-machine-arn "$STATE_MACHINE_ARN" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --max-results 10 \
    --output json 2>/dev/null || echo "{}")

  CURRENT_EXECUTIONS=$(echo "$EXECUTIONS" | jq -r '.executions[]?.executionArn // empty' | sort)

  # Check for new executions
  for EXEC_ARN in $CURRENT_EXECUTIONS; do
    if ! echo "$SEEN_EXECUTIONS" | grep -q "$EXEC_ARN"; then
      # New execution found
      EXEC_NAME=$(echo "$EXECUTIONS" | jq -r ".executions[]? | select(.executionArn == \"$EXEC_ARN\") | .name")
      EXEC_STATUS=$(echo "$EXECUTIONS" | jq -r ".executions[]? | select(.executionArn == \"$EXEC_ARN\") | .status")
      START_DATE=$(echo "$EXECUTIONS" | jq -r ".executions[]? | select(.executionArn == \"$EXEC_ARN\") | .startDate")

      echo -e "${GREEN}[NEW]${NC} Execution: $EXEC_NAME"
      echo -e "  Status: ${YELLOW}$EXEC_STATUS${NC}"
      echo -e "  Started: $START_DATE"
      echo -e "  ARN: $EXEC_ARN"
      echo ""

      SEEN_EXECUTIONS="$SEEN_EXECUTIONS$EXEC_ARN"$'\n'
    fi
  done

  # Update status of existing executions
  for EXEC_ARN in $CURRENT_EXECUTIONS; do
    EXEC_DETAILS=$(aws stepfunctions describe-execution \
      --execution-arn "$EXEC_ARN" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --output json 2>/dev/null || echo "{}")

    STATUS=$(echo "$EXEC_DETAILS" | jq -r '.status // "UNKNOWN"')
    EXEC_NAME=$(echo "$EXEC_DETAILS" | jq -r '.name // ""')

    # Only show updates for running executions or recent completions
    if [ "$STATUS" = "RUNNING" ]; then
      echo -e "${CYAN}[$(date +%H:%M:%S)]${NC} $EXEC_NAME - ${YELLOW}$STATUS${NC}"
    elif [ "$STATUS" = "SUCCEEDED" ] || [ "$STATUS" = "FAILED" ]; then
      # Show final status once
      if ! echo "$SEEN_EXECUTIONS" | grep -q "${EXEC_ARN}_${STATUS}"; then
        if [ "$STATUS" = "SUCCEEDED" ]; then
          echo -e "${GREEN}[$(date +%H:%M:%S)]${NC} $EXEC_NAME - ${GREEN}$STATUS${NC}"
        else
          ERROR=$(echo "$EXEC_DETAILS" | jq -r '.error // "Unknown error"')
          CAUSE=$(echo "$EXEC_DETAILS" | jq -r '.cause // ""')
          echo -e "${RED}[$(date +%H:%M:%S)]${NC} $EXEC_NAME - ${RED}$STATUS${NC}"
          echo -e "  Error: $ERROR"
          [ -n "$CAUSE" ] && echo -e "  Cause: $CAUSE"
        fi
        echo ""
        SEEN_EXECUTIONS="$SEEN_EXECUTIONS${EXEC_ARN}_${STATUS}"$'\n'
      fi
    fi
  done

  sleep 2
done

