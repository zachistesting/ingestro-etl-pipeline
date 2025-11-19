#!/bin/bash

# Purge messages from the SQS queue
# Usage: ./purge-queue.sh [--include-dlq]

set -e

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
QUEUE_NAME="ingestro-data-processor-local-file-chunk-processing-queue"
DLQ_NAME="ingestro-data-processor-local-file-chunk-processing-dead-letter-queue"
INCLUDE_DLQ="${1:-}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Purging SQS Queue${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Get main queue URL
QUEUE_URL=$(aws sqs get-queue-url \
  --queue-name "$QUEUE_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output text 2>/dev/null || echo "")

if [ -z "$QUEUE_URL" ]; then
  echo -e "${RED}❌ Queue not found: $QUEUE_NAME${NC}"
  echo "Make sure LocalStack is running and the queue is deployed."
  exit 1
fi

# Check queue status before purge
ATTRIBUTES_BEFORE=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null || echo "{}")

VISIBLE_BEFORE=$(echo "$ATTRIBUTES_BEFORE" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
IN_FLIGHT_BEFORE=$(echo "$ATTRIBUTES_BEFORE" | jq -r '.Attributes.ApproximateNumberOfMessagesNotVisible // "0"')

echo -e "${BLUE}Main Queue:${NC} $QUEUE_NAME"
echo -e "${BLUE}Before purge:${NC} Visible: $VISIBLE_BEFORE | In-flight: $IN_FLIGHT_BEFORE"
echo ""

# Purge main queue
echo -e "${YELLOW}Purging main queue...${NC}"
aws sqs purge-queue \
  --queue-url "$QUEUE_URL" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json > /dev/null 2>&1

echo -e "${GREEN}✓${NC} Main queue purged"

# Purge DLQ if requested
if [ "$INCLUDE_DLQ" = "--include-dlq" ]; then
  echo ""
  DLQ_URL=$(aws sqs get-queue-url \
    --queue-name "$DLQ_NAME" \
    --endpoint-url "$ENDPOINT" \
    --region "$REGION" \
    --output text 2>/dev/null || echo "")

  if [ -n "$DLQ_URL" ]; then
    DLQ_ATTRIBUTES_BEFORE=$(aws sqs get-queue-attributes \
      --queue-url "$DLQ_URL" \
      --attribute-names ApproximateNumberOfMessages \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --output json 2>/dev/null || echo "{}")

    DLQ_VISIBLE_BEFORE=$(echo "$DLQ_ATTRIBUTES_BEFORE" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')

    echo -e "${BLUE}Dead Letter Queue:${NC} $DLQ_NAME"
    echo -e "${BLUE}Before purge:${NC} Visible: $DLQ_VISIBLE_BEFORE"
    echo ""

    echo -e "${YELLOW}Purging dead letter queue...${NC}"
    aws sqs purge-queue \
      --queue-url "$DLQ_URL" \
      --endpoint-url "$ENDPOINT" \
      --region "$REGION" \
      --output json > /dev/null 2>&1

    echo -e "${GREEN}✓${NC} Dead letter queue purged"
  else
    echo -e "${YELLOW}⚠${NC} Dead letter queue not found (may not exist yet)"
  fi
fi

# Wait a moment for purge to complete
sleep 1

# Check queue status after purge
ATTRIBUTES_AFTER=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null || echo "{}")

VISIBLE_AFTER=$(echo "$ATTRIBUTES_AFTER" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
IN_FLIGHT_AFTER=$(echo "$ATTRIBUTES_AFTER" | jq -r '.Attributes.ApproximateNumberOfMessagesNotVisible // "0"')

echo ""
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}  Queue Purged Successfully${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${BLUE}Main Queue Status:${NC}"
echo -e "  Visible: ${BLUE}$VISIBLE_AFTER${NC} (was $VISIBLE_BEFORE)"
echo -e "  In-flight: ${BLUE}$IN_FLIGHT_AFTER${NC} (was $IN_FLIGHT_BEFORE)"

if [ "$IN_FLIGHT_AFTER" != "0" ]; then
  echo ""
  echo -e "${YELLOW}⚠ Note:${NC} Some messages are still in-flight (being processed)."
  echo -e "  They will be removed after processing completes."
fi

