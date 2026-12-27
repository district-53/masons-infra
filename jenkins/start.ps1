# Starts Jenkins and opens it on http://localhost:8081. Ctrl+C disconnects
$env:AWS_REGION = "eu-central-1"

$jenkins, $nat = "d53-jenkins", "d53-mgmt-nat" | ForEach-Object {
    aws ec2 describe-instances --filters "Name=tag:Name,Values=$_" "Name=instance-state-name,Values=running,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text
}

aws ec2 start-instances --instance-ids $jenkins $nat | Out-Null
aws ec2 wait instance-status-ok --instance-ids $jenkins $nat
aws ssm start-session --target $jenkins --document-name AWS-StartPortForwardingSession --parameters "portNumber=8080,localPortNumber=8081"
