#!/bin/bash
# Script de Deploy e Build

# 1. Executa o Terraform
echo "Aplicando infraestrutura via Terraform..."
terraform apply -auto-approve

# 2. Captura a URL da API
API_URL=$(terraform output -raw api_endpoint)

if [ -z "$API_URL" ]; then
    echo "ERRO: Não foi possível obter a URL base da API do Terraform."
    exit 1
fi
echo "URL da API obtida: $API_URL"


# 3. Captura o Nome do Bucket S3 (NOVO PASSO)
S3_BUCKET_NAME=$(terraform output -raw frontend_bucket)

if [ -z "$S3_BUCKET_NAME" ]; then
    echo "ERRO: Não foi possível obter o nome do bucket S3 do Terraform."
    exit 1
fi
echo "Bucket S3 obtido: s3://$S3_BUCKET_NAME"


# 4. Geração do arquivo .env.deploy para o Build do React
echo "Gerando .env.deploy com a URL dinâmica..."
echo "REACT_APP_API_BASE_URL=$API_URL" > ./frontend/.env.deploy


# 5. Executa o Build do Frontend
echo "Iniciando o build do React..."
cd ./frontend
npm install
npm run build 


# 6. Fazer Upload para o S3 (Usando a variável capturada)
echo "Fazendo upload da pasta build/ para s3://$S3_BUCKET_NAME..."
# O comando aws s3 sync usa a variável S3_BUCKET_NAME para o destino.
aws s3 sync build/ s3://$S3_BUCKET_NAME --delete

echo "Deploy finalizado com sucesso!"