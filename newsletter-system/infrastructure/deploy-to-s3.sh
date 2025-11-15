#!/bin/bash

# Script to deploy frontend files to S3 and invalidate CloudFront cache

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}=== Deploy Newsletter Frontend to S3 ===${NC}\n"

# Get S3 bucket name
read -p "Enter your S3 bucket name: " S3_BUCKET

if [ -z "$S3_BUCKET" ]; then
    echo "Error: S3 bucket name is required"
    exit 1
fi

# Get optional CloudFront distribution ID
read -p "Enter CloudFront distribution ID (optional, press enter to skip): " CF_DISTRIBUTION_ID

# Get optional subdirectory
read -p "Enter subdirectory path in S3 (optional, e.g., 'newsletter' - press enter for root): " SUBDIRECTORY

# Build the S3 path
if [ -n "$SUBDIRECTORY" ]; then
    S3_PATH="s3://$S3_BUCKET/$SUBDIRECTORY/"
else
    S3_PATH="s3://$S3_BUCKET/"
fi

echo -e "\n${YELLOW}Uploading files to $S3_PATH${NC}"

# Upload frontend files
cd ../frontend

aws s3 cp subscribe-form.html $S3_PATH --content-type "text/html"
aws s3 cp subscribe.js $S3_PATH --content-type "application/javascript"
aws s3 cp styles.css $S3_PATH --content-type "text/css"

echo -e "${GREEN}✓ Files uploaded successfully${NC}\n"

# Invalidate CloudFront cache if distribution ID provided
if [ -n "$CF_DISTRIBUTION_ID" ]; then
    echo -e "${YELLOW}Invalidating CloudFront cache...${NC}"

    if [ -n "$SUBDIRECTORY" ]; then
        aws cloudfront create-invalidation \
            --distribution-id $CF_DISTRIBUTION_ID \
            --paths "/$SUBDIRECTORY/*"
    else
        aws cloudfront create-invalidation \
            --distribution-id $CF_DISTRIBUTION_ID \
            --paths "/subscribe-form.html" "/subscribe.js" "/styles.css"
    fi

    echo -e "${GREEN}✓ CloudFront cache invalidated${NC}\n"
fi

echo -e "${GREEN}=== Deployment Complete ===${NC}\n"

if [ -n "$SUBDIRECTORY" ]; then
    echo -e "Your newsletter form is available at: https://your-domain.com/$SUBDIRECTORY/subscribe-form.html"
else
    echo -e "Your newsletter form is available at: https://your-domain.com/subscribe-form.html"
fi
