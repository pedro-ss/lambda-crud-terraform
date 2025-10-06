terraform {
  required_version = ">= 1.6.0"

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

# ======================
# DynamoDB
# ======================
resource "aws_dynamodb_table" "task" {
  name         = var.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }

  tags = {
    Environment = var.environment
  }
}

# ======================
# IAM Role for Lambda
# ======================
resource "aws_iam_role" "lambda_role" {
  name = "${var.project_name}-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

# Permissões para DynamoDB + logs
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "lambda_dynamodb" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess"
}

# ======================
# Lambda Function
# ======================
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda"
  output_path = "${path.module}/lambda.zip"
}

resource "aws_lambda_function" "crud_lambda" {
  function_name = "${var.project_name}-crud"
  filename      = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  handler       = "index.handler"
  runtime       = "nodejs20.x"
  role          = aws_iam_role.lambda_role.arn
  timeout       = 10

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.task.name
      AWS_REGION = var.aws_region
    }
  }

  depends_on = [aws_iam_role.lambda_role]
}

# ======================
# API Gateway
# ======================
resource "aws_api_gateway_rest_api" "crud_api" {
  name        = "${var.project_name}-api"
  description = "API Gateway for CRUD Lambda"
}

# Recurso /task
resource "aws_api_gateway_resource" "task" {
  rest_api_id = aws_api_gateway_rest_api.crud_api.id
  parent_id   = aws_api_gateway_rest_api.crud_api.root_resource_id
  path_part   = "task"
}

# Recurso /task/{id}
resource "aws_api_gateway_resource" "item" {
  rest_api_id = aws_api_gateway_rest_api.crud_api.id
  parent_id   = aws_api_gateway_resource.task.id
  path_part   = "{id}"
}

# Função que cria integração HTTP para os métodos
locals {
  methods = ["GET", "POST", "PUT", "DELETE"]
}

resource "aws_api_gateway_method" "crud_methods" {
  for_each = toset(local.methods)
  rest_api_id   = aws_api_gateway_rest_api.crud_api.id
  resource_id   = each.value == "GET" || each.value == "POST" ? aws_api_gateway_resource.task.id : aws_api_gateway_resource.item.id
  http_method   = each.value
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "crud_integration" {
  for_each = toset(local.methods)
  rest_api_id             = aws_api_gateway_rest_api.crud_api.id
  resource_id             = each.value == "GET" || each.value == "POST" ? aws_api_gateway_resource.task.id : aws_api_gateway_resource.item.id
  http_method             = aws_api_gateway_method.crud_methods[each.value].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.crud_lambda.invoke_arn
}

# Permissão para API Gateway invocar Lambda
resource "aws_lambda_permission" "apigw_lambda" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.crud_lambda.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.crud_api.execution_arn}/*/*"
}

# ======================
# Deployment
# ======================
resource "aws_api_gateway_deployment" "crud_deploy" {
  depends_on  = [aws_api_gateway_integration.crud_integration]
  rest_api_id = aws_api_gateway_rest_api.crud_api.id
}

# ======================
# Outputs
# ======================
output "api_url" {
  value = "${aws_api_gateway_deployment.crud_deploy.invoke_url}"
}

output "dynamodb_table" {
  value = aws_dynamodb_table.task.name
}
