# DevOps/SRE Labs na AWS

![Terraform](https://img.shields.io/badge/Terraform-1.x-844FBA?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20ALB%20%7C%20Lambda-FF9900?logo=amazonaws&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-K3s-EE0000?logo=ansible&logoColor=white)
![Licença](https://img.shields.io/badge/License-MIT-green.svg)

Lab de DevOps/SRE na AWS, de ponta a ponta: **Terraform** cria a rede, 3 EC2 (1 master + 2 workers), ALB, monitoramento no CloudWatch e uma Lambda que liga e desliga as VMs; **Ansible** instala Docker e um cluster **K3s** com **Prometheus + Grafana**; e um formulário (Nginx + FastAPI + PostgreSQL) e o **Graylog** (com MongoDB e OpenSearch) são publicados no cluster.

> Ambiente de **estudo**, com configurações simplificadas (senhas de lab, um só master). Antes de usar algo em produção, veja o [LAB-NOTES.md](LAB-NOTES.md).

## Estrutura

```text
aws-lab/
├── terraform/
│   ├── remote-backend-stack/   # 1. bucket S3 do state remoto
│   ├── network-stack/          # 2. VPC e sub-redes
│   └── main-stack/             # 3. EC2, ALB, security groups, CloudWatch, SQS e Lambda scheduler
├── ansible/
│   ├── site.yml                # Docker, ferramentas, K3s e monitoramento
│   ├── update-inventory.sh     # gera o inventário a partir dos outputs do Terraform
│   ├── deploy/roles/           # apps-linux, docker-tools, k3s-cluster, monitoring, platform
│   └── files/platform/         # manifestos do form-app e do logging (Graylog)
└── scripts/                    # lab.sh (deploy, destroy, cleanup), deploy.sh, destroy.sh
docs/                           # PDFs de apoio (Introdução a DevOps, Vagrant, Git e Ansible)
```

## Guias

| Documento | Conteúdo |
| --- | --- |
| [QUICK-START.md](QUICK-START.md) | Deploy em poucos comandos, inclusive o Terraform stack a stack |
| [aws-lab/README.md](aws-lab/README.md) | Guia completo do lab e troubleshooting |
| [aws-lab/LOAD-BALANCER-GUIDE.md](aws-lab/LOAD-BALANCER-GUIDE.md) | ALB, DNS e certificados |
| [TERRAFORM-MANUAL.md](TERRAFORM-MANUAL.md) | Uso manual do Terraform |
| [CONCEITOS-EDUCACIONAIS.md](CONCEITOS-EDUCACIONAIS.md) | Por que cada tecnologia foi escolhida |
| [EXERCICIOS-PRATICOS.md](EXERCICIOS-PRATICOS.md) | 15 exercícios por nível |
| [LAB-NOTES.md](LAB-NOTES.md) | O que foi simplificado e o que mudar para produção |

## Pré-requisitos

- Terraform ≥ 1.0, Ansible (ansible-core ≥ 2.15), AWS CLI v2 e kubectl.
- Credenciais AWS configuradas (`aws configure` e `aws sts get-caller-identity`).
- Uma chave SSH `.pem` do par de chaves da EC2. O caminho padrão é `~/.ssh/ssh_keys/courses/devops2025.pem`; para outro, ajuste `private_key_file` no `aws-lab/ansible/ansible.cfg` ou passe `--private-key` ao `ansible-playbook`.
- No `remote-backend-stack`, troque o `assume_role_arn` de exemplo (conta `123456789012`) pela role da sua conta.

## Subir o lab

```bash
cd aws-lab/scripts
./lab.sh deploy dev                         # backend + rede + main-stack (Terraform)

cd ../ansible
bash update-inventory.sh                    # IPs das EC2 no inventário
ansible all -m ping
ansible-playbook site.yml                   # Docker, K3s, Prometheus e Grafana
ansible-playbook deploy/roles/platform/deploy.yml   # form-app e Graylog
```

Conferir:

```bash
ansible master -m shell -a "kubectl get nodes -o wide" -b --become-user=ubuntu
ansible master -m shell -a "kubectl get pods -A" -b --become-user=ubuntu
```

Os endereços públicos saem pelo ALB (veja o [LOAD-BALANCER-GUIDE.md](aws-lab/LOAD-BALANCER-GUIDE.md) para apontar o seu domínio). Logins de lab: Grafana e Graylog com `admin` / `admin123`.

## Destruir (para não gerar custo)

```bash
cd aws-lab/scripts
./lab.sh destroy dev      # ou: echo 'DESTROY' | bash destroy.sh dev
./lab.sh cleanup          # limpeza forçada, se o destroy falhar
```

Confirme que não sobrou nada:

```bash
aws ec2 describe-instances --filters Name=tag:Project,Values=devops-aws Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output text
aws ec2 describe-vpcs --filters Name=tag:Project,Values=devops-aws --query 'Vpcs[].VpcId' --output text
```

Custo aproximado com tudo ligado o mês inteiro: cerca de US$ 60. A Lambda scheduler desliga as EC2 fora do horário.

## Validação (01/12/2026)

- As três stacks passam em `terraform init -backend=false` e `terraform validate`; `terraform fmt` aplicado.
- Os 6 playbooks passam no `ansible-playbook --syntax-check`; os 19 recursos Kubernetes de `files/platform` passam no `kubeconform`; `shellcheck` sem avisos; a Lambda (`scheduler.py`) compila.
- O `apply` não foi executado: precisa de uma conta AWS e gera custo.

Correções desta revisão: o arquivo `aws-lab/terraform/main-stack/configure get region` (saída do `aws sts get-caller-identity`, com o ID da conta e o usuário IAM) foi removido, o ID da conta saiu do `remote-backend-stack`, e o README deixou de citar o lab Vagrant, a pasta `shared-resources` e o `force-destroy.sh`, que não existem mais.

## Licença

Distribuído sob a [Licença MIT](LICENSE).
