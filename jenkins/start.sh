#!/usr/bin/env bash
# Starts Jenkins and opens it on http://localhost:8081. Ctrl+C disconnects
set -euo pipefail
export AWS_REGION=eu-central-1

server_id() {
  aws ec2 describe-instances --filters "Name=tag:Name,Values=$1" "Name=instance-state-name,Values=running,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text
}

jenkins=$(server_id d53-jenkins)
nat=$(server_id d53-mgmt-nat)

aws ec2 start-instances --instance-ids "$jenkins" "$nat" > /dev/null
aws ec2 wait instance-status-ok --instance-ids "$jenkins" "$nat"
aws ssm start-session --target "$jenkins" --document-name AWS-StartPortForwardingSession --parameters "portNumber=8080,localPortNumber=8081"
