#!/bin/bash

# Setup S3 event trigger for Lambda in LocalStack
# This is needed because LocalStack doesn't automatically configure S3->Lambda triggers
# For non-local stages (dev, prod), Serverless Framework handles S3 triggers automatically

set -e

# Check if S3_TRIGGER is disabled
if [ "${S3_TRIGGER}" = "false" ]; then
  echo "S3_TRIGGER is set to false. Skipping S3 trigger setup."
  exit 0
fi

# Check if this is a local stage (only needed for LocalStack)
STAGE="${SERVERLESS_STAGE:-local}"
if [ "$STAGE" != "local" ]; then
  echo "Stage is '$STAGE', not 'local'. S3 triggers are handled automatically by Serverless Framework."
  echo "Skipping manual S3 trigger setup."
  exit 0
fi

ENDPOINT="${AWS_ENDPOINT:-http://localhost:4566}"
REGION="${AWS_REGION:-eu-central-1}"
BUCKET_NAME="${S3_BUCKET_NAME:-ingestro-bucket}"
LAMBDA_NAME="${1:-ingestro-data-orchestrator-local-dataTrigger}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}Setting up S3 -> Lambda trigger${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Get Lambda ARN
echo -e "${YELLOW}1. Finding Lambda function...${NC}"
LAMBDA_ARN=$(aws lambda get-function \
  --function-name "$LAMBDA_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --output json 2>/dev/null | jq -r '.Configuration.FunctionArn // empty')

if [ -z "$LAMBDA_ARN" ]; then
  echo -e "  ${RED}Lambda function '$LAMBDA_NAME' not found${NC}"
  echo "  Make sure the data-orchestrator service is deployed: pnpm deploy:data-orchestrator"
  exit 1
fi

echo -e "  ${GREEN}✓ Found: $LAMBDA_ARN${NC}"
echo ""

# Configure S3 bucket notification
echo -e "${YELLOW}2. Configuring S3 bucket notification...${NC}"
aws s3api put-bucket-notification-configuration \
  --bucket "$BUCKET_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  --notification-configuration "{\"LambdaFunctionConfigurations\":[{\"Id\":\"s3-trigger\",\"LambdaFunctionArn\":\"$LAMBDA_ARN\",\"Events\":[\"s3:ObjectCreated:*\"]}]}" \
  > /dev/null 2>&1

echo -e "  ${GREEN}✓ S3 notification configured${NC}"
echo ""

# Add Lambda permission for S3
echo -e "${YELLOW}3. Adding Lambda invoke permission for S3...${NC}"
aws lambda add-permission \
  --function-name "$LAMBDA_NAME" \
  --statement-id "s3-trigger-permission" \
  --action "lambda:InvokeFunction" \
  --principal "s3.amazonaws.com" \
  --source-arn "arn:aws:s3:::$BUCKET_NAME" \
  --endpoint-url "$ENDPOINT" \
  --region "$REGION" \
  > /dev/null 2>&1 || echo -e "  ${YELLOW}⚠ Permission may already exist${NC}"

echo -e "  ${GREEN}✓ Lambda permission configured${NC}"
echo ""

echo -e "${GREEN}✓ Setup complete!${NC}"
echo ""
echo "Now when you upload files to S3, the Lambda will be triggered and start Step Function executions."
echo "Test it: pnpm upload:test"

