output "lambda_function_name" {
  value = aws_lambda_function.crud_lambda.function_name
}

output "api_endpoint" {
  value = "${aws_api_gateway_deployment.crud_deploy.invoke_url}"
}
