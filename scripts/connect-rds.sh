#!/bin/bash

# Connect to RDS PostgreSQL database
# Reads connection details from .env.dev

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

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

echo "Connecting to RDS PostgreSQL..."
echo "Host: $POSTGRES_HOST"
echo "Port: $POSTGRES_PORT"
echo "Database: $POSTGRES_DB"
echo "User: $POSTGRES_USER"
echo ""

if command -v psql &> /dev/null; then
    PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" -U "$POSTGRES_USER" -d "$POSTGRES_DB"
else
    echo "psql not found. Install PostgreSQL client:"
    echo "  Ubuntu/Debian: sudo apt-get install postgresql-client"
    echo "  macOS: brew install postgresql"
    echo ""
    echo "Or use Adminer: http://localhost:8080"
    echo "  System: PostgreSQL"
    echo "  Server: $POSTGRES_HOST"
    echo "  Username: $POSTGRES_USER"
    echo "  Password: [from .env.dev]"
    echo "  Database: $POSTGRES_DB"
    exit 1
fi

