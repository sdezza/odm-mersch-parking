# Setup

## Server

```bash
git clone https://github.com/sdezza/odm-mersch-parking.git
cd odm-mersch-parking
cp .env.example .env
# Fill in .env (see the generation commands inside it)
mkdir -p dags logs plugins config
docker compose up airflow-init
docker compose up -d
docker compose ps
```

## Access

Airflow UI: `https://<AIRFLOW_DOMAIN>` (HTTPS certificate issued automatically by Traefik).
Ports 80 and 443 must be open in the provider firewall.

Postgres stays on `127.0.0.1` only. Use an SSH tunnel from your laptop:

```bash
ssh -N -L 8080:127.0.0.1:8080 -L 5432:127.0.0.1:5432 sam@<server-ip>
```

Then open http://localhost:8080 (Airflow) or connect to `localhost:5432`, database `odm` (data).

## Check the collection

```bash
docker compose exec postgres psql -U odm -d odm -c \
  "SELECT pr_name, count(*), max(collected_at) FROM raw.pr_occupancy GROUP BY 1;"
```

## Data layers

- `raw.pr_occupancy`: one untouched snapshot per P+R every 5 minutes (append-only).
- `staging.pr_occupancy`: typed, cleaned columns from the payload, local time, `is_valid` flag.
- `staging.pr_occupancy_mersch`: the same, Mersch only (CFL id `FQMPE`, 405 spaces).

API units: `occupancy_rate` is a ratio 0..1, `free_spaces` and capacities are counts.

```bash
docker compose exec postgres psql -U odm -d odm -c \
  "SELECT collected_at_local, free_spaces, occupied_spaces, occupancy_rate
   FROM staging.pr_occupancy_mersch ORDER BY collected_at DESC LIMIT 12;"
```

## Update

Automatic: every push to `main` that passes CI is deployed by the `deploy` job
(see [Continuous deployment](#continuous-deployment)). By hand on the server:

```bash
./scripts/deploy.sh   # git pull --ff-only, docker compose up -d, health check
```

Staging views are created by the `odm_schema_setup` DAG (runs once when it appears).
After a change to `dags/sql/staging.sql`, trigger it again:

```bash
docker compose exec airflow-scheduler airflow dags trigger odm_schema_setup
```

## Tests

```bash
pip install -r requirements-dev.txt \
  --constraint https://raw.githubusercontent.com/apache/airflow/constraints-3.3.2/constraints-3.12.txt
pytest -q tests
```

CI (GitHub Actions) also runs `initdb/` and the staging SQL on a throwaway Postgres.

## Continuous deployment

`.github/workflows/ci.yml` runs the `deploy` job after `dags` and `sql` pass on `main`.
It connects over SSH with a dedicated key that can only run `scripts/deploy.sh`
(forced command in `authorized_keys`), so a leaked key cannot open a shell.

One-time setup, on the server as `sam` (after `scripts/deploy.sh` is on the server):

```bash
ssh-keygen -t ed25519 -N "" -C github-deploy -f ~/.ssh/github_deploy
echo "command=\"$HOME/odm-mersch-parking/scripts/deploy.sh\",restrict $(cat ~/.ssh/github_deploy.pub)" >> ~/.ssh/authorized_keys
awk '{print "srv2217233.hstgr.cloud", $1, $2}' /etc/ssh/ssh_host_ed25519_key.pub   # -> DEPLOY_KNOWN_HOSTS
cat ~/.ssh/github_deploy                                                            # -> DEPLOY_SSH_KEY
rm ~/.ssh/github_deploy ~/.ssh/github_deploy.pub
```

GitHub, Settings > Environments > `production` > Environment secrets:

| Secret | Value |
| --- | --- |
| `DEPLOY_HOST` | `srv2217233.hstgr.cloud` |
| `DEPLOY_USER` | `sam` |
| `DEPLOY_SSH_KEY` | the private key printed above (whole block) |
| `DEPLOY_KNOWN_HOSTS` | the `srv2217233.hstgr.cloud ssh-ed25519 ...` line |

Until the secrets exist, the job is skipped with a warning.
To revoke: delete the `github-deploy` line from `~/.ssh/authorized_keys`.
