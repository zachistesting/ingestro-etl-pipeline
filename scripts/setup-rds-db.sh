#!/bin/bash

# Set up RDS database schema
# Creates database and runs initialization scripts

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
INIT_DB_DIR="$PROJECT_ROOT/scripts/init-db"

if [ ! -f "$PROJECT_ROOT/.env.dev" ]; then
    echo "Error: .env.dev file not found"
    echo "Please create .env.dev with RDS connection details"
    exit 1
fi

# Load .env.dev
export $(grep -v '^#' "$PROJECT_ROOT/.env.dev" | grep -E '^POSTGRES_' | xargs)

POSTGRES_HOST="${POSTGRES_HOST:-ingestrodb.c188ccoemu9t.eu-central-1.rds.amazonaws.com}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
POSTGRES_DB="${POSTGRES_DB:-ingestrodb}"
POSTGRES_USER="${POSTGRES_USER:-postgres}"

if [ -z "$POSTGRES_PASSWORD" ]; then
    echo "Error: POSTGRES_PASSWORD not set in .env.dev"
    exit 1
fi

echo "Setting up RDS database..."
echo "Host: $POSTGRES_HOST"
echo "Database: $POSTGRES_DB"
echo "User: $POSTGRES_USER"
echo ""

if ! command -v psql &> /dev/null; then
    echo "Error: psql not found"
    echo "Install: sudo apt-get install postgresql-client (Ubuntu) or brew install postgresql (macOS)"
    exit 1
fi

# Connect to default postgres database to create ingestrodb if needed
echo "Creating database '$POSTGRES_DB' if it doesn't exist..."
PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" -U "$POSTGRES_USER" -d postgres -c "CREATE DATABASE $POSTGRES_DB;" 2>/dev/null || echo "Database may already exist, continuing..."

# Run initialization scripts in order
echo ""
echo "Running initialization scripts..."

# Run scripts in sorted order to ensure proper sequence
for script in "$INIT_DB_DIR"/01-extensions.sql "$INIT_DB_DIR"/02-ingested-records.sql "$INIT_DB_DIR"/02-uploads.sql "$INIT_DB_DIR"/03-bad-records.sql; do
    if [ -f "$script" ]; then
        filename=$(basename "$script")
        echo "  Running $filename..."
        if ! PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$script"; then
            echo "  Error: Failed to run $filename"
            exit 1
        fi
    fi
done

echo ""
echo "✓ Database setup complete!"
echo ""
echo "You can now connect using:"
echo "  Adminer: http://localhost:8080"
echo "  CLI: pnpm db:rds"

