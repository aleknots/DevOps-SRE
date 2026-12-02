#!/bin/bash
set -euo pipefail

# Script unificado para gerenciar lab DevOps/SRE AWS
# Uso: ./lab.sh [deploy|destroy|ec2-only|cleanup] [dev|stg|prod]

COMMAND="${1:-help}"
ENVIRONMENT="${2:-dev}"
AWS_REGION="${AWS_REGION:-us-east-1}"

# Cores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }

show_help() {
    cat << EOF
🚀 Lab DevOps/SRE AWS - Script Unificado

Uso: ./lab.sh COMANDO [AMBIENTE]

COMANDOS:
  deploy     - Deploy completo (backend + network + main)
  destroy    - Destroy completo (main + network + backend)
  ec2-only   - Deploy apenas instâncias EC2
  cleanup    - Limpeza forçada via AWS CLI
  help       - Mostra esta ajuda

AMBIENTES:
  dev        - Desenvolvimento (t2.small)
  stg        - Homologação (t2.medium)  
  prod       - Produção (t2.large)

EXEMPLOS:
  ./lab.sh deploy dev      # Deploy ambiente dev
  ./lab.sh destroy prod    # Destroy ambiente prod
  ./lab.sh ec2-only stg    # Apenas EC2 no stg
  ./lab.sh cleanup         # Limpeza forçada

EOF
}

check_prerequisites() {
    log_step "Verificando pré-requisitos..."
    command -v terraform >/dev/null || { log_error "Terraform não encontrado"; exit 1; }
    command -v aws >/dev/null || { log_error "AWS CLI não encontrado"; exit 1; }
    aws sts get-caller-identity >/dev/null || { log_error "Credenciais AWS inválidas"; exit 1; }
    log_info "Pré-requisitos verificados ✓"
}

deploy_backend() {
    log_step "Deploy backend remoto..."
    cd ../terraform/remote-backend-stack
    terraform init -upgrade || { rm -rf .terraform .terraform.lock.hcl; terraform init -upgrade; }
    terraform apply -auto-approve
    cd ../../scripts
}

deploy_network() {
    log_step "Deploy network stack..."
    cd ../terraform/network-stack
    BUCKET_NAME=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name)
    terraform init -backend-config="bucket=${BUCKET_NAME}" \
                   -backend-config="key=network/terraform.tfstate" \
                   -backend-config="region=${AWS_REGION}" || {
        rm -rf .terraform .terraform.lock.hcl
        terraform init -backend-config="bucket=${BUCKET_NAME}" \
                       -backend-config="key=network/terraform.tfstate" \
                       -backend-config="region=${AWS_REGION}"
    }
    terraform apply -auto-approve
    cd ../../scripts
}

deploy_main() {
    log_step "Deploy main stack - ${ENVIRONMENT}"
    cd ../terraform/main-stack
    
    # Limpar recursos IAM conflitantes
    log_info "Limpando recursos IAM conflitantes..."
    aws iam detach-role-policy --role-name "lambda-ec2-scheduler-role-${ENVIRONMENT}" --policy-arn "arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):policy/lambda-ec2-scheduler-policy-${ENVIRONMENT}" 2>/dev/null || true
    aws iam delete-policy --policy-arn "arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):policy/lambda-ec2-scheduler-policy-${ENVIRONMENT}" 2>/dev/null || true
    aws iam delete-role --role-name "lambda-ec2-scheduler-role-${ENVIRONMENT}" 2>/dev/null || true

    BUCKET_NAME=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name)
    
    # Criar backend.tfvars
    if [ ! -f backend.tfvars ]; then
        log_info "Criando backend.tfvars..."
        cat > backend.tfvars << EOF
bucket         = "${BUCKET_NAME}"
key            = "main-stack/terraform.tfstate"
region         = "${AWS_REGION}"
encrypt        = true
dynamodb_table = "devops-aws-remote-backend-locks"
EOF
    fi

    terraform init -backend-config=backend.tfvars || {
        rm -rf .terraform .terraform.lock.hcl
        terraform init -backend-config=backend.tfvars
    }
    
    terraform workspace select "${ENVIRONMENT}" 2>/dev/null || terraform workspace new "${ENVIRONMENT}"
    terraform apply -var-file="environments/${ENVIRONMENT}.tfvars" \
        -var "remote_state_bucket=${BUCKET_NAME}" \
        -var "remote_state_key=network/terraform.tfstate" \
        -var "remote_state_region=${AWS_REGION}" \
        -auto-approve

    # Mostrar instâncias criadas
    log_info "Instâncias criadas:"
    aws ec2 describe-instances \
        --filters "Name=tag:Project,Values=devops-aws" "Name=instance-state-name,Values=running,pending" \
        --query "Reservations[*].Instances[*].[Tags[?Key=='Name'].Value|[0],InstanceId,PublicIpAddress,PrivateIpAddress,State.Name]" \
        --output table || true
    
    cd ../../scripts
}

deploy_ec2_only() {
    log_step "Deploy apenas instâncias EC2 - ${ENVIRONMENT}"
    cd ../terraform/main-stack
    
    BUCKET_NAME=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name 2>/dev/null || echo "")
    
    if [ -z "$BUCKET_NAME" ]; then
        log_error "Backend não encontrado. Execute primeiro: ./lab.sh deploy ${ENVIRONMENT}"
        exit 1
    fi
    
    terraform init -backend-config=backend.tfvars || {
        rm -rf .terraform .terraform.lock.hcl
        terraform init -backend-config=backend.tfvars
    }
    
    terraform workspace select "${ENVIRONMENT}" 2>/dev/null || terraform workspace new "${ENVIRONMENT}"
    terraform apply -var-file="environments/${ENVIRONMENT}.tfvars" \
        -var "remote_state_bucket=${BUCKET_NAME}" \
        -var "remote_state_key=network/terraform.tfstate" \
        -var "remote_state_region=${AWS_REGION}" \
        -target=module.ec2_instances -auto-approve
    
    cd ../../ansible
    bash update-inventory.sh
    log_info "Inventário Ansible atualizado"
    cd ../scripts
}

destroy_lab() {
    log_step "Destruindo lab completo - ${ENVIRONMENT}"
    
    log_error "⚠️  ATENÇÃO: Isso irá DESTRUIR TODA a infraestrutura!"
    read -p "Tem certeza? Digite 'DESTROY' para confirmar: " confirm
    
    if [[ "$confirm" != "DESTROY" ]]; then
        log_info "Operação cancelada"
        exit 0
    fi

    # Limpar locks DynamoDB
    log_info "Limpando locks do DynamoDB..."
    aws dynamodb scan --table-name devops-aws-remote-backend-locks --query 'Items[].LockID.S' --output text 2>/dev/null | \
    xargs -r -I {} aws dynamodb delete-item --table-name devops-aws-remote-backend-locks --key '{"LockID":{"S":"{}"}}' 2>/dev/null || true
    
    # 1. Main stack
    log_warn "Destruindo main stack..."
    cd ../terraform/main-stack
    BUCKET_NAME=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name 2>/dev/null || echo "")
    
    if [ -f backend.tfvars ] && [ -n "$BUCKET_NAME" ]; then
        rm -rf .terraform .terraform.lock.hcl || true
        terraform init -backend-config=backend.tfvars || true
        terraform workspace select "${ENVIRONMENT}" 2>/dev/null || true
        terraform destroy -var-file="environments/${ENVIRONMENT}.tfvars" \
            -var "remote_state_bucket=${BUCKET_NAME}" \
            -var "remote_state_key=network/terraform.tfstate" \
            -var "remote_state_region=${AWS_REGION}" \
            -auto-approve || true
    fi
    cd ../../scripts

    # 2. Network stack
    log_warn "Destruindo network stack..."
    cd ../terraform/network-stack
    if [ -n "$BUCKET_NAME" ]; then
        rm -rf .terraform .terraform.lock.hcl || true
        terraform init -backend-config="bucket=${BUCKET_NAME}" \
                       -backend-config="key=network/terraform.tfstate" \
                       -backend-config="region=${AWS_REGION}" || true
    fi
    terraform destroy -auto-approve || true
    cd ../../scripts

    # 3. Backend stack
    log_warn "Destruindo backend stack..."
    cd ../terraform/remote-backend-stack
    rm -rf .terraform .terraform.lock.hcl || true
    terraform init -upgrade || true
    terraform destroy -auto-approve || true
    cd ../../scripts

    log_info "Destruição completa concluída! 🗑️"
}

cleanup_force() {
    log_error "🚨 LIMPEZA FORÇADA - Removendo recursos AWS diretamente"
    read -p "Tem certeza? Digite 'FORCE' para confirmar: " confirm
    
    if [[ "$confirm" != "FORCE" ]]; then
        log_info "Operação cancelada"
        exit 0
    fi
    
    export AWS_PAGER=""
    
    # Terminar instâncias EC2
    log_warn "Terminando instâncias EC2..."
    aws ec2 describe-instances \
        --filters "Name=tag:Project,Values=devops-aws" "Name=instance-state-name,Values=running,stopped" \
        --query 'Reservations[].Instances[].InstanceId' \
        --output text | xargs -r aws ec2 terminate-instances --instance-ids || true
    
    sleep 30
    
    # Deletar ALB e Target Groups
    log_warn "Removendo Load Balancers..."
    aws elbv2 describe-load-balancers \
        --query 'LoadBalancers[?contains(LoadBalancerName, `devops-lab`)].LoadBalancerArn' \
        --output text | xargs -r -I {} aws elbv2 delete-load-balancer --load-balancer-arn {} || true
    
    aws elbv2 describe-target-groups \
        --query 'TargetGroups[?contains(TargetGroupName, `devops-lab`)].TargetGroupArn' \
        --output text | xargs -r -I {} aws elbv2 delete-target-group --target-group-arn {} || true
    
    # Deletar VPC e componentes
    log_warn "Removendo VPC..."
    VPC_ID=$(aws ec2 describe-vpcs \
        --filters "Name=tag:Project,Values=devops-aws" \
        --query 'Vpcs[0].VpcId' --output text 2>/dev/null || echo "")
    
    if [ "$VPC_ID" != "None" ] && [ -n "$VPC_ID" ]; then
        # Internet Gateway
        aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC_ID" \
            --query 'InternetGateways[].InternetGatewayId' --output text | \
            xargs -r -I {} sh -c "aws ec2 detach-internet-gateway --internet-gateway-id {} --vpc-id $VPC_ID && aws ec2 delete-internet-gateway --internet-gateway-id {}" || true
        
        # Subnets
        aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" \
            --query 'Subnets[].SubnetId' --output text | \
            xargs -r -I {} aws ec2 delete-subnet --subnet-id {} || true
        
        # Security Groups
        aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" \
            --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text | \
            xargs -r -I {} aws ec2 delete-security-group --group-id {} || true
        
        # VPC
        aws ec2 delete-vpc --vpc-id "$VPC_ID" || true
    fi
    
    # Lambda e IAM
    log_warn "Removendo Lambda e IAM..."
    aws lambda list-functions \
        --query 'Functions[?contains(FunctionName, `EC2Scheduler`)].FunctionName' \
        --output text | xargs -r -I {} aws lambda delete-function --function-name {} || true
    
    aws iam list-roles \
        --query 'Roles[?contains(RoleName, `lambda-ec2-scheduler`)].RoleName' \
        --output text | while read -r role; do
        [ -n "$role" ] && {
            aws iam list-attached-role-policies --role-name "$role" \
                --query 'AttachedPolicies[].PolicyArn' --output text | \
                xargs -r -I {} aws iam detach-role-policy --role-name "$role" --policy-arn {} || true
            aws iam delete-role --role-name "$role" || true
        }
    done || true
    
    log_info "Limpeza forçada concluída! ✅"
}

main() {
    case "$COMMAND" in
        "deploy")
            [[ "$ENVIRONMENT" =~ ^(dev|stg|prod)$ ]] || { log_error "Ambiente inválido: dev|stg|prod"; exit 1; }
            log_info "Deploy lab - Ambiente: ${ENVIRONMENT}"
            check_prerequisites
            deploy_backend
            deploy_network
            deploy_main
            log_info "Deploy finalizado! 🚀"
            ;;
        "destroy")
            [[ "$ENVIRONMENT" =~ ^(dev|stg|prod)$ ]] || { log_error "Ambiente inválido: dev|stg|prod"; exit 1; }
            destroy_lab
            ;;
        "ec2-only")
            [[ "$ENVIRONMENT" =~ ^(dev|stg|prod)$ ]] || { log_error "Ambiente inválido: dev|stg|prod"; exit 1; }
            check_prerequisites
            deploy_ec2_only
            log_info "EC2 deploy finalizado! 🚀"
            ;;
        "cleanup")
            cleanup_force
            ;;
        "help"|*)
            show_help
            ;;
    esac
}

main