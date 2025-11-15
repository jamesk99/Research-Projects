# Terraform configuration for Newsletter System
# Alternative to the shell script for infrastructure-as-code approach

terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Variables
variable "aws_region" {
  description = "AWS region for resources"
  type        = string
  default     = "us-east-1"
}

variable "from_email" {
  description = "Verified SES email address for sending newsletters"
  type        = string
}

variable "table_name" {
  description = "DynamoDB table name for subscribers"
  type        = string
  default     = "newsletter-subscribers"
}

# DynamoDB Table
resource "aws_dynamodb_table" "subscribers" {
  name           = var.table_name
  billing_mode   = "PAY_PER_REQUEST"
  hash_key       = "email"

  attribute {
    name = "email"
    type = "S"
  }

  tags = {
    Project = "Newsletter"
    ManagedBy = "Terraform"
  }
}

# IAM Role for Lambda
resource "aws_iam_role" "lambda_role" {
  name = "newsletter-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Project = "Newsletter"
  }
}

# IAM Policy for Lambda
resource "aws_iam_role_policy" "lambda_policy" {
  name = "newsletter-lambda-policy"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:UpdateItem",
          "dynamodb:Scan",
          "dynamodb:Query"
        ]
        Resource = aws_dynamodb_table.subscribers.arn
      },
      {
        Effect = "Allow"
        Action = [
          "ses:SendEmail",
          "ses:SendRawEmail"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

# Lambda Function: Subscribe
resource "aws_lambda_function" "subscribe" {
  filename         = "${path.module}/../../backend/lambda/subscribe.zip"
  function_name    = "newsletter-subscribe"
  role            = aws_iam_role.lambda_role.arn
  handler         = "subscribe.handler"
  source_code_hash = filebase64sha256("${path.module}/../../backend/lambda/subscribe.zip")
  runtime         = "nodejs18.x"
  timeout         = 30
  memory_size     = 256

  environment {
    variables = {
      SUBSCRIBERS_TABLE_NAME = var.table_name
      AWS_REGION            = var.aws_region
    }
  }

  tags = {
    Project = "Newsletter"
  }
}

# Lambda Function URL: Subscribe
resource "aws_lambda_function_url" "subscribe" {
  function_name      = aws_lambda_function.subscribe.function_name
  authorization_type = "NONE"

  cors {
    allow_origins = ["*"]
    allow_methods = ["POST", "OPTIONS"]
    allow_headers = ["Content-Type"]
  }
}

resource "aws_lambda_permission" "subscribe_url" {
  statement_id           = "FunctionURLAllowPublicAccess"
  action                = "lambda:InvokeFunctionUrl"
  function_name         = aws_lambda_function.subscribe.function_name
  principal             = "*"
  function_url_auth_type = "NONE"
}

# Lambda Function: Unsubscribe
resource "aws_lambda_function" "unsubscribe" {
  filename         = "${path.module}/../../backend/lambda/unsubscribe.zip"
  function_name    = "newsletter-unsubscribe"
  role            = aws_iam_role.lambda_role.arn
  handler         = "unsubscribe.handler"
  source_code_hash = filebase64sha256("${path.module}/../../backend/lambda/unsubscribe.zip")
  runtime         = "nodejs18.x"
  timeout         = 30
  memory_size     = 256

  environment {
    variables = {
      SUBSCRIBERS_TABLE_NAME = var.table_name
      AWS_REGION            = var.aws_region
    }
  }

  tags = {
    Project = "Newsletter"
  }
}

# Lambda Function URL: Unsubscribe
resource "aws_lambda_function_url" "unsubscribe" {
  function_name      = aws_lambda_function.unsubscribe.function_name
  authorization_type = "NONE"

  cors {
    allow_origins = ["*"]
    allow_methods = ["GET", "POST", "OPTIONS"]
    allow_headers = ["Content-Type"]
  }
}

resource "aws_lambda_permission" "unsubscribe_url" {
  statement_id           = "FunctionURLAllowPublicAccess"
  action                = "lambda:InvokeFunctionUrl"
  function_name         = aws_lambda_function.unsubscribe.function_name
  principal             = "*"
  function_url_auth_type = "NONE"
}

# Lambda Function: Send Newsletter
resource "aws_lambda_function" "send_newsletter" {
  filename         = "${path.module}/../../backend/lambda/send-newsletter.zip"
  function_name    = "newsletter-send"
  role            = aws_iam_role.lambda_role.arn
  handler         = "send-newsletter.handler"
  source_code_hash = filebase64sha256("${path.module}/../../backend/lambda/send-newsletter.zip")
  runtime         = "nodejs18.x"
  timeout         = 300
  memory_size     = 512

  environment {
    variables = {
      SUBSCRIBERS_TABLE_NAME = var.table_name
      FROM_EMAIL            = var.from_email
      UNSUBSCRIBE_BASE_URL  = aws_lambda_function_url.unsubscribe.function_url
      AWS_REGION            = var.aws_region
    }
  }

  tags = {
    Project = "Newsletter"
  }
}

# Outputs
output "subscribe_url" {
  description = "Subscribe Lambda Function URL"
  value       = aws_lambda_function_url.subscribe.function_url
}

output "unsubscribe_url" {
  description = "Unsubscribe Lambda Function URL"
  value       = aws_lambda_function_url.unsubscribe.function_url
}

output "dynamodb_table_name" {
  description = "DynamoDB table name"
  value       = aws_dynamodb_table.subscribers.name
}
