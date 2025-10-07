output "lambda_function_name" {
  value = aws_lambda_function.crud_lambda.function_name
}

output "frontend_bucket" {
  value = aws_s3_bucket.frontend.bucket
}

output "cloudfront_url" {
  value = aws_cloudfront_distribution.frontend_distribution.domain_name
  description = "URL pública do frontend via CloudFront"
}

output "api_endpoint" {
  value = "${aws_api_gateway_deployment.crud_deploy.invoke_url}"
  description = "URL Base do CloudFront para a API"
}
