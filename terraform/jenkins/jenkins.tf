data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

# Trivy AVD-AWS-0104 (egress to anywhere): Jenkins needs GitHub, plugins and AWS APIs
#trivy:ignore:AVD-AWS-0104
resource "aws_security_group" "jenkins" {
  name        = "d53-jenkins"
  description = "Only SSM"
  vpc_id      = module.mgmt_network.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "d53-jenkins" }
}

resource "aws_instance" "jenkins" {
  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.jenkins_instance_type
  subnet_id              = module.mgmt_network.app_subnet_id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = "d53-jenkins"

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "d53-jenkins"
    Role = "jenkins"
  }
}
