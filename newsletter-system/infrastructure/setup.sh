#!/bin/bash

# Newsletter System AWS Setup Script
# This script sets up all required AWS resources for the newsletter system

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== Newsletter System AWS Setup ===${NC}\n"

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo -e "${RED}Error: AWS CLI is not installed${NC}"
    echo "Please install AWS CLI: https://aws.amazon.com/cli/"
    exit 1
fi

# Configuration
read -p "Enter AWS Region (default: us-east-1): " AWS_REGION
AWS_REGION=${AWS_REGION:-us-east-1}

read -p "Enter your verified SES email address (for sending newsletters): " FROM_EMAIL

if [ -z "$FROM_EMAIL" ]; then
    echo -e "${RED}Error: FROM_EMAIL is required${NC}"
    exit 1
fi

# DynamoDB Table Name
TABLE_NAME="newsletter-subscribers"

echo -e "\n${YELLOW}Step 1: Creating DynamoDB Table${NC}"

# Create DynamoDB table
aws dynamodb create-table \
    --table-name $TABLE_NAME \
    --attribute-definitions AttributeName=email,AttributeType=S \
    --key-schema AttributeName=email,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST \
    --region $AWS_REGION \
    --tags Key=Project,Value=Newsletter || echo "Table may already exist"

echo -e "${GREEN}✓ DynamoDB table created/verified${NC}\n"

echo -e "${YELLOW}Step 2: Creating IAM Role for Lambda${NC}"

# Create IAM role trust policy
cat > /tmp/lambda-trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF

# Create IAM role
ROLE_NAME="newsletter-lambda-role"
aws iam create-role \
    --role-name $ROLE_NAME \
    --assume-role-policy-document file:///tmp/lambda-trust-policy.json \
    --region $AWS_REGION 2>/dev/null || echo "Role may already exist"

# Create IAM policy for Lambda
cat > /tmp/lambda-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "dynamodb:PutItem",
        "dynamodb:GetItem",
        "dynamodb:UpdateItem",
        "dynamodb:Scan",
        "dynamodb:Query"
      ],
      "Resource": "arn:aws:dynamodb:$AWS_REGION:*:table/$TABLE_NAME"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ses:SendEmail",
        "ses:SendRawEmail"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:*:*:*"
    }
  ]
}
EOF

# Attach policy to role
POLICY_NAME="newsletter-lambda-policy"
aws iam put-role-policy \
    --role-name $ROLE_NAME \
    --policy-name $POLICY_NAME \
    --policy-document file:///tmp/lambda-policy.json

echo -e "${GREEN}✓ IAM role created/updated${NC}\n"

echo -e "${YELLOW}Step 3: Packaging Lambda Functions${NC}"

# Create deployment packages
cd ../backend/lambda

# Install dependencies
npm install

# Package subscribe function
zip -r subscribe.zip subscribe.js node_modules/

# Package unsubscribe function
zip -r unsubscribe.zip unsubscribe.js node_modules/

# Package send-newsletter function
zip -r send-newsletter.zip send-newsletter.js node_modules/

echo -e "${GREEN}✓ Lambda functions packaged${NC}\n"

echo -e "${YELLOW}Step 4: Deploying Lambda Functions${NC}"

# Get IAM role ARN
ROLE_ARN=$(aws iam get-role --role-name $ROLE_NAME --query 'Role.Arn' --output text)

# Wait for role to be available
echo "Waiting for IAM role to be available..."
sleep 10

# Deploy subscribe function
aws lambda create-function \
    --function-name newsletter-subscribe \
    --runtime nodejs18.x \
    --role $ROLE_ARN \
    --handler subscribe.handler \
    --zip-file fileb://subscribe.zip \
    --timeout 30 \
    --memory-size 256 \
    --environment Variables="{SUBSCRIBERS_TABLE_NAME=$TABLE_NAME,AWS_REGION=$AWS_REGION}" \
    --region $AWS_REGION 2>/dev/null || \
aws lambda update-function-code \
    --function-name newsletter-subscribe \
    --zip-file fileb://subscribe.zip \
    --region $AWS_REGION

# Deploy unsubscribe function
aws lambda create-function \
    --function-name newsletter-unsubscribe \
    --runtime nodejs18.x \
    --role $ROLE_ARN \
    --handler unsubscribe.handler \
    --zip-file fileb://unsubscribe.zip \
    --timeout 30 \
    --memory-size 256 \
    --environment Variables="{SUBSCRIBERS_TABLE_NAME=$TABLE_NAME,AWS_REGION=$AWS_REGION}" \
    --region $AWS_REGION 2>/dev/null || \
aws lambda update-function-code \
    --function-name newsletter-unsubscribe \
    --zip-file fileb://unsubscribe.zip \
    --region $AWS_REGION

# Deploy send-newsletter function
aws lambda create-function \
    --function-name newsletter-send \
    --runtime nodejs18.x \
    --role $ROLE_ARN \
    --handler send-newsletter.handler \
    --zip-file fileb://send-newsletter.zip \
    --timeout 300 \
    --memory-size 512 \
    --environment Variables="{SUBSCRIBERS_TABLE_NAME=$TABLE_NAME,FROM_EMAIL=$FROM_EMAIL,AWS_REGION=$AWS_REGION}" \
    --region $AWS_REGION 2>/dev/null || \
aws lambda update-function-code \
    --function-name newsletter-send \
    --zip-file fileb://send-newsletter.zip \
    --region $AWS_REGION

echo -e "${GREEN}✓ Lambda functions deployed${NC}\n"

echo -e "${YELLOW}Step 5: Creating Lambda Function URLs${NC}"

# Create Function URL for subscribe
SUBSCRIBE_URL=$(aws lambda create-function-url-config \
    --function-name newsletter-subscribe \
    --auth-type NONE \
    --cors "AllowOrigins=*,AllowMethods=POST,AllowHeaders=Content-Type" \
    --region $AWS_REGION \
    --query 'FunctionUrl' \
    --output text 2>/dev/null || \
aws lambda get-function-url-config \
    --function-name newsletter-subscribe \
    --region $AWS_REGION \
    --query 'FunctionUrl' \
    --output text)

# Add permission for Function URL
aws lambda add-permission \
    --function-name newsletter-subscribe \
    --statement-id FunctionURLAllowPublicAccess \
    --action lambda:InvokeFunctionUrl \
    --principal "*" \
    --function-url-auth-type NONE \
    --region $AWS_REGION 2>/dev/null || echo "Permission may already exist"

# Create Function URL for unsubscribe
UNSUBSCRIBE_URL=$(aws lambda create-function-url-config \
    --function-name newsletter-unsubscribe \
    --auth-type NONE \
    --cors "AllowOrigins=*,AllowMethods=GET,POST,AllowHeaders=Content-Type" \
    --region $AWS_REGION \
    --query 'FunctionUrl' \
    --output text 2>/dev/null || \
aws lambda get-function-url-config \
    --function-name newsletter-unsubscribe \
    --region $AWS_REGION \
    --query 'FunctionUrl' \
    --output text)

# Add permission for Function URL
aws lambda add-permission \
    --function-name newsletter-unsubscribe \
    --statement-id FunctionURLAllowPublicAccess \
    --action lambda:InvokeFunctionUrl \
    --principal "*" \
    --function-url-auth-type NONE \
    --region $AWS_REGION 2>/dev/null || echo "Permission may already exist"

# Update send-newsletter function with unsubscribe URL
aws lambda update-function-configuration \
    --function-name newsletter-send \
    --environment Variables="{SUBSCRIBERS_TABLE_NAME=$TABLE_NAME,FROM_EMAIL=$FROM_EMAIL,UNSUBSCRIBE_BASE_URL=$UNSUBSCRIBE_URL,AWS_REGION=$AWS_REGION}" \
    --region $AWS_REGION > /dev/null

echo -e "${GREEN}✓ Function URLs created${NC}\n"

# Cleanup
rm /tmp/lambda-trust-policy.json /tmp/lambda-policy.json

echo -e "${GREEN}=== Setup Complete ===${NC}\n"

echo -e "${YELLOW}Important Information:${NC}"
echo -e "Subscribe Function URL: ${GREEN}$SUBSCRIBE_URL${NC}"
echo -e "Unsubscribe Function URL: ${GREEN}$UNSUBSCRIBE_URL${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "1. Update frontend/subscribe.js with the Subscribe Function URL"
echo "2. Verify your FROM_EMAIL in AWS SES if you haven't already"
echo "3. Upload frontend files to your S3 bucket"
echo "4. Test the subscription form"
echo ""
echo -e "${YELLOW}To send a newsletter, invoke the newsletter-send Lambda function with:${NC}"
echo '{"subject": "Your Subject", "htmlBody": "<h1>Your HTML content</h1>", "textBody": "Your plain text content"}'
