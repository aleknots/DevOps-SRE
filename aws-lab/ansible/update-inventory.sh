#!/bin/bash
# Script para atualizar inventory com IPs das instâncias EC2

set -euo pipefail

# Cores
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }

# Diretório do Terraform
TERRAFORM_DIR="../terraform/main-stack"
INVENTORY_FILE="./deploy/env/aws/hosts"

log_step "Obtendo IPs das instâncias EC2..."

cd "$TERRAFORM_DIR"

# Sempre usar AWS CLI para obter IPs atuais
log_step "Consultando IPs atuais via AWS CLI..."

# Buscar instância Master
MASTER_IP=$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=*k8s-master*" "Name=instance-state-name,Values=running" \
    --query 'Reservations[0].Instances[0].PublicIpAddress' --output text 2>/dev/null)

# Buscar IPs dos workers ordenados por nome
WORKER_IPS_RAW=$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=*k8s-worker*" "Name=instance-state-name,Values=running" \
    --query 'Reservations[*].Instances[*].[Tags[?Key==`Name`].Value|[0],PublicIpAddress]' \
    --output text | sort | awk '{print $2}')

# Converter para array
if [[ -n "$WORKER_IPS_RAW" ]]; then
    WORKER_IPS=()
    while IFS= read -r ip; do
        [[ -n "$ip" && "$ip" != "None" ]] && WORKER_IPS+=("$ip")
    done <<< "$WORKER_IPS_RAW"
else
    WORKER_IPS=()
fi

if [[ -z "$MASTER_IP" || "$MASTER_IP" == "null" ]]; then
    echo "Erro: Não foi possível obter IP do K8s Master"
    echo "Verifique se as instâncias estão rodando e têm IPs públicos"
    exit 1
fi

cd - > /dev/null

log_step "Atualizando inventory..."

# Criar novo inventory usando apenas aliases (SSH resolve IPs via ssh.config)
{
  printf "[master]\n"
  printf "k8s-master\n\n"
  printf "[workers]\n"
  if [[ ${#WORKER_IPS[@]} -gt 0 ]]; then
    for i in "${!WORKER_IPS[@]}"; do
      printf "k8s-%d\n" "$((i+1))"
    done
  fi
  printf "\n[all:children]\nmaster\nworkers\n"
} > "$INVENTORY_FILE"

log_step "Atualizando SSH config..."

# Criar SSH config
SSH_CONFIG_FILE="./ssh.config"

{
  printf "Host k8s-master\n"
  printf "    HostName %s\n" "$MASTER_IP"
  printf "    User ubuntu\n"
  printf "    IdentityFile ~/.ssh/ssh_keys/courses/devops2025.pem\n"
  printf "    StrictHostKeyChecking no\n"
  printf "    UserKnownHostsFile /dev/null\n\n"
} > "$SSH_CONFIG_FILE"

# Adicionar workers ao SSH config
if [[ ${#WORKER_IPS[@]} -gt 0 ]]; then
    for i in "${!WORKER_IPS[@]}"; do
        {
          printf "Host k8s-%d\n" "$((i+1))"
          printf "    HostName %s\n" "${WORKER_IPS[i]}"
          printf "    User ubuntu\n"
          printf "    IdentityFile ~/.ssh/ssh_keys/courses/devops2025.pem\n"
          printf "    StrictHostKeyChecking no\n"
          printf "    UserKnownHostsFile /dev/null\n\n"
        } >> "$SSH_CONFIG_FILE"
    done
fi

# Adicionar configurações globais
{
  printf "Host *\n"
  printf "    TCPKeepAlive yes\n"
  printf "    ControlMaster auto\n"
  printf "    ControlPersist 180s\n"
  printf "    ServerAliveInterval 180\n"
} >> "$SSH_CONFIG_FILE"

log_info "Inventory e SSH config atualizados com sucesso!"
log_info "K8s Master: $MASTER_IP"
log_info "Workers encontrados: ${#WORKER_IPS[@]}"

echo
log_info "Inventory:"
cat "$INVENTORY_FILE"

echo
log_info "SSH Config:"
cat "$SSH_CONFIG_FILE"

echo
log_info "Comandos SSH disponíveis:"
echo "ssh k8s-master"
for i in "${!WORKER_IPS[@]}"; do
    echo "ssh k8s-$((i+1))"
done
