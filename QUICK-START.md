# 🚀 Quick Start - DevOps/SRE Labs

## ⚡ Setup Rápido (5 minutos)

### 🌩️ AWS Lab

#### **Opção 1: Script Automático (Recomendado)**
```bash
# Deploy completo com script unificado
cd aws-lab/scripts
./lab.sh deploy dev

# Configurar cluster
cd ../ansible
bash update-inventory.sh
ansible-playbook site.yml
ansible-playbook deploy/roles/platform/deploy.yml

# Acessar serviços
echo "Form App: https://app.lab.example.com"
echo "Grafana: https://grafana.lab.example.com (admin/admin123)"
echo "Prometheus: https://prometheus.lab.example.com"
```

#### **Opção 2: Scripts Individuais (Compatibilidade)**
```bash
# Deploy com scripts separados
cd aws-lab/scripts
bash deploy.sh dev

# Resto igual à opção 1...
```

#### **Opção 3: Terraform Manual (Avançado)**
```bash
# 1. Backend Stack
cd aws-lab/terraform/remote-backend-stack
terraform init
terraform apply -auto-approve

# 2. Network Stack
cd ../network-stack
BUCKET=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name)
terraform init -backend-config="bucket=${BUCKET}" \
               -backend-config="key=network/terraform.tfstate" \
               -backend-config="region=us-east-1"
terraform apply -auto-approve

# 3. Main Stack
cd ../main-stack
terraform init -backend-config=backend.tfvars
terraform workspace select dev || terraform workspace new dev
terraform apply -var-file="environments/dev.tfvars" \
               -var "remote_state_bucket=${BUCKET}" \
               -var "remote_state_key=network/terraform.tfstate" \
               -var "remote_state_region=us-east-1" \
               -auto-approve

# 4. Configurar cluster (igual às outras opções)
cd ../../ansible
bash update-inventory.sh
ansible-playbook site.yml
ansible-playbook deploy/roles/platform/deploy.yml
```

Notas de SSH (chave .pem):
- Por padrão o Ansible usa `~/.ssh/ssh_keys/courses/devops2025.pem`.
- Se sua chave estiver em outro caminho, você pode:
  - Editar `aws-lab/ansible/ansible.cfg` (private_key_file), ou
  - Editar `aws-lab/ansible/ssh.config` (IdentityFile), ou
  - Usar a CLI: `ansible-playbook site.yml -i deploy/env/aws --private-key ~/.ssh/minha-chave.pem`

> Nota: O Vagrant Lab foi removido. Utilize apenas o fluxo do AWS Lab acima.

## 📊 Verificação

### Status do Cluster
```bash
# AWS
ansible master -m shell -a "kubectl get nodes -o wide" -b --become-user=ubuntu

# (Vagrant removido)
```

### Pods e Nodes (mapeamento rápido)
```bash
# Todos os pods com o node
ansible master -m shell -a "kubectl get pods -A -o wide" -b --become-user=ubuntu

# Apenas lab-app
ansible master -m shell -a "kubectl get pods -n lab-app -o wide" -b --become-user=ubuntu

# Detalhes de um pod
ansible master -m shell -a "kubectl describe pod <pod> -n lab-app | grep -E 'Node:|IP:|Image:'" -b --become-user=ubuntu

# Por node específico
ansible master -m shell -a "kubectl get pods -A --field-selector spec.nodeName=<node-name> -o wide" -b --become-user=ubuntu
```

### Monitoramento Ativo
```bash
# Verificar targets Prometheus
curl http://IP:30900/api/v1/targets | jq '.data.activeTargets[].health'

# Verificar métricas nginx
curl http://IP:30090/stub_status

# ServiceMonitors
kubectl get servicemonitors -n monitoring
```

### Aplicação Funcionando
```bash
# Testar form app
curl -X POST http://IP:30090/api/submit \
  -F "nome=Test" \
  -F "sobrenome=User" \
  -F "email=test@example.com"

# Verificar submissões
curl http://IP:30090/api/submissions
```

### Banco de Dados (PostgreSQL)
```bash
# Dentro do cluster
ansible master -m shell -a \
  "kubectl -n lab-app exec -it deploy/postgres -- bash -lc 'export PGPASSWORD=\$POSTGRES_PASSWORD; psql -U formuser -d formdb -c \"\\dt\"'" \
  -b --become-user=ubuntu

# Port-forward para acessar localmente (5432)
ansible master -m shell -a "kubectl -n lab-app port-forward svc/postgres 5432:5432" -b --become-user=ubuntu &
sleep 2 && PGPASSWORD=labpass psql -h 127.0.0.1 -U formuser -d formdb -c "SELECT version();"
```

#### Do node (EC2)
```bash
# Exec no container (interativo)
kubectl -n lab-app exec -it deploy/postgres -- sh -lc 'PGPASSWORD="$POSTGRES_PASSWORD" psql -U formuser -d formdb'

# Port-forward + psql local
kubectl -n lab-app port-forward svc/postgres 5432:5432 &
PGPASSWORD="$(kubectl -n lab-app get secret postgres-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)" \
  psql -h 127.0.0.1 -U formuser -d formdb -c "SELECT NOW();"

# Conectar ao IP do Pod (mesmo node)
POD_IP=$(kubectl -n lab-app get pod -l app.kubernetes.io/name=postgres -o jsonpath='{.items[0].status.podIP}')
PGPASSWORD="$(kubectl -n lab-app get secret postgres-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)" \
  psql -h "$POD_IP" -U formuser -d formdb -c "\\dt"
```

### Troubleshooting Postgres
```bash
# Secret e credenciais
kubectl -n lab-app get secret postgres-secret -o yaml | grep -E 'name:|POSTGRES_PASSWORD'

# Service/Endpoints
kubectl -n lab-app get svc postgres -o wide
kubectl -n lab-app get endpoints postgres -o yaml

# Pod e logs
kubectl -n lab-app get pod -l app.kubernetes.io/name=postgres -o wide
kubectl -n lab-app logs deploy/postgres --tail=200
kubectl -n lab-app get pvc postgres-data

# Teste com port-forward
kubectl -n lab-app port-forward svc/postgres 5432:5432 &
PGPASSWORD=labpass psql -h 127.0.0.1 -U formuser -d formdb -c "SELECT 1;"
```

### DNS interno (CoreDNS)
```bash
# CoreDNS pods e logs
kubectl -n kube-system get pods -l k8s-app=kube-dns -o wide
kubectl -n kube-system logs deploy/coredns --tail=200

# Service kube-dns
kubectl -n kube-system get svc kube-dns -o wide

# Teste dentro do cluster
kubectl -n lab-app run dnsutils --rm -it --image=busybox:1.36 --restart=Never -- \
  sh -lc 'nslookup postgres.lab-app.svc.cluster.local || cat /etc/resolv.conf'

# Reiniciar CoreDNS, se necessário
kubectl -n kube-system rollout restart deploy/coredns && \
kubectl -n kube-system rollout status deploy/coredns
```

#### Via Ansible (no master)
```bash
ansible master -m shell -a "kubectl -n kube-system get pods -l k8s-app=kube-dns -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n kube-system logs deploy/coredns --tail=200" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n kube-system get svc kube-dns -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n lab-app run dnsutils --rm --image=busybox:1.36 --restart=Never -- sh -lc 'nslookup postgres.lab-app.svc.cluster.local || cat /etc/resolv.conf'" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n kube-system rollout restart deploy/coredns && kubectl -n kube-system rollout status deploy/coredns" -b --become-user=ubuntu
```

## 🧹 Limpeza

### AWS Lab - Opções de Destruição

#### **Opção 1: Script Unificado (Recomendado)**
```bash
cd aws-lab/scripts
./lab.sh destroy dev
```

#### **Opção 2: Script Individual (Compatibilidade)**
```bash
cd aws-lab/scripts
echo 'DESTROY' | bash destroy.sh dev
```

#### **Opção 3: Limpeza Forçada (Emergência)**
```bash
# Use quando Terraform falhar completamente
cd aws-lab/scripts
./lab.sh cleanup
```

#### **Opção 4: Terraform Manual (Avançado)**
```bash
# 1. Limpar locks DynamoDB
aws dynamodb scan --table-name devops-aws-remote-backend-locks --query 'Items[].LockID.S' --output text | \
xargs -r -I {} aws dynamodb delete-item --table-name devops-aws-remote-backend-locks --key '{"LockID":{"S":"{}"}}'  

# 2. Main stack (instâncias, ALB, Lambda)
cd aws-lab/terraform/main-stack
rm -rf .terraform .terraform.lock.hcl
terraform init -backend-config=backend.tfvars
terraform workspace select dev
BUCKET=$(cd ../remote-backend-stack && terraform output -raw s3_bucket_name)
terraform destroy -var-file="environments/dev.tfvars" \
                 -var "remote_state_bucket=${BUCKET}" \
                 -var "remote_state_key=network/terraform.tfstate" \
                 -var "remote_state_region=us-east-1" \
                 -auto-approve

# 3. Network stack (VPC, subnets, security groups)
cd ../network-stack
rm -rf .terraform .terraform.lock.hcl
terraform init -backend-config="bucket=${BUCKET}" \
               -backend-config="key=network/terraform.tfstate" \
               -backend-config="region=us-east-1"
terraform destroy -auto-approve

# 4. Backend stack (S3, DynamoDB)
cd ../remote-backend-stack
rm -rf .terraform .terraform.lock.hcl
terraform init -upgrade
terraform destroy -auto-approve
```

#### **Verificar Limpeza Completa**
```bash
# Verificar se não restaram recursos
aws ec2 describe-instances --filters Name=tag:Project,Values=devops-aws Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output text
aws ec2 describe-vpcs --filters Name=tag:Project,Values=devops-aws --query 'Vpcs[].VpcId' --output text
```

## 🔧 Troubleshooting

### Erro: "Plugin did not respond" (Terraform)
```bash
# Solução obrigatória
cd aws-lab/terraform/main-stack
rm -rf .terraform .terraform.lock.hcl
rm -rf ~/.terraform.d/plugin-cache/* 2>/dev/null || true
terraform init -upgrade

# Verificar credenciais
aws sts get-caller-identity

# Testar conectividade
aws ec2 describe-regions --region us-east-1
```

### Erro: "EntityAlreadyExists" (IAM)
```bash
# Limpar recursos IAM conflitantes
ENV="prod"  # ou dev/stg
aws iam delete-role --role-name "lambda-ec2-scheduler-role-${ENV}" 2>/dev/null || true
aws iam delete-policy --policy-arn "arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):policy/lambda-ec2-scheduler-policy-${ENV}" 2>/dev/null || true

# Depois executar deploy novamente
bash deploy.sh ${ENV}
```

### Erro: "Checksum S3/DynamoDB inconsistente"
```bash
# Remover item corrompido do DynamoDB
aws dynamodb delete-item --table-name devops-aws-remote-backend-locks --key '{"LockID":{"S":"sre-devops-tf/network/terraform.tfstate"}}'

# Ou limpar toda a tabela de locks
aws dynamodb scan --table-name devops-aws-remote-backend-locks --query 'Items[].LockID.S' --output text | \
xargs -I {} aws dynamodb delete-item --table-name devops-aws-remote-backend-locks --key '{"LockID":{"S":"{}"}}'

# Depois tentar deploy novamente
bash deploy.sh prod
```

### Destroy Falha
```bash
# Opção 1: Limpar cache e tentar novamente
cd aws-lab/terraform/main-stack
rm -rf .terraform .terraform.lock.hcl
terraform init -backend-config=backend.tfvars
terraform destroy -var-file="environments/prod.tfvars" -auto-approve

# Opção 2: Forçar destruição via AWS CLI
cd ../../scripts
echo 'FORCE' | bash force-destroy.sh prod
```

### Pods não iniciam
```bash
kubectl get pods -A
kubectl describe pod POD_NAME -n NAMESPACE
kubectl logs POD_NAME -n NAMESPACE
```

### Monitoramento não funciona
```bash
# Verificar Prometheus
kubectl get pods -n monitoring | grep prometheus
kubectl logs -n monitoring prometheus-monitoring-kube-prometheus-prometheus-0

# Verificar ServiceMonitor
kubectl get servicemonitors -n monitoring -o yaml
```

### Aplicação não responde
```bash
# Verificar nginx
kubectl get pods -n lab-app
kubectl logs -n lab-app deployment/lab-app

# Verificar backend
kubectl logs -n lab-app deployment/lab-app-backend
```

Nota: Ansible vs kubectl
- Prefira Ansible quando estiver na sua máquina e quiser executar no master via SSH (sem kubeconfig local).
- Prefira kubectl direto (após SSH no master) para comandos interativos (-it), exec/port-forward e depuração rápida.
