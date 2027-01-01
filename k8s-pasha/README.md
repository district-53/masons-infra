# Masons in Minikube

Runs the whole app in a local Kubernetes cluster. Monitoring stays in Docker Compose.

You need Docker, Minikube, kubectl and a login to ECR. Run everything from the root of the repo, in PowerShell.

## Start

```powershell
minikube start --driver=docker --memory=4096

# Copy our images from ECR into the cluster
docker compose pull backend frontend mailer
foreach ($name in "backend", "frontend", "mailer") { minikube image load "997969683865.dkr.ecr.eu-north-1.amazonaws.com/masons/${name}:main" }

# Set your own values in secrets.env
copy k8s-pasha\secrets.env.example k8s-pasha\secrets.env
kubectl create secret generic masons-secrets --from-env-file=k8s-pasha/secrets.env
kubectl create configmap lb-config --from-file=default.conf=lb/nginx.conf

kubectl apply -f k8s-pasha
kubectl get pods
```

## Open

```powershell
kubectl port-forward service/lb 8080:8080
kubectl port-forward service/mailpit 8025:8025
```

The app is on http://localhost:8080, emails are on http://localhost:8025.

## Stop

`minikube stop` keeps the data, `minikube delete` removes everything.
