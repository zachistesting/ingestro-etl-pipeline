#!/bin/bash

# Check upload status
# Usage: ./test-status.sh <upload_id>

set -e

API_URL="${API_URL:-http://localhost:3000}"
UPLOAD_ID="${1:-}"

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

if [ -z "$UPLOAD_ID" ]; then
    echo -e "${RED}Usage: $0 <upload_id>${NC}"
    exit 1
fi

echo -e "${GREEN}Checking status for upload: $UPLOAD_ID${NC}"
echo ""

RESPONSE=$(curl -s "$API_URL/upload/$UPLOAD_ID/status")

if echo "$RESPONSE" | grep -q "error"; then
    echo "$RESPONSE" | jq '.' 2>/dev/null || echo "$RESPONSE"
    exit 1
fi

echo "$RESPONSE" | jq '.' 2>/dev/null || echo "$RESPONSE"

