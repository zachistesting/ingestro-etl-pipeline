#!/bin/bash

# Generate test data and upload it to dev environment
# Usage: ./generate-and-upload-dev.sh <customer_id> [generate-args...]
# Requires: API_URL environment variable or defaults to checking .env.dev

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

echo_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

echo_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# API runs locally, only serverless services are in AWS dev
API_URL="${API_URL:-http://localhost:3000}"

echo_info "Using API URL: $API_URL"
echo_info "Note: API runs locally, data will be processed by AWS dev services (S3, Step Functions, Lambda)"
echo ""
echo_warn "IMPORTANT: Make sure the API is running with STAGE=dev to use AWS dev S3 bucket"
echo_warn "Start API with: pnpm dev:api:dev"
echo_warn "Or manually: cd services/api && STAGE=dev pnpm dev"
echo ""

# Parse arguments: first arg is customer_id only if it doesn't start with - or --
# Otherwise, all args are generate args
CUSTOMER_ID="test-customer-123"
GENERATE_ARGS=""

# Check if format is already specified in args
HAS_FORMAT=false
for arg in "$@"; do
    if [[ "$arg" == "--format" ]] || [[ "$arg" == "-f" ]] || [[ "$arg" == *"--format"* ]]; then
        HAS_FORMAT=true
        break
    fi
done

if [ $# -eq 0 ]; then
    echo_warn "No arguments provided. Using defaults:"
    echo_warn "  customer_id: test-customer-123"
    echo_warn "  generate args: --rows 100 --format csv"
    GENERATE_ARGS="--rows 100 --format csv"
elif [[ "$1" == --* ]] || [[ "$1" == -* ]]; then
    GENERATE_ARGS="$@"
    # Add --format csv if not already specified
    if [ "$HAS_FORMAT" = false ]; then
        GENERATE_ARGS="$GENERATE_ARGS --format csv"
    fi
else
    CUSTOMER_ID="$1"
    shift
    if [ $# -eq 0 ]; then
        echo_warn "No generate arguments provided. Using default: --rows 100 --format csv"
        GENERATE_ARGS="--rows 100 --format csv"
    else
        GENERATE_ARGS="$@"
        # Add --format csv if not already specified
        if [ "$HAS_FORMAT" = false ]; then
            GENERATE_ARGS="$GENERATE_ARGS --format csv"
        fi
    fi
fi

# Step 1: Generate test data
echo_info "Step 1: Generating test data..."
echo_info "Command: pnpm generate:data $GENERATE_ARGS"
echo_info "Parsed: customer_id='$CUSTOMER_ID', generate_args='$GENERATE_ARGS'"
echo ""

cd "$PROJECT_ROOT"

BEFORE_TIMESTAMP=$(stat -c %Y "$PROJECT_ROOT/test-data"/test-data-*.* 2>/dev/null | sort -n | tail -n1 || echo "0")

TEMP_OUTPUT=$(mktemp)
if ! pnpm generate:data $GENERATE_ARGS 2>&1 | tee "$TEMP_OUTPUT"; then
    rm -f "$TEMP_OUTPUT"
    exit 1
fi
GENERATED_FILE=$(grep -E '^FILE_PATH:' "$TEMP_OUTPUT" | sed 's/^FILE_PATH://' | tail -n1)
rm -f "$TEMP_OUTPUT"

if [ -z "$GENERATED_FILE" ] || [ ! -f "$GENERATED_FILE" ]; then
    echo ""
    echo_warn "Could not extract file path from script output, trying to find most recent file..."
    GENERATED_FILE=$(ls -t "$PROJECT_ROOT/test-data"/test-data-*.* 2>/dev/null | head -n1)

    if [ -n "$GENERATED_FILE" ] && [ -f "$GENERATED_FILE" ]; then
        FILE_TIMESTAMP=$(stat -c %Y "$GENERATED_FILE" 2>/dev/null || echo "0")
        if [ "$FILE_TIMESTAMP" -le "$BEFORE_TIMESTAMP" ]; then
            echo_warn "Warning: Could not confirm new file was created, using most recent file"
        fi
    fi
fi

if [ -z "$GENERATED_FILE" ] || [ ! -f "$GENERATED_FILE" ]; then
    echo_error "Error: Could not determine generated file path"
    echo_error "Please check that the file was created in test-data/ directory"
    exit 1
fi

echo ""
echo_info "Using file: $GENERATED_FILE"
echo ""

# Determine content type from file extension
if [[ "$GENERATED_FILE" == *.csv ]]; then
    CONTENT_TYPE="text/csv"
elif [[ "$GENERATED_FILE" == *.json ]]; then
    CONTENT_TYPE="application/json"
else
    echo_error "Error: Cannot determine content type from file extension"
    exit 1
fi

# Step 2: Upload the generated file to dev
echo_info "Step 2: Uploading generated file to dev environment..."
echo ""

API_URL="$API_URL" "$SCRIPT_DIR/test-upload.sh" "$GENERATED_FILE" "$CUSTOMER_ID" "$CONTENT_TYPE"

