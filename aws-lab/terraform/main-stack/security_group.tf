# Data source para obter o IP público atual (comentado - usar variável)
# data "http" "my_public_ip" {
#   url = "https://ipv4.icanhazip.com"
# }



# Security Group completo para o lab DevOps/SRE
resource "aws_security_group" "ssh_access" {
  name_prefix = "devops-lab-${local.current_environment}-"
  description = "Security group for DevOps/SRE lab - SSH, K8s, Apps and inter-instance communication"
  vpc_id      = data.terraform_remote_state.network.outputs.vpc_id

  # SSH access from my public IP
  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # Kubernetes API - acesso gerenciado
  # Grafana (NodePort) - Acesso via ALB
  # Prometheus (NodePort) - Acesso via ALB


  # Removidos: quaisquer acessos externos com meu IP exceto SSH
  # - Kubernetes API (6443)
  # - Backend interno (3001)
  # - Frontend interno (8080)
  # - Redis (6379)

  # Inter-instance communication (all traffic between instances)
  ingress {
    description = "Inter-instance communication"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    self        = true
  }

  # Inter-instance communication (UDP)
  ingress {
    description = "Inter-instance communication UDP"
    from_port   = 0
    to_port     = 65535
    protocol    = "udp"
    self        = true
  }

  # ICMP for ping between instances
  ingress {
    description = "ICMP ping between instances"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    self        = true
  }

  # ALB access to NodePorts
  ingress {
    description     = "ALB to Form App"
    from_port       = 30090
    to_port         = 30090
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    description     = "ALB to Grafana"
    from_port       = 30300
    to_port         = 30300
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    description     = "ALB to Prometheus"
    from_port       = 30900
    to_port         = 30900
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    description     = "ALB to Graylog"
    from_port       = 32000
    to_port         = 32000
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # All outbound traffic
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    var.tags,
    {
      Name        = "devops-lab-sg-${local.current_environment}"
      Environment = local.current_environment
      Purpose     = "DevOps/SRE Lab Security Group"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}
