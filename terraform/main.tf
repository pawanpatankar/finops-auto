provider "aws" {
  region = var.region
}

# DynamoDB table
resource "aws_dynamodb_table" "finops_resources" {
  name         = "finops_resources"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "resource_id"

  attribute {
    name = "resource_id"
    type = "S"
  }

  tags = {
    Project = "FinOpsAuto"
  }
}

# IAM role
resource "aws_iam_role" "lambda_role" {
  name = "finops_lambda_role"
  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Action": "sts:AssumeRole",
    "Principal": {"Service": "lambda.amazonaws.com"},
    "Effect": "Allow"
  }]
}
EOF
}

resource "aws_iam_policy" "lambda_policy" {
  name   = "finops_lambda_policy"
  policy = file("${path.module}/lambda_policy.json")
}

resource "aws_iam_role_policy_attachment" "attach_policy" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = aws_iam_policy.lambda_policy.arn
}

# --- Scanner Lambda ---
resource "aws_lambda_function" "scanner" {
  function_name = "finops-scanner"
  filename      = "../lambda_deploy/finops-scanner.zip"
  handler       = "handler.lambda_handler"
  runtime       = var.lambda_runtime
  role          = aws_iam_role.lambda_role.arn
  timeout       = var.lambda_timeout
  memory_size   = 256

  environment {
    variables = {
      DDB_TABLE   = aws_dynamodb_table.finops_resources.name
      DELETE_DAYS = "10"
    }
  }
}

# --- Cleaner Lambda ---
resource "aws_lambda_function" "cleaner" {
  function_name = "finops-cleaner"
  filename      = "../lambda_deploy/finops-cleaner.zip"
  handler       = "handler.lambda_handler"
  runtime       = var.lambda_runtime
  role          = aws_iam_role.lambda_role.arn
  timeout       = var.lambda_timeout
  memory_size   = 256

  environment {
    variables = {
      DDB_TABLE = aws_dynamodb_table.finops_resources.name
    }
  }
}

resource "aws_lambda_permission" "allow_eventbridge_scanner" {
  statement_id  = "AllowScannerInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.scanner.function_name
  principal     = "events.amazonaws.com"
}

resource "aws_lambda_permission" "allow_eventbridge_cleaner" {
  statement_id  = "AllowCleanerInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.cleaner.function_name
  principal     = "events.amazonaws.com"
}

# EventBridge schedules
resource "aws_cloudwatch_event_rule" "daily_scan" {
  name                = "finops-daily-scan"
  schedule_expression = "rate(1 day)"
}

resource "aws_cloudwatch_event_target" "scanner_target" {
  rule      = aws_cloudwatch_event_rule.daily_scan.name
  target_id = "finops-scanner"
  arn       = aws_lambda_function.scanner.arn
}

resource "aws_cloudwatch_event_rule" "daily_clean" {
  name                = "finops-daily-clean"
  schedule_expression = "rate(1 day)"
}

resource "aws_cloudwatch_event_target" "cleaner_target" {
  rule      = aws_cloudwatch_event_rule.daily_clean.name
  target_id = "finops-cleaner"
  arn       = aws_lambda_function.cleaner.arn
}
