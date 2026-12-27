data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# Trivy AVD-AWS-0104: a NAT instance forwards traffic to the internet, that is its job
#trivy:ignore:AVD-AWS-0104
resource "aws_security_group" "nat" {
  name        = "${var.name_prefix}-nat"
  description = "NAT instance: forward traffic from inside the VPC only"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "Everything from inside the VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.name_prefix}-nat" }
}

# Trivy AVD-AWS-0131 (unencrypted root disk): the NAT keeps no data
#trivy:ignore:AVD-AWS-0131
resource "aws_instance" "nat" {
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = var.nat_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.nat.id]
  source_dest_check      = false

  metadata_options {
    http_tokens = "required"
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/90-nat.conf
    sysctl --system
    dnf install -y iptables-services
    systemctl enable --now iptables
    iptables -F FORWARD
    iptables -t nat -A POSTROUTING -j MASQUERADE
    service iptables save
  EOF

  lifecycle {
    ignore_changes = [ami]
  }

  tags = { Name = "${var.name_prefix}-nat" }
}
