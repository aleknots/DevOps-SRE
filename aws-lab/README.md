# 🚀 Lab DevOps/SRE (AWS)

## 📋 Visão Geral

Infraestrutura completa para estudos de DevOps/SRE utilizando AWS, Terraform e Ansible. O objetivo do lab é provisionar rapidamente um cluster K3s de **3 nós (1 master + 2 workers)**, aplicar práticas de automação e manter um stack de observabilidade completo (Prometheus + Grafana + Graylog) além de uma aplicação simples servida por Nginx.

---

## ⚡ Quick Start

### 1. Pré-requisitos
```bash
aws configure                     # Credenciais válidas
terraform --version   # >= 1.0
ansible --version     # >= 2.9
kubectl --version     # >= 1.20
\n+# SSH: chave .pem configurada
# Por padrão, o Ansible usa `~/.ssh/ssh_keys/courses/devops2025.pem`.
# Se a sua chave estiver em outro caminho:
#  - Edite `aws-lab/ansible/ansible.cfg` (private_key_file), ou
#  - Edite `aws-lab/ansible/ssh.config` (IdentityFile), ou
#  - Passe na CLI: `--private-key ~/.ssh/minha-chave.pem`
```

### 2. Provisionar infraestrutura (Terraform)
```bash
# Script direto
cd aws-lab/scripts && bash deploy.sh dev   # dev | stg | prod

# Ver URLs e DNS do ALB
cd ../terraform/main-stack && terraform output
```

### 3. Configurar inventário e validar acesso
```bash
cd ../ansible && bash update-inventory.sh
ansible all -m ping
```

### 4. Configurar o cluster K3s e workloads da plataforma
```bash
# Executar playbooks diretamente
ansible-playbook site.yml                 # Linux base + Docker + K3s + Monitoring + Formulário
# Ou granular:
ansible-playbook deploy/roles/monitoring/deploy.yml
ansible-playbook deploy/roles/platform/deploy.yml
```

### 5. Verificar
```bash
ansible master -m shell -a "kubectl get nodes -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl get pods -n monitoring" -b --become-user=ubuntu
ansible master -m shell -a "kubectl get pods -n lab-app" -b --become-user=ubuntu
ansible master -m shell -a "kubectl get pods -n logging" -b --become-user=ubuntu
ansible master -m shell -a "kubectl get svc -n lab-app" -b --become-user=ubuntu
```

#### Mapeamento Pods ↔ Nodes
```bash
# Todos os pods com o node (todas namespaces)
ansible master -m shell -a "kubectl get pods -A -o wide" -b --become-user=ubuntu

# Apenas a namespace do app
ansible master -m shell -a "kubectl get pods -n lab-app -o wide" -b --become-user=ubuntu

# Um pod específico (mostra o Node e mais detalhes)
ansible master -m shell -a "kubectl get pod <pod> -n lab-app -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl describe pod <pod> -n lab-app | grep -E 'Node:|IP:|Image:'" -b --become-user=ubuntu

# Filtrar pods hospedados em um node específico
ansible master -m shell -a "kubectl get pods -A --field-selector spec.nodeName=<node-name> -o wide" -b --become-user=ubuntu

# Colunas úteis (NS, POD, NODE, IP, STATUS)
ansible master -m shell -a "kubectl get pods -A -o custom-columns=NS:.metadata.namespace,POD:.metadata.name,NODE:.spec.nodeName,IP:.status.podIP,STATUS:.status.phase" -b --become-user=ubuntu
```

### 6. Destruir tudo
```bash
cd ../scripts && bash destroy.sh dev   # dev | stg | prod
```
```bash
# Limpar arquivos Terraform (se necessário)
find . -name ".terraform" -type d -exec rm -rf {} +
find . -name "terraform.tfstate*" -type d -exec rm -rf {} +
find . -name ".terraform.d" -type d -exec rm -rf {} +
find . -name ".terraform.lock.hcl" -delete
find . -name "ansible.log" -delete
```
---

## 🧹 Como destruir e evitar custos

### Passo a passo (recomendado)
```bash
cd aws-lab/scripts
# Escolha o ambiente: dev | stg | prod
bash destroy.sh dev
```

### Validação de limpeza (CLI)
```bash
aws ec2 describe-instances --filters Name=tag:Project,Values=devops-aws Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output text
aws ec2 describe-network-interfaces --filters Name=description,Values='ELB*' --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws acm list-certificates --query 'CertificateSummaryList[?ends_with(DomainName, `lab.example.com`)].DomainName' --output text
```

### Observações de custo
- ACM (certificados) é gratuito. Route53 Hosted Zone (domínio) tem custo mensal e é gerenciado fora do lab.
- Para custo zero absoluto, destrua também o backend remoto (S3/DynamoDB) usando o script acima (última etapa). Isso remove o state remoto.
- Não há EIPs dedicados no lab; destruir as instâncias remove volumes e NodePorts.

## 🗂️ Estrutura
```
aws-lab/
├── terraform/
│   ├── remote-backend-stack/   # S3 + DynamoDB
│   ├── network-stack/          # VPC, subnets, SGs
│   └── main-stack/             # EC2, ALB, Lambda Scheduler
├── ansible/
│   ├── deploy/roles/           # apps-linux, docker-tools, k3s-cluster, monitoring, platform
│   ├── files/platform/         # manifests (logging, form-app)
│   └── site.yml                # Playbook principal (K3s + monitoring + apps)
├── scripts/                    # Automação Terraform
│   ├── deploy.sh               # Provisiona backend + network + main stack
│   └── destroy.sh              # Apaga tudo (com confirmação)
└── README.md
```

---

## 🔧 Componentes Principais

- **Terraform**: três stacks (backend, network e main) organizadas para permitir state remoto e isolamento por workspace.
- **EC2 Cluster**: 1 nó master + 2 nós workers (instâncias variam por ambiente).
- **K3s**: instalado via Ansible (`deploy/roles/k3s-cluster`).
- **Monitoramento**: Prometheus + Grafana via Helm (role `deploy/roles/monitoring`).
- **Logging**: Graylog + MongoDB + OpenSearch aplicados via `deploy/roles/monitoring/deploy.yml`.
- **Aplicação Principal**: Formulário DevOps (namespace `lab-app`) com Nginx (frontend), FastAPI (backend) e PostgreSQL (persistência, ClusterIP).
- **Automação de desligamento**: Lambda/SQS para desligar instâncias no horário definido em `lambda_scheduler.tf`.

---

## 🔍 Troubleshooting Rápido

| Sintoma | Ação recomendada |
|---------|------------------|
| Terraform não inicializa | Verifique `aws configure` e permissões do bucket S3/DynamoDB. |
| Inventário desatualizado | Execute `aws-lab/ansible/update-inventory.sh` após cada `terraform apply`. |
| `ansible all -m ping` falha | Confirme chave SSH e Security Group liberando porta 22 do seu IP. |
| Nós K3s não aparecem como `Ready` | Rodar novamente `ansible-playbook deploy/roles/k3s-cluster/deploy.yml` e revisar `journalctl -u k3s`. |
| Monitoramento sem pods | Reexecutar `ansible-playbook deploy/roles/monitoring/deploy.yml` e usar `kubectl get events -n monitoring`. |
| Graylog não disponível | Verificar `kubectl logs -n logging deployment/graylog` e checar `https://graylog.lab.example.com`. |
| Formulário sem resposta | Confirmar Service `lab-app-service` (NodePort 30090) e se os pods estão `Running`. |

### Consultas úteis (pods, logs e banco)
```bash
# Pods/Deployments do formulário
kubectl get deploy,rs,pods -n lab-app -o wide

# Logs
kubectl logs deploy/lab-app -n lab-app --tail=200
kubectl logs deploy/lab-app-backend -n lab-app --tail=200

# Banco PostgreSQL (listar últimas 10 submissões)
kubectl -n lab-app exec deploy/postgres -- bash -lc \
  'export PGPASSWORD=labpass; psql -U formuser -d formdb -c "SELECT id,nome,sobrenome,email,nuvem,senioridade,created_at FROM submissions ORDER BY id DESC LIMIT 10;"'

# API direta
curl -sS https://app.lab.example.com/api/submissions | jq .
```

### Acesso ao Banco de Dados (PostgreSQL)

```bash
# 1) Dentro do cluster (via kubectl exec)
kubectl -n lab-app exec -it deploy/postgres -- bash -lc \
  'export PGPASSWORD=$POSTGRES_PASSWORD; psql -U formuser -d formdb'

# Exemplos dentro do psql:
# \dt                                  -- listar tabelas
# SELECT COUNT(*) FROM submissions;     -- contagem
# \q                                   -- sair

# 2) Via port-forward (acesso local na porta 5432)
kubectl -n lab-app port-forward svc/postgres 5432:5432
# Em outro terminal (na sua máquina):
PGPASSWORD=labpass psql -h 127.0.0.1 -p 5432 -U formuser -d formdb -c "SELECT version();"

# 3) Via Ansible (executando no master)
ansible master -m shell -a \
  "kubectl -n lab-app exec deploy/postgres -- bash -lc 'export PGPASSWORD=\$POSTGRES_PASSWORD; psql -U formuser -d formdb -c \"\\dt\"'" \
  -b --become-user=ubuntu

# 4) Connection string (dentro do cluster)
# postgresql://formuser:labpass@postgres.lab-app.svc.cluster.local:5432/formdb
```

#### Do node (EC2) onde você está logado
```bash
# A) Exec dentro do container (interativo ou one-liner)
kubectl -n lab-app exec -it deploy/postgres -- sh
# dentro do shell do container:
PGPASSWORD="$POSTGRES_PASSWORD" psql -U formuser -d formdb

# one-liner
kubectl -n lab-app exec -it deploy/postgres -- sh -lc \
  'PGPASSWORD="$POSTGRES_PASSWORD" psql -U formuser -d formdb'

# B) Port-forward local no node e psql
kubectl -n lab-app port-forward svc/postgres 5432:5432 &
PGPASSWORD="$(kubectl -n lab-app get secret postgres-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)" \
  psql -h 127.0.0.1 -U formuser -d formdb -c "SELECT version();"

# C) Conectar direto ao IP do Pod (no mesmo node)
POD_IP=$(kubectl -n lab-app get pod -l app.kubernetes.io/name=postgres -o jsonpath='{.items[0].status.podIP}')
PGPASSWORD="$(kubectl -n lab-app get secret postgres-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)" \
  psql -h "$POD_IP" -U formuser -d formdb -c "\\dt"
# Observação: usar IP do Pod funciona no node devido à rede CNI; DNS interno (postgres.lab-app.svc.cluster.local) não resolve fora do cluster.

# D) Cliente efêmero dentro do cluster
kubectl -n lab-app run psql-client --rm -it --image=postgres:15-alpine --restart=Never -- \
  sh -lc 'PGPASSWORD="$(kubectl get secret postgres-secret -o jsonpath="{.data.POSTGRES_PASSWORD}" | base64 -d)" \
          psql -h postgres -U formuser -d formdb -c "SELECT NOW();"'
```

### Troubleshooting Postgres (conectividade)
```bash
# 1) Secret e credenciais
kubectl -n lab-app get secret postgres-secret -o yaml | grep -E 'name:|POSTGRES_PASSWORD'

# 2) Service e endpoints (DNS → Service → Pod)
kubectl -n lab-app get svc postgres -o wide
kubectl -n lab-app get endpoints postgres -o yaml

# 3) Pod/IP/porta
kubectl -n lab-app get pod -l app.kubernetes.io/name=postgres -o wide
kubectl -n lab-app logs deploy/postgres --tail=200
kubectl -n lab-app get pvc postgres-data

# 4) Teste local com port-forward
kubectl -n lab-app port-forward svc/postgres 5432:5432 &
PGPASSWORD="$(kubectl -n lab-app get secret postgres-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)" \
  psql -h 127.0.0.1 -U formuser -d formdb -c "SELECT 1;"

# 5) Erros comuns e dicas
# - password authentication failed: verifique Secret/postgres-secret e usuário/DB.
# - could not translate host name: use 'postgres' dentro do cluster; fora, use port-forward/IP do Pod.
# - no route to host / connection refused: verifique Service/Endpoints e se o Pod está Ready.
```

### DNS interno (CoreDNS)
```bash
# Status dos pods CoreDNS
kubectl -n kube-system get pods -l k8s-app=kube-dns -o wide

# Logs do CoreDNS
kubectl -n kube-system logs deploy/coredns --tail=200

# Service de DNS (ClusterIP)
kubectl -n kube-system get svc kube-dns -o wide

# Teste de resolução DNS dentro do cluster
kubectl -n lab-app run dnsutils --rm -it --image=busybox:1.36 --restart=Never -- \
  sh -lc 'nslookup postgres.lab-app.svc.cluster.local || cat /etc/resolv.conf'

# Verificar /etc/resolv.conf de um pod existente (backend, por exemplo)
POD=$(kubectl -n lab-app get pod -l app.kubernetes.io/name=lab-app-backend -o jsonpath='{.items[0].metadata.name}')
kubectl -n lab-app exec -it "$POD" -- cat /etc/resolv.conf

# Reiniciar CoreDNS (se necessário)
kubectl -n kube-system rollout restart deploy/coredns
kubectl -n kube-system rollout status deploy/coredns
```

#### Versão via Ansible (executa no master)
```bash
ansible master -m shell -a "kubectl -n kube-system get pods -l k8s-app=kube-dns -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n kube-system logs deploy/coredns --tail=200" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n kube-system get svc kube-dns -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n lab-app run dnsutils --rm --image=busybox:1.36 --restart=Never -- sh -lc 'nslookup postgres.lab-app.svc.cluster.local || cat /etc/resolv.conf'" -b --become-user=ubuntu
ansible master -m shell -a "kubectl -n kube-system rollout restart deploy/coredns && kubectl -n kube-system rollout status deploy/coredns" -b --become-user=ubuntu
```

---

## 🌐 Endpoints úteis

| Serviço | Namespace | Porta/URL |
|---------|-----------|-----------|
| Grafana | `monitoring` | `https://grafana.lab.example.com` (via ALB) |
| Prometheus | `monitoring` | `https://prometheus.lab.example.com` (via ALB) |
| Graylog | `logging` | `https://graylog.lab.example.com` (via ALB) |
| Formulário DevOps | `lab-app` | `https://app.lab.example.com` (ALB → NodePort `30090`) |
| Submissões (visualizador) | `lab-app` | `https://app.lab.example.com/submissions.html` |

### Observações do Formulário
- Backend: `Deployment/lab-app-backend` (FastAPI na porta 8000) e `Service/lab-app-backend` (ClusterIP).
- Banco: `Deployment/postgres` (PostgreSQL 15) com `Service/postgres` (ClusterIP) e `PVC/postgres-data` (1Gi).
- Credenciais: `Secret/postgres-secret` (valor padrão de laboratório).
- O Nginx faz proxy de `/api/*` para o backend.

---

## 📚 Referências Úteis
- [Terraform Docs](https://developer.hashicorp.com/terraform/docs)
- [Ansible Docs](https://docs.ansible.com/)
- [K3s Docs](https://docs.k3s.io/)
- [Prometheus Community Charts](https://github.com/prometheus-community/helm-charts)

---

**Mantido por Aleon Chagas – foco em infraestrutura e automação.**

---

## 🧭 Quando usar Ansible vs kubectl direto

- Use Ansible quando:
  - Você está na sua máquina local e quer executar comandos no master via SSH sem copiar kubeconfig.
  - Precisa orquestrar o mesmo comando/ação em vários nós (idempotência e paralelismo).
  - Quer registrar saídas/erros padronizados (ansible.log) e reaproveitar o ssh.config.

- Use kubectl direto quando:
  - Você já está conectado no master (SSH) e precisa de interatividade (-it), exec/port-forward ou depuração rápida.
  - Vai rodar consultas ad-hoc com pipes e ferramentas interativas (psql, sh dentro do pod, etc.).

- Dicas:
  - Com Ansible, prefira padrões não interativos (sem -it). Para sessões interativas, SSH no master e use kubectl.
  - Garanta que `aws-lab/ansible/ansible.cfg` aponta para `ssh.config` e `private_key_file` corretos.
  - Pares equivalentes:
    - Ansible: `ansible master -m shell -a "kubectl get pods -A -o wide" -b --become-user=ubuntu`
    - No master (SSH): `kubectl get pods -A -o wide`
