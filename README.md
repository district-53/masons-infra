# Masons infra

Runs the Masons app from the images Jenkins pushed to ECR. Nothing is built here.
To build from your own code, use `docker compose` in the masons-app repo.

## Run the app

You need Docker with Compose, and the AWS CLI logged in as your IAM user.

```bash
cp .env.example .env        # then set your own passwords in .env

aws ecr get-login-password --region eu-north-1 | docker login --username AWS --password-stdin 997969683865.dkr.ecr.eu-north-1.amazonaws.com

docker compose up -d
```

| What | Address |
|---|---|
| App | http://localhost:8080 |
| API | http://localhost:8080/api/ |
| Mailpit (emails) | http://localhost:8025 |

`docker compose up -d` always pulls the newest images. To run an older version,
set `FRONTEND_TAG`, `BACKEND_TAG` or `MAILER_TAG` in `.env` to a commit tag from that ECR repository.

What starts:

- `lb`: Nginx on port 8080. Sends `/api/` and `/admin/` to the backends, everything else to the frontends
- `frontend` x2, `backend` x2: images from ECR
- `migrate`: runs the database migrations once, then stops
- `postgres`: the database, data is kept in the `pgdata` volume
- `mailer` : sends emails
- `mailpit`: catches emails for testing
- `seaweedfs`: stores the pictures, data is kept in the `seaweedfs_data` volume

## Monitoring

```bash
docker compose --profile monitoring up -d
```

Adds Prometheus on http://localhost:9090, Grafana on http://localhost:3000, exporters for Nginx and PostgreSQL,
and Loki with the OpenTelemetry Collector for logs.

- **Prometheus:** check **Status > Targets**, every target should be `UP`
- **Grafana:** log in as `admin` with `GRAFANA_ADMIN_PASSWORD`, open **Dashboards > Masons > Masons overview**. It shows if everything works and has links to the other dashboards
- **Alerts:** a message in Discord when a service is down or works badly, see [Alerts](#alerts)
- **Backend dashboard:** open **Dashboards > Masons > Masons backend**, use **Backend copy:** make a choice for the filter. The **Backend logs** panel shows logs only when `All` is selected

Grafana's data source, dashboard and alerts come from `monitoring/grafana/` and can't be changed in the UI.
To change the dashboard: edit it in Grafana as a copy (**Save as**), **Export > Export as JSON**,
replace its file in `monitoring/grafana/dashboards/` and restart Grafana..

| Target | What it measures |
|---|---|
| `backend` (one per copy) | Requests, errors and response time per page, from port 8001 |
| `nginx` | Load balancer connections and requests |
| `postgres` | Database connections, size and queries |
| `mailer` | Emails sent, failed and how long they took, from port 9100 |
| `frontend`, `seaweedfs` | Only if they answer, checked by `blackbox-exporter` |

Ports 8001, 9100 and the Nginx status page are not published, only Prometheus can read them.
Use the same `--profile monitoring` for `down`, `logs` and `ps` to include these services.

### Logs

Docker sends the logs of every service to the OpenTelemetry Collector, and the Collector sends them to Loki.
Loki keeps them for 7 days in the `lokidata` volume.

A new service needs `logging: *logging` in `compose.yaml`, without it its logs don't reach Grafana.

Open **Dashboards > Masons > Masons logs** in Grafana. Filters:

- **Service:** the Compose service, for example `backend`. Pick `All` to include the monitoring services
- **Level:** `error`, `warn`, `info`, `debug` or `unknown`. Requests get their level from the status: 5xx is `error`, 4xx is `warn`, the rest is `info`
- **Search:** finds text inside the log line, not the level

Open a request line to see its `method`, `path` and `status`.

| File | What it sets |
|---|---|
| `monitoring/otel-config.yml` | Receives logs from Docker and sets the `service_name` and `container_name` labels |
| `monitoring/loki-config.yml` | Storage and how long logs are kept (`retention_period`) |
| `monitoring/grafana/dashboards/masons-logs.json` | The logs dashboard |

If the dashboard is empty, run `docker compose --profile monitoring logs otel-collector` and look for errors.

### Alerts

Grafana checks the rules every minute and sends a message to the Discord channel from `DISCORD_WEBHOOK_URL` in `.env`.

| Alert | When | For | Severity |
|---|---|---|---|
| Service down | A service, Nginx or PostgreSQL does not answer | 1 minute | critical |
| Backend copy missing | Fewer than 2 backend copies run | 1 minute | critical |
| Backend errors | More than 5% of requests return 5xx | 5 minutes | critical |
| Backend is slow | The slowest 5% of requests take longer than 1 second | 5 minutes | warning |
| Emails not sent | At least one email failed in the last 5 minutes | at once | warning |
| Database connections | More than 80% of the allowed connections are used | 2 minutes | warning |

Health checks are not counted in **Backend errors** and **Backend is slow**.

The message shows what is wrong, in which service, since when, and a command to start with.
It links to the dashboard and to **Silence**, the links open only on the computer where Grafana runs.
A second message comes when the problem is fixed. If it is not fixed, the alert repeats every 4 hours.

To test it, run `docker compose stop mailer` and wait about 3 minutes for **mailer is down**. Then run `docker compose start mailer`.

| File in `monitoring/grafana/provisioning/alerting/` | What it sets |
|---|---|
| `alerts.yml` | Alerts for a service that is down |
| `problems.yaml` | Alerts for a service that is up but works badly |
| `discord.yml` | Where alerts go, how often, and how the message looks |

Alerts can't be changed in the UI. Edit the file and run `docker compose --profile monitoring restart grafana`.
In `problems.yml` write `$$values`, not `$values`: Grafana replaces a single `$` with an environment variable.

## Useful commands

```bash
docker compose ps                     # status, backends should be "healthy"
docker compose logs -f backend        # logs of both backends
docker compose exec backend python manage.py createsuperuser
docker stop masons-infra-backend-1    # stop one copy, the site keeps working
docker compose down                   # stop, keep the data
docker compose down -v                # stop and delete the database
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `no basic auth credentials` or `403 Forbidden` on pull | Run the `aws ecr get-login-password` command again, the login lasts 12 hours |
| `Unable to locate credentials` | Run `aws configure` with your IAM user's access key |
| `required variable ... is missing a value` | Create `.env` from `.env.example` |
| `manifest unknown` | That tag is not in ECR for that service, check its repository in the AWS console |
| `password authentication failed` | The database was created with another password: `docker compose down -v` |
| 502 Bad Gateway after an update | `docker compose restart lb`, Nginx keeps the old container addresses |
| A target is `DOWN` in Prometheus | `docker compose --profile monitoring logs <service>` for that service |
| No Discord message | Check `DISCORD_WEBHOOK_URL` in `.env`, then **Alerting > Contact points > discord > Test** in Grafana |
| Grafana shows "No data" | Open Prometheus Targets first, a panel is empty when its target is down |
