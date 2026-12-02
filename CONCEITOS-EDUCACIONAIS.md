# 🎓 Conceitos Educacionais - DevOps/SRE Lab

## 🤔 **Por que estas escolhas?**

### **Por que K3s e não Kubernetes completo?**
- **Simplicidade**: Menos componentes, mais fácil de entender
- **Recursos**: Consome menos CPU/RAM (ideal para labs)
- **Velocidade**: Deploy em 2-3 minutos vs 15-20 minutos
- **Aprendizado**: Mesmos conceitos, menor complexidade
- **Produção**: K3s é usado em edge computing e IoT

### **Por que Terraform + Ansible?**
- **Terraform**: Provisiona infraestrutura (imutável)
- **Ansible**: Configura software (mutável)
- **Separação**: Infrastructure vs Configuration Management
- **Indústria**: Padrão de mercado para IaC

### **Por que AWS e não outras clouds?**
- **Market share**: 32% do mercado cloud mundial
- **Documentação**: Mais recursos de aprendizado
- **Certificações**: AWS tem mais certificações reconhecidas
- **Ecosystem**: Maior variedade de serviços

---

## 🏗️ **Arquitetura Explicada**

### **3-Tier Architecture**
```
┌─────────────────┐
│   Load Balancer │ ← Distribui tráfego
├─────────────────┤
│   Application   │ ← Processa lógica de negócio
├─────────────────┤
│    Database     │ ← Armazena dados
└─────────────────┘
```

### **Kubernetes Master/Worker**
- **Master**: Controla o cluster (API, scheduler, etcd)
- **Workers**: Executam as aplicações (kubelet, kube-proxy)
- **Pods**: Menor unidade deployável (1+ containers)

### **Observabilidade Stack**
- **Metrics**: Prometheus (coleta) + Grafana (visualização)
- **Logs**: Graylog (agregação) + OpenSearch (indexação)
- **Traces**: (Não implementado - seria Jaeger/Zipkin)

---

## 💡 **Conceitos DevOps Aplicados**

### **Infrastructure as Code (IaC)**
```hcl
# Terraform - Declarativo
resource "aws_instance" "web" {
  ami           = "ami-12345"
  instance_type = "t2.micro"
  # Estado desejado, Terraform faz acontecer
}
```
**Benefícios**: Versionamento, reprodutibilidade, automação

### **Configuration Management**
```yaml
# Ansible - Idempotente  
- name: Install Docker
  apt:
    name: docker.io
    state: present
  # Executa apenas se necessário
```
**Benefícios**: Consistência, auditoria, rollback

### **Container Orchestration**
```yaml
# Kubernetes - Declarativo
apiVersion: apps/v1
kind: Deployment
spec:
  replicas: 3  # Kubernetes mantém sempre 3 pods
```
**Benefícios**: Auto-scaling, self-healing, rolling updates

---

## 🔄 **Práticas DevOps Implementadas**

### **1. Automation**
- **Deploy**: Scripts automatizados
- **Configuration**: Ansible playbooks
- **Monitoring**: Auto-discovery de serviços

### **2. Monitoring & Observability**
- **Metrics**: CPU, RAM, disk, network
- **Logs**: Centralizados e pesquisáveis
- **Alerts**: Notificações proativas

### **3. Infrastructure as Code**
- **Versionado**: Git para infraestrutura
- **Testável**: terraform plan antes apply
- **Reproduzível**: Mesmo resultado sempre

### **4. Immutable Infrastructure**
- **Instâncias**: Substituir, não modificar
- **Containers**: Imagens imutáveis
- **Deployments**: Blue/green, rolling updates

---

## 🎯 **Objetivos de Aprendizado**

### **Iniciante**
- [ ] Entender diferença entre IaC e scripts
- [ ] Conhecer componentes básicos do Kubernetes
- [ ] Saber interpretar métricas básicas
- [ ] Executar deploy automatizado

### **Intermediário**  
- [ ] Modificar configurações de infraestrutura
- [ ] Debugar problemas em containers
- [ ] Configurar alertas customizados
- [ ] Implementar backup/restore

### **Avançado**
- [ ] Otimizar custos e performance
- [ ] Implementar estratégias de deployment
- [ ] Configurar security policies
- [ ] Desenhar arquiteturas resilientes

---

## 📚 **Tecnologias e Alternativas**

### **Container Orchestration**
- **K3s** (usado): Kubernetes simplificado
- **Alternativas**: Docker Swarm, Nomad, ECS

### **Infrastructure as Code**
- **Terraform** (usado): Multi-cloud, declarativo
- **Alternativas**: CloudFormation, Pulumi, CDK

### **Configuration Management**
- **Ansible** (usado): Agentless, YAML
- **Alternativas**: Chef, Puppet, SaltStack

### **Monitoring**
- **Prometheus** (usado): Pull-based, PromQL
- **Alternativas**: New Relic, Zabbix

---

## 🔍 **Troubleshooting Educacional**

### **Quando algo falha, pergunte:**
1. **O que** está falhando? (sintoma)
2. **Onde** está falhando? (componente)
3. **Quando** começou? (timeline)
4. **Por que** pode estar falhando? (causa raiz)

### **Ferramentas de Debug**
```bash
# Kubernetes
kubectl get pods -o wide
kubectl describe pod <name>
kubectl logs <pod-name>

# Sistema
top, htop, iostat
journalctl -u service-name
netstat -tulpn
```

---

## 🎓 **Próximos Passos**

### **Certificações Sugeridas**
- **AWS**: Solutions Architect Associate
- **Kubernetes**: CKA (Certified Kubernetes Administrator)
- **DevOps**: Azure DevOps Engineer Expert

### **Tecnologias para Estudar**
- **Service Mesh**: Istio, Linkerd
- **GitOps**: ArgoCD, Flux
- **Security**: Vault, Falco, OPA
- **CI/CD**: Jenkins, GitLab CI, GitHub Actions

### **Livros Recomendados**
- "The DevOps Handbook" - Gene Kim
- "Site Reliability Engineering" - Google
- "Kubernetes in Action" - Marko Lukša
- "Terraform: Up & Running" - Yevgeniy Brikman

---

**💡 Lembre-se: DevOps é cultura, não apenas ferramentas!**