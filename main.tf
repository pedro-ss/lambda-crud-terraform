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
  region = var.aws_region_defined
}

# ======================
# S3 - Frontend Hosting
# ======================
resource "aws_s3_bucket" "frontend" {
  bucket = "${var.project_name}-frontend-${var.environment}"
  force_destroy = true

  tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

# Desabilita acesso público (boa prática)
resource "aws_s3_bucket_public_access_block" "frontend_block" {
  bucket = aws_s3_bucket.frontend.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Configuração de site estático
resource "aws_s3_bucket_website_configuration" "frontend_site" {
  bucket = aws_s3_bucket.frontend.bucket

  index_document {
    suffix = "index.html"
  }

  error_document {
    key = "index.html"
  }
}

# Upload dos arquivos do frontend (index.html, app.js, etc)
resource "aws_s3_object" "frontend_files" {
  for_each = fileset("${path.module}/frontend", "**")

  bucket       = aws_s3_bucket.frontend.bucket
  key          = each.value
  source       = "${path.module}/frontend/${each.value}"
  content_type = lookup(
    {
      "html" = "text/html"
      "js"   = "application/javascript"
      "css"  = "text/css"
    },
    regex("[^.]+$", each.value),
    "binary/octet-stream"
  )
}

resource "aws_cloudfront_origin_access_control" "frontend_oac" {
  name                              = "${var.project_name}-oac"
  description                       = "Access control for CloudFront to access S3"
  origin_access_control_origin_type  = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ======================
# CloudFront Distribution
# ======================
resource "aws_cloudfront_distribution" "frontend_distribution" {
  enabled = true
  comment = "CloudFront distribution for ${var.project_name}"

  origin {
    domain_name = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_id   = "s3-frontend"

    origin_access_control_id = aws_cloudfront_origin_access_control.frontend_oac.id
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "s3-frontend"

    viewer_protocol_policy = "redirect-to-https"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }

  default_root_object = "index.html"

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  price_class = "PriceClass_100"
}

resource "aws_s3_bucket_policy" "frontend_policy" {
  bucket = aws_s3_bucket.frontend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid: "AllowCloudFrontAccess"
        Effect: "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action = "s3:GetObject"
        Resource = "${aws_s3_bucket.frontend.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.frontend_distribution.arn
          }
        }
      }
    ]
  })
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
      aws_region_defined = var.aws_region_defined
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
resource "aws_api_gateway_resource" "get_task" {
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
  resource_id   = each.value == "GET" || each.value == "POST" ? aws_api_gateway_resource.task.id : aws_api_gateway_resource.task.id
  http_method   = each.value
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "crud_integration" {
  for_each = toset(local.methods)
  rest_api_id             = aws_api_gateway_rest_api.crud_api.id
  resource_id             = each.value == "GET" || each.value == "POST" ? aws_api_gateway_resource.task.id : aws_api_gateway_resource.task.id
  http_method             = aws_api_gateway_method.crud_methods[each.value].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.crud_lambda.invoke_arn
}

resource "aws_api_gateway_stage" "crud_stage" {
  stage_name    = "deploy"
  rest_api_id   = aws_api_gateway_rest_api.crud_api.id
  deployment_id = aws_api_gateway_deployment.crud_deploy.id

  variables = {
    environment = var.environment
  }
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
  value = "${aws_api_gateway_rest_api.crud_api.execution_arn}/${aws_api_gateway_stage.crud_stage.stage_name}"
}


output "dynamodb_table" {
  value = aws_dynamodb_table.task.name
}
