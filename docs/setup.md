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

## Access (SSH tunnel)

The UI and Postgres listen on `127.0.0.1` only. From your laptop:

```bash
ssh -N -L 8080:127.0.0.1:8080 -L 5432:127.0.0.1:5432 sam@<server-ip>
```

Then open http://localhost:8080 (Airflow) or connect to `localhost:5432`, database `odm` (data).

## Check the collection

```bash
docker compose exec postgres psql -U odm -d odm -c \
  "SELECT pr_name, count(*), max(collected_at) FROM raw.pr_occupancy GROUP BY 1;"
```

## Update

```bash
git pull   # DAGs are picked up automatically
```
