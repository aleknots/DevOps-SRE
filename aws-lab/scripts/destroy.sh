#!/bin/bash
set -euo pipefail

# Script para destruir TODA a infraestrutura automaticamente
# Uso: ./scripts/destroy.sh [dev|stg|prod]

ENVIRONMENT="${1:-dev}"
AWS_REGION="${AWS_REGION:-us-east-1}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

main() {
    [[ "$ENVIRONMENT" =~ ^(dev|stg|prod)$ ]] || { log_error "Ambiente inválido: dev|stg|prod"; exit 1; }

    log_error "⚠️  ATENÇÃO: Isso irá DESTRUIR TODA a infraestrutura (main + network + backend)!"
    read -p "Tem certeza? Digite 'DESTROY' para confirmar: " confirm

    if [[ "$confirm" != "DESTROY" ]]; then
        log_info "Operação cancelada"
        exit 0
    fi

    log_info "Iniciando destruição completa..."
    
    # 0. Limpar locks corrompidos do DynamoDB
    log_info "Limpando locks do DynamoDB..."
    aws dynamodb scan --table-name devops-aws-remote-backend-locks --query 'Items[].LockID.S' --output text 2>/dev/null | \
    xargs -r -I {} aws dynamodb delete-item --table-name devops-aws-remote-backend-locks --key '{"LockID":{"S":"{}"}}' 2>/dev/null || true
    
    # 1. Destruir main stack PRIMEIRO (instâncias, ALB, etc)
    log_warn "Destruindo main stack - ${ENVIRONMENT}"
    cd ../terraform/main-stack
    
    # Obter bucket name antes de destruir
    BUCKET_NAME=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name 2>/dev/null || echo "")
    
    if [ -f backend.tfvars ] && [ -n "$BUCKET_NAME" ]; then
        rm -rf .terraform .terraform.lock.hcl || true
        terraform init -backend-config=backend.tfvars || true
        terraform workspace select "${ENVIRONMENT}" 2>/dev/null || terraform workspace select default 2>/dev/null || true
        terraform destroy -var-file="environments/${ENVIRONMENT}.tfvars" \
            -var "remote_state_bucket=${BUCKET_NAME}" \
            -var "remote_state_key=network/terraform.tfstate" \
            -var "remote_state_region=${AWS_REGION}" \
            -auto-approve || true
    else
        log_warn "Backend não encontrado, tentando destruição local..."
        rm -rf .terraform .terraform.lock.hcl || true
        terraform init || true
        terraform destroy -var-file="environments/${ENVIRONMENT}.tfvars" -auto-approve || true
    fi
    cd ../../scripts

    # 2. Destruir network stack DEPOIS (VPC, subnets, etc)
    log_warn "Destruindo network stack..."
    cd ../terraform/network-stack
    
    if [ -n "$BUCKET_NAME" ]; then
        rm -rf .terraform .terraform.lock.hcl || true
        terraform init -backend-config="bucket=${BUCKET_NAME}" \
                       -backend-config="key=network/terraform.tfstate" \
                       -backend-config="region=${AWS_REGION}" || true
    else
        rm -rf .terraform .terraform.lock.hcl || true
        terraform init || true
    fi
    
    terraform destroy -auto-approve || true
    cd ../../scripts

    # 3. Destruir backend stack POR ÚLTIMO (S3, DynamoDB)
    log_warn "Destruindo backend stack..."
    cd ../terraform/remote-backend-stack
    
    # Limpar providers corrompidos
    log_info "Limpando providers corrompidos..."
    rm -rf .terraform .terraform.lock.hcl || true
    
    # Tentar init com upgrade
    terraform init -upgrade || {
        log_warn "Init falhou, limpando cache global..."
        rm -rf ~/.terraform.d/plugin-cache/* 2>/dev/null || true
        terraform init -upgrade || true
    }
    
    terraform destroy -auto-approve || true
    cd ../../scripts

    log_info "Destruição completa concluída! 🗑️"
}

main
