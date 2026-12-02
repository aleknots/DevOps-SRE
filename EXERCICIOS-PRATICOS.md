# 🏋️ Exercícios Práticos - DevOps/SRE Lab

## 🎯 Objetivo
Exercícios hands-on para aprofundar o aprendizado após completar o lab básico.

---

## 📚 **Nível Iniciante**

### **1. Modificar Recursos das Instâncias**
```bash
# Editar configuração
vim aws-lab/terraform/main-stack/environments/dev.tfvars

# Alterar de t2.small para t2.medium
# Aplicar mudanças
terraform plan -var-file="environments/dev.tfvars"
terraform apply -var-file="environments/dev.tfvars"
```
**Aprendizado**: Como escalar recursos e impacto nos custos

### **2. Adicionar 4º Worker ao Cluster**
```bash
# Editar configuração do ambiente
# Adicionar: { name = "k8s-worker-3" }
# Verificar novo node
kubectl get nodes -o wide
```
**Aprendizado**: Escalabilidade horizontal do Kubernetes

### **3. Testar Aplicação**
```bash
# Acessar form app
curl -X POST http://IP:30090/api/submit \
  -F "nome=Teste" -F "email=teste@lab.com"

# Verificar dados
curl http://IP:30090/api/submissions
```
**Aprendizado**: Como aplicações persistem dados

---

## 🔧 **Nível Intermediário**

### **4. Simular Falha de Node**
```bash
# Parar um worker
aws ec2 stop-instances --instance-ids i-xxxxx

# Observar comportamento
kubectl get pods -o wide
kubectl get nodes

# Verificar recuperação automática
```
**Aprendizado**: Resiliência e auto-healing do Kubernetes

### **5. Configurar Alertas Customizados**
```yaml
# Adicionar nova regra no PrometheusRule
- alert: HighDiskUsage
  expr: (1 - node_filesystem_avail_bytes/node_filesystem_size_bytes) > 0.8
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "Disk usage above 80%"
```
**Aprendizado**: Monitoramento proativo

### **6. Deploy Nova Aplicação**
```bash
# Criar deployment Redis
kubectl create deployment redis --image=redis:alpine
kubectl expose deployment redis --port=6379

# Verificar conectividade
kubectl run test-pod --image=redis:alpine -it --rm -- redis-cli -h redis ping
```
**Aprendizado**: Deploy de aplicações stateful

---

## 🚀 **Nível Avançado**

### **7. Implementar Blue/Green Deploy**
```bash
# Criar versão v2 da aplicação
kubectl patch deployment lab-app -p '{"spec":{"template":{"metadata":{"labels":{"version":"v2"}}}}}'

# Alternar tráfego gradualmente
kubectl patch service lab-app -p '{"spec":{"selector":{"version":"v2"}}}'
```
**Aprendizado**: Estratégias de deployment

### **8. Configurar Backup Automático**
```bash
# Criar script de backup do PostgreSQL
kubectl exec -it postgres-pod -- pg_dump formdb > backup-$(date +%Y%m%d).sql

# Agendar via CronJob
kubectl create cronjob backup --image=postgres:15 --schedule="0 2 * * *" -- pg_dump
```
**Aprendizado**: Backup e disaster recovery

### **9. Implementar Network Policies**
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: lab-app-policy
spec:
  podSelector:
    matchLabels:
      app: lab-app
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: nginx-ingress
```
**Aprendizado**: Segurança de rede

---

## 🔍 **Exercícios de Troubleshooting**

### **10. Debug de Pod Falhando**
```bash
# Simular falha
kubectl patch deployment lab-app -p '{"spec":{"template":{"spec":{"containers":[{"name":"nginx","image":"nginx:invalid"}]}}}}'

# Investigar
kubectl get pods
kubectl describe pod lab-app-xxx
kubectl logs lab-app-xxx
```
**Aprendizado**: Debugging de aplicações

### **11. Resolver Problema de Rede**
```bash
# Testar conectividade
kubectl run netshoot --image=nicolaka/netshoot -it --rm
# Dentro do pod: nslookup lab-app-backend
```
**Aprendizado**: Troubleshooting de rede

---

## 📊 **Exercícios de Monitoramento**

### **12. Criar Dashboard Customizado**
- Acessar Grafana (admin/admin123)
- Criar dashboard para aplicação
- Adicionar métricas: requests/s, latência, erros

### **13. Configurar Log Aggregation**
```bash
# Verificar logs centralizados
kubectl logs -f deployment/lab-app | grep ERROR

# Configurar Graylog input
# Acessar http://IP:32000 (admin/admin123)
```

---

## 🎓 **Desafios Finais**

### **14. Implementar CI/CD Básico**
```bash
# Simular pipeline
git commit -m "Update app"
# Trigger rebuild
docker build -t lab-app:v2 .
kubectl set image deployment/lab-app nginx=lab-app:v2
```

### **15. Otimizar Custos**
```bash
# Analisar uso de recursos
kubectl top nodes
kubectl top pods

# Implementar resource limits
kubectl patch deployment lab-app -p '{"spec":{"template":{"spec":{"containers":[{"name":"nginx","resources":{"limits":{"cpu":"100m","memory":"128Mi"}}}]}}}}'
```

---

## ✅ **Checklist de Conclusão**

- [ ] Modificou recursos de instância
- [ ] Adicionou worker ao cluster  
- [ ] Testou aplicação funcionando
- [ ] Simulou falha de node
- [ ] Configurou alerta customizado
- [ ] Fez deploy de nova aplicação
- [ ] Implementou strategy de deploy
- [ ] Configurou backup
- [ ] Aplicou network policy
- [ ] Debugou pod falhando
- [ ] Resolveu problema de rede
- [ ] Criou dashboard customizado
- [ ] Configurou log aggregation
- [ ] Implementou CI/CD básico
- [ ] Otimizou custos

**🏆 Parabéns! Você dominou os conceitos fundamentais de DevOps/SRE!**