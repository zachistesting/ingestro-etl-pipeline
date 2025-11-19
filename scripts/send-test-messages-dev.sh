#!/bin/bash

# Send test messages to the SQS queue for dev environment
# Usage: ./send-test-messages-dev.sh [message_count] [records_per_message] [customer_id]

set -e

REGION="${AWS_REGION:-eu-central-1}"
QUEUE_NAME="ingestro-data-processor-dev-file-chunk-processing-queue"
MESSAGE_COUNT="${1:-1}"
RECORDS_PER_MESSAGE="${2:-10}"
CUSTOMER_ID="${3:-test-customer-123}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Sending Test Messages to SQS Queue (DEV)${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Get queue URL
QUEUE_URL=$(aws sqs get-queue-url \
  --queue-name "$QUEUE_NAME" \
  --region "$REGION" \
  --profile ingestro \
  --output text 2>/dev/null || echo "")

if [ -z "$QUEUE_URL" ]; then
  echo -e "${YELLOW}❌ Queue not found: $QUEUE_NAME${NC}"
  echo "Make sure the queue is deployed in dev environment."
  exit 1
fi

echo -e "${BLUE}Queue URL:${NC} $QUEUE_URL"
echo -e "${BLUE}Messages to send:${NC} $MESSAGE_COUNT"
echo -e "${BLUE}Records per message:${NC} $RECORDS_PER_MESSAGE"
echo -e "${BLUE}Customer ID:${NC} $CUSTOMER_ID"
echo ""

# Generate test records as JSON array
generate_test_records() {
  local count=$1
  local customer_id=$2
  local records="["

  for ((i=1; i<=count; i++)); do
    if [ $i -gt 1 ]; then
      records+=","
    fi
    records+="{\"id\":\"test-record-$i\",\"name\":\"Test Record $i\",\"value\":$i,\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"customerId\":\"$customer_id\"}"
  done

  records+="]"
  echo "$records"
}

# Send messages
SENT_COUNT=0
for ((msg=1; msg<=MESSAGE_COUNT; msg++)); do
  # Generate records array as JSON string
  RECORDS_JSON=$(generate_test_records "$RECORDS_PER_MESSAGE" "$CUSTOMER_ID")

  # Create message body matching the format from fileChunkEnqueuer
  MESSAGE_BODY=$(jq -n \
    --argjson records "$RECORDS_JSON" \
    --arg customerId "$CUSTOMER_ID" \
    --arg s3Key "test-uploads/test-customer-123/test-file-$msg.csv" \
    '{
      records: $records,
      metadata: {
        customerId: $customerId,
        s3Key: $s3Key
      }
    }')

  aws sqs send-message \
    --queue-url "$QUEUE_URL" \
    --message-body "$MESSAGE_BODY" \
    --region "$REGION" \
    --profile ingestro \
    --output json > /dev/null 2>&1

  SENT_COUNT=$((SENT_COUNT + 1))
  echo -e "${GREEN}✓${NC} Sent message $msg/$MESSAGE_COUNT ($RECORDS_PER_MESSAGE records)"
done

echo ""
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}  Successfully sent $SENT_COUNT message(s)${NC}"
echo -e "${GREEN}  Total records: $((SENT_COUNT * RECORDS_PER_MESSAGE))${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

# Check queue status
ATTRIBUTES=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
  --region "$REGION" \
  --profile ingestro \
  --output json 2>/dev/null || echo "{}")

VISIBLE=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
IN_FLIGHT=$(echo "$ATTRIBUTES" | jq -r '.Attributes.ApproximateNumberOfMessagesNotVisible // "0"')

echo ""
echo -e "${YELLOW}Queue Status:${NC}"
echo -e "  Visible: ${BLUE}$VISIBLE${NC}"
echo -e "  In-flight: ${BLUE}$IN_FLIGHT${NC}"
echo ""
echo -e "${CYAN}Monitor Lambda logs with:${NC}"
echo -e "  aws logs tail /aws/lambda/ingestro-data-processor-dev-fileChunkProcessor --profile ingestro --follow"
