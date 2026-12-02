# 🚀 Guia Rápido: Load Balancer + Domínios Personalizados

## 📦 Pré-requisitos

- AWS CLI configurado e credenciais válidas (`aws configure`).
- Terraform >= 1.0 instalado.
- Backend remoto e Network stack aplicados. Faça um dos:
  - Executar o fluxo completo: `cd aws-lab/scripts && bash deploy.sh <env>` (provisiona backend + network + main).
  - Ou aplicar manualmente: `aws-lab/terraform/remote-backend-stack` e `aws-lab/terraform/network-stack` antes do `main-stack`.

## ✅ O que foi criado

```
┌─────────────────────────────────────────────────────────────┐
│                    Internet (HTTPS)                         │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                   Route53 (lab.example.com)                     │
│  • grafana.lab.example.com    → ALB                             │
│  • prometheus.lab.example.com → ALB                             |
│  • graylog.lab.example.com    → ALB                             │
│  • app.lab.example.com        → ALB                             │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│          Application Load Balancer (ALB)                    │
│  • Listener HTTP:80  → Redirect HTTPS:443                   │
│  • Listener HTTPS:443 → SSL Certificate (*.lab.example.com)     │
│  • Host-based routing por subdomínio                        │
└───────────────────────┬───────────────┬─────────────────────┘
                        │               │
        ┌───────────────┼───────────────┼───────────────┐
        ▼               ▼               ▼               ▼
┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐
│ Target Group│  │ Target Group│  │ Target Group│  │ Target Group│
│   Grafana   │  │ Prometheus  │  │   Graylog   │  │   Lab App   │
│  Port 30300 │  │  Port 30900 │  │  Port 32000 │  │  Port 30090 │
└─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘
                       ▼
┌─────────────────────────────────────────────────────────────┐
│              K8s Cluster (1 master + 2 workers)             │
│  • NodePorts internos nos nós (acesso via ALB):             │
│    - Grafana: 30300  | Prometheus: 30900                    │
│    - Graylog: 32000 | Formulário DevOps: 30090              │
└─────────────────────────────────────────────────────────────┘
```

## 🎯 URLs de Acesso

| Aplicação   | URL/Porta                              |
|-------------|----------------------------------------|
| Grafana     | https://grafana.lab.example.com (via ALB) |
| Prometheus  | https://prometheus.lab.example.com (via ALB) |
| Graylog     | https://graylog.lab.example.com (via ALB) |
| Formulário  | https://app.lab.example.com (via ALB) |

## 📋 Comandos para Deploy

```bash
# 1. Navegar para o diretório
cd aws-lab/terraform/main-stack

# 2. Selecionar workspace (prod)
terraform workspace select prod || terraform workspace new prod

# 3. Aplicar configuração (prod)
terraform apply -var-file=environments/prod.tfvars

# 4. Aguardar validação do certificado SSL (5-30 min)
# O Terraform aguardará automaticamente

# 5. Verificar outputs
terraform output application_urls
terraform output load_balancer
```

## ✅ Checklist de Validação

```bash
# 1. Verificar se o ALB foi criado
aws elbv2 describe-load-balancers --names devops-lab-prod-alb

# 2. Verificar Target Groups
aws elbv2 describe-target-groups | grep devops-lab-prod

# 3. Verificar health dos targets
aws elbv2 describe-target-health --target-group-arn <ARN>

# 4. Verificar certificado SSL
aws acm list-certificates --query 'CertificateSummaryList[?DomainName==`*.lab.example.com`]'

# 5. Testar DNS
dig grafana.lab.example.com +short
dig prometheus.lab.example.com +short
dig graylog.lab.example.com +short
dig app.lab.example.com +short

# 6. Testar HTTPS
curl -I https://grafana.lab.example.com
curl -I https://prometheus.lab.example.com
curl -I https://graylog.lab.example.com
curl -I https://app.lab.example.com

# (Opcional) Teste interno de NodePorts a partir do nó
# ssh ubuntu@<IP-do-master>
# curl -I http://127.0.0.1:30300
```

## 🔧 Arquivos Modificados/Criados

```
terraform/main-stack/
├── load_balancer.tf          # ✨ NOVO - Configuração ALB + Route53
├── security_group.tf         # 🔄 MODIFICADO - Regras para ALB
├── outputs.tf                # 🔄 MODIFICADO - Outputs do ALB
└── ALB-SETUP.md             # ✨ NOVO - Documentação detalhada
```

## 🎨 Recursos AWS Criados

1. **Application Load Balancer** (1x)
2. **Target Groups** (4x)
   - grafana, prometheus, graylog, lab-app
3. **Target Group Attachments** (instâncias × target groups)
4. **Security Group** (1x)
   - ALB Security Group
5. **ACM Certificate** (1x)
   - Wildcard: *.lab.example.com
6. **Route53 Records** (subdomínios + validação)
7. **ALB Listeners** (2x)
   - HTTP:80 (redirect)
   - HTTPS:443
8. **Listener Rules** (host-based)
   - grafana.lab.example.com, prometheus.lab.example.com, graylog.lab.example.com, app.lab.example.com

## 💡 Como Funciona

### 1. Roteamento por Host Header

Request: https://grafana.lab.example.com
  ↓
ALB verifica Host header
  ↓
Listener Rule (priority 100) → Target Group grafana
  ↓
Distribui para instâncias na porta 30300

### 2. Health Checks

Cada Target Group tem health check específico:

- **Grafana**: `GET /api/health → 200 OK`
- **Prometheus**: `GET /-/healthy → 200 OK`

### 3. SSL/TLS

- Certificado wildcard gerenciado pela AWS (ACM)
- Validação automática via DNS (Route53)
- TLS 1.2+ obrigatório
- Redirect automático HTTP → HTTPS

## 🚨 Troubleshooting Rápido

### Problema: Certificado não valida

```bash
# Verificar status
aws acm describe-certificate --certificate-arn <ARN>

# Verificar records DNS de validação
aws route53 list-resource-record-sets --hosted-zone-id <ZONE-ID> | grep _acm
```

### Problema: Target Unhealthy

```bash
# Verificar health
aws elbv2 describe-target-health --target-group-arn <ARN>

# Testar porta diretamente
curl http://<INSTANCE-IP>:30090
curl http://<INSTANCE-IP>:30300
curl http://<INSTANCE-IP>:30900
curl http://<INSTANCE-IP>:32000

# Verificar pods
ansible master -m shell -a "kubectl get pods -A" -b --become-user=ubuntu
```

### Problema: DNS não resolve

```bash
# Verificar propagação
dig grafana.lab.example.com @8.8.8.8
dig prometheus.lab.example.com @8.8.8.8

# Limpar cache
sudo systemd-resolve --flush-caches
```

## 📊 Monitoramento

```bash
# Métricas do ALB (CloudWatch)
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name TargetResponseTime \
  --dimensions Name=LoadBalancer,Value=<ALB-ARN> \
  --start-time 2025-01-01T00:00:00Z \
  --end-time 2025-01-01T23:59:59Z \
  --period 3600 \
  --statistics Average

# Logs de acesso (opcional - habilitar no ALB)
# S3 bucket: s3://alb-logs-<account-id>/
```

## 🎯 Próximos Passos

1. ✅ Testar acesso via HTTPS
2. ✅ Configurar alarmes CloudWatch
3. ✅ Habilitar logs de acesso do ALB
4. ✅ Configurar WAF (opcional)
5. ✅ Adicionar mais subdomínios conforme necessário

## 📞 Suporte

Para mais detalhes, consulte:
- `ALB-SETUP.md` - Documentação completa
- `README.md` - Documentação geral do lab
- AWS Documentation: https://docs.aws.amazon.com/elasticloadbalancing/
