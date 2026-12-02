# Configurações do ambiente de produção
environment = "prod"

# Habilitar IP público para SSH
associate_public_ip = true

# Seu IP público para liberar acesso SSH no SG
my_ip = "203.0.113.10/32"

# Tags padrão para todos os recursos
tags = {
  Project     = "devops"
  Schedule    = "stop-daily-18h"
  Environment = "prod"
  ManagedBy   = "terraform"
  Owner       = "devops-team"
  CostCenter  = "production"
}

# Configurações de rede - subnets e security groups são criados automaticamente
network = {
  key_name = "devops2025"
}
