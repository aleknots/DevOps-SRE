terraform {
  required_version = ">= 1.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 4.67.0"
    }
  }

  backend "s3" {
    bucket         = "sre-devops-tf"
    key            = "main-stack/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "devops-aws-remote-backend-locks"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags { tags = { ManagedBy = "Terraform", Owner = "DevOps-Team", Project = "devops-aws" } }
}

# Remote state da network stack
variable "remote_state_bucket" {
  type        = string
  description = "S3 bucket do state remoto do network-stack"
}

variable "remote_state_key" {
  type        = string
  description = "Chave do objeto S3 para o state do network-stack"
  default     = "network/terraform.tfstate"
}

variable "remote_state_region" {
  type        = string
  description = "Região do S3 do state remoto do network-stack"
  default     = "us-east-1"
}

data "terraform_remote_state" "network" {
  backend   = "s3"
  workspace = "default"
  config = {
    bucket = var.remote_state_bucket
    key    = var.remote_state_key
    region = var.remote_state_region
  }
}

# APRENDIZADO: Locals permitem reutilizar valores calculados
# Evita repetição e centraliza lógica de nomeação
locals {
  # CONCEITO: Workspace permite múltiplos ambientes com mesmo código
  current_environment = terraform.workspace == "default" ? "dev" : terraform.workspace
  selected_config     = var.environment_config[local.current_environment]

  # PADRÃO: Prefixo consistente para todos os recursos
  name_prefix = "devops-lab-${local.current_environment}"

  # BOAS PRÁTICAS: Tags obrigatórias para governança e billing
  common_tags = merge(var.tags, { Environment = local.current_environment, Owner = "DevOps-Team" })

  # ARQUITETURA: Mapeamento de subnets por ambiente
  # Cada ambiente tem sua própria subnet para isolamento
  subnet_mapping = {
    dev  = data.terraform_remote_state.network.outputs.public_subnet_ids_map["dev-public"]
    stg  = data.terraform_remote_state.network.outputs.public_subnet_ids_map["stg-public"]
    prod = data.terraform_remote_state.network.outputs.public_subnet_ids_map["prod-public"]
  }
}

# Variáveis principais
variable "aws_region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region for resources"
}

variable "tags" {
  type        = map(string)
  description = "Default tags to be applied to all resources"
  default     = { Project = "devops-aws", Schedule = "stop-daily-18h", Terraform = "true" }
  validation {
    condition     = can(var.tags["Project"]) && can(var.tags["Schedule"])
    error_message = "The tags map must contain at least 'Project' and 'Schedule' keys."
  }
}

# APRENDIZADO: Configuração por ambiente permite escalar recursos conforme necessidade
# dev: Recursos mínimos para testes
# stg: Recursos intermediários para validação
# prod: Recursos adequados para carga real
variable "environment_config" {
  type = map(object({
    default_instance_type = string # CUSTO: t2.small vs t2.large = 3x diferença de preço
    default_disk_size     = number # PERFORMANCE: Mais storage para dados de produção
    instances             = list(object({ name = string }))
  }))
  default = {
    # DEV: Ambiente de desenvolvimento - custo otimizado
    dev = { default_instance_type = "t2.small", default_disk_size = 20, instances = [{ name = "k8s-master" }, { name = "k8s-worker-1" }, { name = "k8s-worker-2" }] }
    # STG: Ambiente de homologação - recursos intermediários
    stg = { default_instance_type = "t2.medium", default_disk_size = 30, instances = [{ name = "k8s-master" }, { name = "k8s-worker-1" }, { name = "k8s-worker-2" }] }
    # PROD: Ambiente de produção - recursos adequados para carga
    prod = { default_instance_type = "t2.large", default_disk_size = 50, instances = [{ name = "k8s-master" }, { name = "k8s-worker-1" }, { name = "k8s-worker-2" }] }
  }
}

# SQS queues definition (used by sqs.queue.tf)
variable "queue" {
  type = list(object({
    name                      = string
    delay_seconds             = number
    max_message_size          = number
    message_retention_seconds = number
    receive_wait_time_seconds = number
  }))
  default = [
    {
      name                      = "devops-aws-queue-01"
      delay_seconds             = 90
      max_message_size          = 2048
      message_retention_seconds = 86400
      receive_wait_time_seconds = 10
    },
    {
      name                      = "devops-aws-queue-02"
      delay_seconds             = 90
      max_message_size          = 2048
      message_retention_seconds = 86400
      receive_wait_time_seconds = 10
    }
  ]
}

variable "network" {
  type        = object({ key_name = string })
  description = "Network configuration - subnets e security groups são criados automaticamente"
  default     = { key_name = "devops2025" }
}

variable "associate_public_ip" {
  type    = bool
  default = false
}

variable "environment" {
  type = string
}

variable "lambda_schedule_expression" {
  type    = string
  default = "cron(0 18 * * ? *)"
}

variable "target_hour" {
  type    = string
  default = "18"
}

variable "timezone" {
  type    = string
  default = "America/Sao_Paulo"
}

variable "enable_detailed_monitoring" {
  type    = bool
  default = false
}

variable "cloudwatch_log_retention" {
  type    = number
  default = 14
}

variable "my_ip" {
  type    = string
  default = "0.0.0.0/0"
}
