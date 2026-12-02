# 🔧 Terraform Manual - Guia Completo

## 📋 Visão Geral

Guia para executar Terraform manualmente, sem scripts automatizados. Útil para:
- **Aprendizado**: Entender cada passo do processo
- **Debug**: Troubleshooting de problemas específicos
- **Customização**: Modificar parâmetros específicos
- **Controle**: Execução passo a passo

---

## 🚀 Deploy Manual

### **1. Pré-requisitos**
```bash
# Verificar ferramentas
terraform --version  # >= 1.0
aws --version        # >= 2.0
aws sts get-caller-identity  # Verificar credenciais

# Navegar para o diretório
cd aws-lab/terraform
```

### **2. Backend Stack (S3 + DynamoDB)**
```bash
cd remote-backend-stack

# Inicializar Terraform
terraform init

# Planejar mudanças
terraform plan

# Aplicar (criar S3 e DynamoDB)
terraform apply -auto-approve

# Obter outputs
BUCKET_NAME=$(terraform output -raw s3_bucket_name)
DDB_TABLE=$(terraform output -raw dynamodb_table_name)
echo "Bucket: $BUCKET_NAME"
echo "DynamoDB: $DDB_TABLE"
```

### **3. Network Stack (VPC + Subnets)**
```bash
cd ../network-stack

# Configurar backend remoto
terraform init \
  -backend-config="bucket=${BUCKET_NAME}" \
  -backend-config="key=network/terraform.tfstate" \
  -backend-config="region=us-east-1"

# Planejar e aplicar
terraform plan
terraform apply -auto-approve

# Verificar outputs
terraform output
```

### **4. Main Stack (EC2 + ALB + Lambda)**
```bash
cd ../main-stack

# Criar arquivo de configuração do backend
cat > backend.tfvars << EOF
bucket         = "${BUCKET_NAME}"
key            = "main-stack/terraform.tfstate"
region         = "us-east-1"
encrypt        = true
dynamodb_table = "${DDB_TABLE}"
EOF

# Inicializar com backend
terraform init -backend-config=backend.tfvars

# Criar/selecionar workspace
terraform workspace new dev 2>/dev/null || terraform workspace select dev

# Planejar com variáveis
terraform plan \
  -var-file="environments/dev.tfvars" \
  -var "remote_state_bucket=${BUCKET_NAME}" \
  -var "remote_state_key=network/terraform.tfstate" \
  -var "remote_state_region=us-east-1"

# Aplicar
terraform apply \
  -var-file="environments/dev.tfvars" \
  -var "remote_state_bucket=${BUCKET_NAME}" \
  -var "remote_state_key=network/terraform.tfstate" \
  -var "remote_state_region=us-east-1" \
  -auto-approve

# Verificar instâncias criadas
terraform output
aws ec2 describe-instances \
  --filters "Name=tag:Project,Values=devops-aws" "Name=instance-state-name,Values=running" \
  --query "Reservations[*].Instances[*].[Tags[?Key=='Name'].Value|[0],InstanceId,PublicIpAddress]" \
  --output table
```

---

## 🗑️ Destroy Manual

### **1. Limpar Locks (Importante)**
```bash
# Limpar locks corrompidos do DynamoDB
aws dynamodb scan \
  --table-name devops-aws-remote-backend-locks \
  --query 'Items[].LockID.S' \
  --output text | \
xargs -r -I {} aws dynamodb delete-item \
  --table-name devops-aws-remote-backend-locks \
  --key '{"LockID":{"S":"{}"}}'
```

### **2. Main Stack (Primeiro)**
```bash
cd aws-lab/terraform/main-stack

# Limpar cache se necessário
rm -rf .terraform .terraform.lock.hcl

# Reinicializar
terraform init -backend-config=backend.tfvars

# Selecionar workspace
terraform workspace select dev

# Obter bucket name
BUCKET_NAME=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name)

# Planejar destruição
terraform plan -destroy \
  -var-file="environments/dev.tfvars" \
  -var "remote_state_bucket=${BUCKET_NAME}" \
  -var "remote_state_key=network/terraform.tfstate" \
  -var "remote_state_region=us-east-1"

# Destruir
terraform destroy \
  -var-file="environments/dev.tfvars" \
  -var "remote_state_bucket=${BUCKET_NAME}" \
  -var "remote_state_key=network/terraform.tfstate" \
  -var "remote_state_region=us-east-1" \
  -auto-approve
```

### **3. Network Stack (Segundo)**
```bash
cd ../network-stack

# Limpar cache
rm -rf .terraform .terraform.lock.hcl

# Reinicializar com backend
terraform init \
  -backend-config="bucket=${BUCKET_NAME}" \
  -backend-config="key=network/terraform.tfstate" \
  -backend-config="region=us-east-1"

# Destruir
terraform plan -destroy
terraform destroy -auto-approve
```

### **4. Backend Stack (Último)**
```bash
cd ../remote-backend-stack

# Limpar cache
rm -rf .terraform .terraform.lock.hcl

# Reinicializar (local state)
terraform init -upgrade

# Destruir
terraform plan -destroy
terraform destroy -auto-approve
```

---

## 🔧 Comandos Úteis

### **Verificar State**
```bash
# Listar recursos no state
terraform state list

# Mostrar recurso específico
terraform state show aws_instance.master

# Refresh state
terraform refresh
```

### **Workspaces**
```bash
# Listar workspaces
terraform workspace list

# Criar workspace
terraform workspace new prod

# Selecionar workspace
terraform workspace select dev

# Deletar workspace
terraform workspace delete stg
```

### **Outputs**
```bash
# Mostrar todos os outputs
terraform output

# Output específico
terraform output vpc_id

# Output em formato JSON
terraform output -json
```

### **Troubleshooting**
```bash
# Logs detalhados
export TF_LOG=DEBUG
terraform apply

# Validar configuração
terraform validate

# Formatar código
terraform fmt -recursive

# Verificar providers
terraform providers
```

---

## 📊 Comparação: Manual vs Script

| Aspecto | Manual | Script |
|---------|--------|--------|
| **Controle** | Total | Limitado |
| **Velocidade** | Lento | Rápido |
| **Aprendizado** | Alto | Baixo |
| **Erro** | Mais provável | Menos provável |
| **Debug** | Fácil | Difícil |
| **Automação** | Não | Sim |

---

## 💡 Quando Usar Manual

### **✅ Use Manual quando:**
- Aprendendo Terraform
- Debugando problemas
- Customizando configurações
- Executando em ambientes específicos
- Testando mudanças pontuais

### **❌ Evite Manual quando:**
- Deploy de produção
- Automação CI/CD
- Equipes grandes
- Processos repetitivos
- Ambientes críticos

---

## 🎓 Exercícios Práticos

### **Exercício 1: Deploy Seletivo**
```bash
# Deploy apenas EC2
terraform apply -target=module.ec2_instances

# Deploy apenas ALB
terraform apply -target=aws_lb.main
```

### **Exercício 2: Modificar Variáveis**
```bash
# Override de variável
terraform apply -var="instance_type=t3.medium"

# Múltiplas variáveis
terraform apply \
  -var="instance_type=t3.medium" \
  -var="associate_public_ip=false"
```

### **Exercício 3: Import Recursos**
```bash
# Importar recurso existente
terraform import aws_instance.master i-1234567890abcdef0

# Verificar import
terraform plan
```

---

**💡 Lembre-se: O manual é ótimo para aprender, mas scripts são melhores para produção!**