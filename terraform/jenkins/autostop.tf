locals {
  autostop_ids = [aws_instance.jenkins.id, module.mgmt_network.nat_instance_id]
}

resource "aws_scheduler_schedule" "autostop" {
  name                         = "d53-jenkins-autostop"
  state                        = "ENABLED"
  schedule_expression          = "cron(0 22 * * ? *)"
  schedule_expression_timezone = "Europe/Kyiv"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:ec2:stopInstances"
    role_arn = aws_iam_role.autostop.arn
    input    = jsonencode({ InstanceIds = local.autostop_ids })
  }
}

resource "aws_iam_role" "autostop" {
  name = "d53-jenkins-autostop"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "autostop" {
  name = "stop-jenkins"
  role = aws_iam_role.autostop.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ec2:StopInstances"
      Resource = [for id in local.autostop_ids : "arn:aws:ec2:${var.region}:*:instance/${id}"]
    }]
  })
}
