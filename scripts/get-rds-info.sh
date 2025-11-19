#!/bin/bash

# Get RDS instance information including master username
# Usage: ./get-rds-info.sh [instance-identifier]

set -e

INSTANCE_ID="${1:-ingestrodb}"

echo "Fetching RDS instance information for: $INSTANCE_ID"
echo ""

if ! command -v aws &> /dev/null; then
    echo "Error: AWS CLI not found"
    echo "Install: https://aws.amazon.com/cli/"
    exit 1
fi

echo "Instance details:"
aws rds describe-db-instances \
    --db-instance-identifier "$INSTANCE_ID" \
    --query 'DBInstances[0].{Endpoint:Endpoint.Address,Port:Endpoint.Port,DBName:DBName,MasterUsername:MasterUsername,Engine:Engine,Status:DBInstanceStatus}' \
    --output table 2>/dev/null || {
    echo "Error: Could not fetch RDS instance details"
    echo "Make sure:"
    echo "  1. AWS CLI is configured (aws configure --profile ingestro)"
    echo "  2. AWS_PROFILE=ingestro is set"
    echo "  3. Instance identifier is correct: $INSTANCE_ID"
    exit 1
}

echo ""
echo "Note: Password is not stored by AWS for security reasons."
echo "To reset password:"
echo "  aws rds modify-db-instance --db-instance-identifier $INSTANCE_ID --master-user-password NEW_PASSWORD --apply-immediately"
echo ""
echo "Or via AWS Console:"
echo "  RDS → Databases → $INSTANCE_ID → Modify → Change master password"

