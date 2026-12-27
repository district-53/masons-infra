# Jenkins

Jenkins runs on EC2 in **eu-central-1** (created by `/terraform/jenkins`), with no open ports.
It is configured only by code. Changes made in the Jenkins UI are lost when it is rebuilt.

```text
jenkins/
├── ansible/
│   ├── jenkins.yml                 installs Jenkins, plugins and the JCasC config
│   ├── plugins.txt                 plugins
│   └── templates/jenkins.yaml.j2   JCasC: admin user, credentials, theme, the 3 jobs
└── images.Jenkinsfile              masons job Jenkinsfile
```

## Masons Job

Checks masons-app `main` every 5 minutes. Each image is tagged with the last commit that changed its folder
(`app/frontend`, `app/backend`, `app/mailer`). If ECR already has that tag, the service is skipped.

| Branch | What happens |
|---|---|
| `main` | build → Trivy scan → push `<commit>` and `main` |
| any other | build → Trivy scan, nothing is pushed |

**When it fails:** open the red stage, for example `backend: scan`.
- `build`: the Dockerfile or the code is broken, run `docker build app/backend` locally.
- `scan`: Trivy found a HIGH or CRITICAL issue that has a fix. Update the package or the base image.
- `push`: check that the ECR repository exists and that `account-setup` is applied.

A failed service is built again on the next run, the others are not.

## Open Jenkins

```powershell
aws ssm start-session --region eu-central-1 --target <jenkins-instance-id> --document-name AWS-StartPortForwardingSession --parameters "portNumber=8080,localPortNumber=8080"
```
Open http://localhost:8080 and log in as `admin` (password in the `d53/jenkins` secret).
If you see `Bad EOL`, use a private window (old cookies).

## Bootstrap (new Jenkins, or after changing `ansible/`)

Runs the playbook on the Jenkins server itself, so secrets never leave AWS and it works from Windows.

1. `aws ssm start-session --region eu-central-1 --target <jenkins-instance-id>`
2. On the server:

```bash
sudo -i
apt-get update && apt-get install -y ansible git python3-boto3
BRANCH=main

python3 - <<'PY'
import boto3, json, os
s = json.loads(boto3.client("secretsmanager", region_name="eu-north-1")
               .get_secret_value(SecretId="d53/jenkins")["SecretString"])
v = {"jenkins_admin_password": s["admin_password"],
     "ansible_ssh_key": s["ansible_key"],
     "cloudflare_api_token": s["cloudflare_api_token"],
     "sonar_db_password": s["sonar_db_password"],
     "sonar_token": s.get("sonar_token", "")}
fd = os.open("/root/jenkins-vars.json", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(fd, json.dumps(v).encode()); os.close(fd)
PY

git clone --depth 1 -b "$BRANCH" https://github.com/district-53/masons-infra.git /root/d53
printf '[jenkins]\nlocalhost ansible_connection=local\n' > /root/inv.ini
cd /root/d53/jenkins/ansible
ansible-playbook -i /root/inv.ini jenkins.yml -e @/root/jenkins-vars.json || echo "PLAYBOOK FAILED"
cd /root && shred -u /root/jenkins-vars.json && rm -rf /root/d53 /root/inv.ini
```

It should end with `failed=0`.

## Stop / start (save money)

Both servers stop every day at 22:00 Kyiv time (`terraform/jenkins/autostop.tf`). Start them by hand with the scripts below.

Start Jenkins, then open http://localhost:8081:
```powershell
powershell -ExecutionPolicy Bypass -File jenkins\start.ps1   # Windows
bash jenkins/start.sh                                        # Mac, Linux
```
Build history is kept while stopped; it is lost only when Jenkins is recreated.
