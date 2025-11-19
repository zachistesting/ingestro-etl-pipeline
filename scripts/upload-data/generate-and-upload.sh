#!/bin/bash

# Generate test data and upload it
# Usage: ./generate-and-upload.sh <customer_id> [generate-args...]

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

# Parse arguments: first arg is customer_id only if it doesn't start with - or --
# Otherwise, all args are generate args
CUSTOMER_ID="test-customer-123"
GENERATE_ARGS=""

if [ $# -eq 0 ]; then
    echo_warn "No arguments provided. Using defaults:"
    echo_warn "  customer_id: test-customer-123"
    echo_warn "  generate args: --rows 100 --format csv"
    GENERATE_ARGS="--rows 100 --format csv"
elif [[ "$1" == --* ]] || [[ "$1" == -* ]]; then
    # First argument is a flag, so all args are generate args
    GENERATE_ARGS="$@"
else
    # First argument is customer_id
    CUSTOMER_ID="$1"
    shift
    if [ $# -eq 0 ]; then
        echo_warn "No generate arguments provided. Using default: --rows 100 --format csv"
        GENERATE_ARGS="--rows 100 --format csv"
    else
        GENERATE_ARGS="$@"
    fi
fi

# Step 1: Generate test data
echo_info "Step 1: Generating test data..."
echo_info "Command: pnpm generate:data $GENERATE_ARGS"
echo_info "Parsed: customer_id='$CUSTOMER_ID', generate_args='$GENERATE_ARGS'"
echo ""

cd "$PROJECT_ROOT"

# Get timestamp of most recent file before generation (if any)
BEFORE_TIMESTAMP=$(stat -c %Y "$PROJECT_ROOT/test-data"/test-data-*.* 2>/dev/null | sort -n | tail -n1 || echo "0")

# Run generate script and capture the file path it returns
echo ""
# $GENERATE_ARGS will be properly split by bash when unquoted
# Capture the file path from the FILE_PATH: prefix that the script outputs
# Use a temp file to capture output while still displaying it
TEMP_OUTPUT=$(mktemp)
if ! pnpm generate:data $GENERATE_ARGS 2>&1 | tee "$TEMP_OUTPUT"; then
    rm -f "$TEMP_OUTPUT"
    exit 1
fi
GENERATED_FILE=$(grep -E '^FILE_PATH:' "$TEMP_OUTPUT" | sed 's/^FILE_PATH://' | tail -n1)
rm -f "$TEMP_OUTPUT"

# If we didn't get a file path from the script output, try to find the most recent file
if [ -z "$GENERATED_FILE" ] || [ ! -f "$GENERATED_FILE" ]; then
    echo ""
    echo_warn "Could not extract file path from script output, trying to find most recent file..."
    GENERATED_FILE=$(ls -t "$PROJECT_ROOT/test-data"/test-data-*.* 2>/dev/null | head -n1)

    # Verify it's actually newer than what we had before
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

# Optional: Start monitoring in background
if [ "${ENABLE_MONITORING:-false}" = "true" ]; then
    echo_info "Starting execution monitor in background..."
    echo_info "Monitor will show updates every 3s (runs for 60s)"
    echo ""
    MONITOR_SCRIPT="$SCRIPT_DIR/../monitor-execution.sh"
    if [ -f "$MONITOR_SCRIPT" ]; then
        # Run monitoring in background, output to stderr to avoid mixing with upload output
        bash "$MONITOR_SCRIPT" 60 >&2 &
        MONITOR_PID=$!
        trap "kill $MONITOR_PID 2>/dev/null" EXIT
        sleep 1  # Give monitor a moment to start
    fi
fi

# Determine content type from file extension
if [[ "$GENERATED_FILE" == *.csv ]]; then
    CONTENT_TYPE="text/csv"
elif [[ "$GENERATED_FILE" == *.json ]]; then
    CONTENT_TYPE="application/json"
else
    echo "Error: Cannot determine content type from file extension"
    exit 1
fi

# Step 2: Upload the generated file
echo_info "Step 2: Uploading generated file..."
echo ""

"$SCRIPT_DIR/test-upload.sh" "$GENERATED_FILE" "$CUSTOMER_ID" "$CONTENT_TYPE"

