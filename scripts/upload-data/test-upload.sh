#!/bin/bash

# Test script for upload flow
# Usage: ./test-upload.sh <file_path> <customer_id> [content_type]

set -e

API_URL="${API_URL:-http://localhost:3000}"
FILE_PATH="${1:-}"
CUSTOMER_ID="${2:-}"
CONTENT_TYPE="${3:-}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

echo_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

echo_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

# Check if file exists
if [ -z "$FILE_PATH" ]; then
    echo_error "Usage: $0 <file_path> [customer_id] [content_type]"
    echo_info "Example: $0 test-data.csv customer-123 text/csv"
    exit 1
fi

# Use default customer_id if not provided
if [ -z "$CUSTOMER_ID" ]; then
    echo_warn "No customer_id provided. Using default: test-customer-123"
    CUSTOMER_ID="test-customer-123"
    # If customer_id was missing, content_type might be in the wrong position
    # Don't shift, just use the default
fi

if [ ! -f "$FILE_PATH" ]; then
    echo_error "File not found: $FILE_PATH"
    exit 1
fi

# Determine content type from file extension if not provided
if [ -z "$CONTENT_TYPE" ]; then
    case "$FILE_PATH" in
        *.csv)
            CONTENT_TYPE="text/csv"
            ;;
        *.json)
            CONTENT_TYPE="application/json"
            ;;
        *)
            echo_error "Cannot determine content type. Please specify: application/json or text/csv"
            exit 1
            ;;
    esac
fi

# Extract filename
FILE_NAME=$(basename "$FILE_PATH")

echo_info "Testing upload flow..."
echo_info "File: $FILE_PATH"
echo_info "Customer ID: $CUSTOMER_ID"
echo_info "Content-Type: $CONTENT_TYPE"
echo_info "API URL: $API_URL"
echo ""

# Step 1: Create upload URL
echo_info "Step 1: Creating upload URL..."
RESPONSE=$(curl -s -X POST "$API_URL/upload" \
    -H "Content-Type: application/json" \
    -d "{
        \"fileName\": \"$FILE_NAME\",
        \"customerId\": \"$CUSTOMER_ID\",
        \"contentType\": \"$CONTENT_TYPE\"
    }")

if [ $? -ne 0 ]; then
    echo_error "Failed to create upload URL"
    exit 1
fi

UPLOAD_ID=$(echo "$RESPONSE" | grep -o '"uploadId":"[^"]*' | cut -d'"' -f4)
PRESIGNED_URL=$(echo "$RESPONSE" | grep -o '"url":"[^"]*' | cut -d'"' -f4)
EXPIRES_AT=$(echo "$RESPONSE" | grep -o '"expiresAt":"[^"]*' | cut -d'"' -f4)

if [ -z "$UPLOAD_ID" ] || [ -z "$PRESIGNED_URL" ]; then
    echo_error "Invalid response from API:"
    echo "$RESPONSE" | jq '.' 2>/dev/null || echo "$RESPONSE"
    exit 1
fi

echo_info "Upload ID: $UPLOAD_ID"
echo_info "Expires at: $EXPIRES_AT"
echo ""

# Step 2: Upload file to S3 using presigned URL
echo_info "Step 2: Uploading file to S3..."
UPLOAD_RESPONSE=$(curl -s -w "\n%{http_code}" -X PUT "$PRESIGNED_URL" \
    -H "Content-Type: $CONTENT_TYPE" \
    -T "$FILE_PATH")

HTTP_CODE=$(echo "$UPLOAD_RESPONSE" | tail -n1)
UPLOAD_BODY=$(echo "$UPLOAD_RESPONSE" | sed '$d')

if [ "$HTTP_CODE" != "200" ]; then
    echo_error "Upload failed with HTTP $HTTP_CODE"
    echo "$UPLOAD_BODY"
    exit 1
fi

echo_info "File uploaded successfully to S3"
echo ""

# Step 3: Check upload status
echo_info "Step 3: Checking upload status..."
sleep 1  # Give S3 a moment to process

STATUS_RESPONSE=$(curl -s "$API_URL/upload/$UPLOAD_ID/status")
STATUS=$(echo "$STATUS_RESPONSE" | grep -o '"status":"[^"]*' | cut -d'"' -f4)

if [ -z "$STATUS" ]; then
    echo_error "Failed to get status"
    echo "$STATUS_RESPONSE" | jq '.' 2>/dev/null || echo "$STATUS_RESPONSE"
    exit 1
fi

echo_info "Upload status: $STATUS"

if [ "$STATUS" = "completed" ]; then
    echo_info "✓ Upload completed successfully!"
    echo ""
    echo_info "Full status response:"
    echo "$STATUS_RESPONSE" | jq '.' 2>/dev/null || echo "$STATUS_RESPONSE"
else
    echo_warn "Upload status is: $STATUS"
    echo "$STATUS_RESPONSE" | jq '.' 2>/dev/null || echo "$STATUS_RESPONSE"
fi

