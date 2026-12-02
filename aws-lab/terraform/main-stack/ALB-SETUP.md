# 🌐 Application Load Balancer + Route53 Setup

## 📋 Visão Geral

Esta configuração adiciona um Application Load Balancer (ALB) com certificado SSL e integração com Route53 para expor as aplicações através de domínios personalizados.

## 🎯 Domínios Configurados

- **grafana.lab.example.com** → Grafana (porta 30300)
- **prometheus.lab.example.com** → Prometheus (porta 30900)
- **graylog.lab.example.com** → Graylog (porta 32000)
- **app.lab.example.com** → Formulário DevOps (porta 30090)

## 🏗️ Arquitetura

```
Internet
    ↓
Route53 (lab.example.com)
    ↓
ALB (HTTPS/SSL)
    ↓
Target Groups
    ↓
K8s NodePorts (Master + Workers)
```

## 📦 Recursos Criados

1. **Application Load Balancer**
   - Listener HTTP (porta 80) → Redirect para HTTPS
   - Listener HTTPS (porta 443) → SSL/TLS
   - 4 Target Groups (grafana, prometheus, graylog, lab-app)

2. **Security Groups**
   - ALB SG: Permite tráfego HTTP/HTTPS da internet
   - EC2 SG: Atualizado para permitir tráfego do ALB

3. **SSL Certificate (ACM)**
   - Wildcard: *.lab.example.com
   - Validação via DNS (Route53)

4. **Route53 Records**
   - grafana.lab.example.com (A record → ALB)
   - prometheus.lab.example.com (A record → ALB)
   - graylog.lab.example.com (A record → ALB)
   - app.lab.example.com (A record → ALB)

## 🚀 Deploy

### Pré-requisitos

1. Domínio `lab.example.com` já registrado no Route53
2. Instâncias EC2 rodando com aplicações nas portas NodePort
3. Terraform configurado com backend S3

### Passo a Passo

```bash
# 1. Navegar para o diretório
cd terraform/main-stack

# 2. Inicializar Terraform (se necessário)
terraform init -backend-config=backend.tfvars

# 3. Planejar mudanças
terraform plan -var-file=environments/prod.tfvars

# 4. Aplicar mudanças
terraform apply -var-file=environments/prod.tfvars
```

### Validação do Certificado SSL

O certificado SSL será validado automaticamente via DNS. O processo pode levar de 5 a 30 minutos.

Para verificar o status:
```bash
aws acm describe-certificate --certificate-arn <ARN> --query 'Certificate.Status'
```

## 🔍 Verificação

### 1. Verificar ALB
```bash
# Obter DNS do ALB
terraform output load_balancer

# Testar ALB diretamente
curl -I http://<ALB-DNS>
```

### 2. Verificar Target Groups
```bash
# Via AWS CLI
aws elbv2 describe-target-health --target-group-arn <TG-ARN>

# Via Terraform
terraform state show aws_lb_target_group.grafana
terraform state show aws_lb_target_group.prometheus
terraform state show aws_lb_target_group.graylog
terraform state show aws_lb_target_group.lab_app
```

### 3. Verificar DNS
```bash
# Verificar propagação DNS
dig grafana.lab.example.com
dig prometheus.lab.example.com
dig graylog.lab.example.com
dig app.lab.example.com

# Testar acesso HTTPS
curl -I https://grafana.lab.example.com
curl -I https://prometheus.lab.example.com
curl -I https://graylog.lab.example.com
curl -I https://app.lab.example.com
```

> Nota: Health checks e testes diretos em NodePorts (30300/30900/32000/30090) só funcionam a partir dos próprios nós (ou de dentro da VPC). Para testar internamente, conecte via SSH e use `curl http://127.0.0.1:<nodeport>`.

## 🔧 Troubleshooting

### Certificado SSL não valida

```bash
# Verificar records de validação no Route53
aws route53 list-resource-record-sets --hosted-zone-id <ZONE-ID> | grep _acm

# Forçar recriação do certificado
terraform taint aws_acm_certificate.main
terraform apply -var-file=environments/prod.tfvars
```

### Target Groups Unhealthy

```bash
# Verificar health checks
aws elbv2 describe-target-health --target-group-arn <TG-ARN>

# Verificar se as portas NodePort estão acessíveis
ansible all -m shell -a "netstat -tlnp | grep -E '(30090|30300|30900|32000)'" -b

# Verificar security groups
aws ec2 describe-security-groups --group-ids <SG-ID>
```

### DNS não resolve

```bash
# Verificar zona Route53
aws route53 list-hosted-zones

# Verificar records
aws route53 list-resource-record-sets --hosted-zone-id <ZONE-ID>

# Limpar cache DNS local
sudo systemd-resolve --flush-caches
```

## 💰 Custos Estimados (us-east-1)

- **ALB**: ~$16/mês (base) + $0.008/LCU-hora
- **Route53**: $0.50/zona hospedada + $0.40/milhão de queries
- **ACM Certificate**: Gratuito
- **Data Transfer**: $0.09/GB (saída)

**Estimativa mensal**: ~$20-30/mês (uso moderado)

## 🧹 Limpeza

Para remover todos os recursos:

```bash
# Remover apenas ALB e Route53
terraform destroy -target=aws_lb.main \
                  -target=aws_route53_record.grafana \
                  -target=aws_route53_record.prometheus \
                  -target=aws_route53_record.graylog \
                  -target=aws_route53_record.lab_app \
                  -var-file=environments/prod.tfvars

# Remover tudo
terraform destroy -var-file=environments/prod.tfvars
```

### Dica: Remoção guiada (sem custos)
- Prefira o script `aws-lab/scripts/destroy.sh <env>` para destruir `main` → `network` → `backend` em ordem.
- Verifique sobras: EC2, ALB, ENIs, EIPs, Security Groups e SQS (`aws elbv2 describe-load-balancers`, `aws ec2 describe-instances`, `aws ec2 describe-network-interfaces`).
- O certificado ACM é gratuito; a zona Route53 (domínio) tem custo mensal e não é destruída pelo lab.

## 📝 Notas

- O ALB distribui tráfego entre master + workers
- Health checks configurados para cada aplicação
- Redirect automático HTTP → HTTPS
- SSL/TLS 1.2+ obrigatório
- Logs do ALB podem ser habilitados no S3 (opcional)

## 🔐 Segurança

- Certificado SSL gerenciado pela AWS (ACM)
- Security Groups restritivos
- HTTPS obrigatório (redirect HTTP)
- Health checks ativos
- Target Groups isolados por aplicação
