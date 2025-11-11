#!/bin/bash

# Create upload URL only
# Usage: ./create-upload.sh <file_name> [customer_id] <content_type>

set -e

API_URL="${API_URL:-http://localhost:3000}"
FILE_NAME="${1:-}"
CUSTOMER_ID="${2:-}"
CONTENT_TYPE="${3:-}"

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

if [ -z "$FILE_NAME" ]; then
    echo -e "${RED}Usage: $0 <file_name> [customer_id] <content_type>${NC}"
    echo -e "${GREEN}Example: $0 test-data.csv customer-123 text/csv${NC}"
    exit 1
fi

# Use default customer_id if not provided
if [ -z "$CUSTOMER_ID" ]; then
    echo -e "${YELLOW}No customer_id provided. Using default: test-customer-123${NC}"
    CUSTOMER_ID="test-customer-123"
    # If customer_id was missing, content_type is in position 2
    CONTENT_TYPE="${2:-}"
fi

if [ -z "$CONTENT_TYPE" ]; then
    echo -e "${RED}Error: content_type is required${NC}"
    echo -e "${GREEN}Usage: $0 <file_name> [customer_id] <content_type>${NC}"
    exit 1
fi

echo -e "${GREEN}Creating upload URL for: $FILE_NAME (customer: $CUSTOMER_ID)${NC}"
echo ""

RESPONSE=$(curl -s -X POST "$API_URL/upload" \
    -H "Content-Type: application/json" \
    -d "{
        \"fileName\": \"$FILE_NAME\",
        \"customerId\": \"$CUSTOMER_ID\",
        \"contentType\": \"$CONTENT_TYPE\"
    }")

if echo "$RESPONSE" | grep -q "error"; then
    echo -e "${RED}Error:${NC}"
    echo "$RESPONSE" | jq '.' 2>/dev/null || echo "$RESPONSE"
    exit 1
fi

echo "$RESPONSE" | jq '.' 2>/dev/null || echo "$RESPONSE"

# Extract presigned URL for easy copy-paste
PRESIGNED_URL=$(echo "$RESPONSE" | grep -o '"url":"[^"]*' | cut -d'"' -f4)
UPLOAD_ID=$(echo "$RESPONSE" | grep -o '"uploadId":"[^"]*' | cut -d'"' -f4)

if [ -n "$PRESIGNED_URL" ]; then
    echo ""
    echo -e "${GREEN}To upload the file, run:${NC}"
    echo "curl -X PUT \"$PRESIGNED_URL\" -H \"Content-Type: $CONTENT_TYPE\" -T <your-file>"
    echo ""
    echo -e "${GREEN}To check status, run:${NC}"
    echo "./test-status.sh $UPLOAD_ID"
fi

