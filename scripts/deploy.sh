#!/usr/bin/env bash
# Deploy the latest main on the server.
# Run by the CI deploy job over SSH (forced command of the deploy key),
# or by hand: ~/odm-mersch-parking/scripts/deploy.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BRANCH="${DEPLOY_BRANCH:-main}"
HEALTH_URL="http://127.0.0.1:8080/api/v2/monitor/health"

cd "$REPO_DIR"

# One deploy at a time
exec 9>"$REPO_DIR/.deploy.lock"
flock -n 9 || { echo "Another deploy is running" >&2; exit 1; }

before="$(git rev-parse HEAD)"
git fetch --quiet origin "$BRANCH"
# Fast-forward only: never overwrite local commits or edits on the server
git merge --ff-only "origin/$BRANCH"
after="$(git rev-parse HEAD)"
echo "Deployed ${before:0:7} -> ${after:0:7}"

# Only recreates services whose config or image changed; DAG files are a bind mount
docker compose up -d --remove-orphans

# Wait for the Airflow API server to be healthy (up to 3 min)
healthy=false
for _ in $(seq 1 36); do
  if curl -fsS "$HEALTH_URL" >/dev/null 2>&1; then healthy=true; break; fi
  sleep 5
done
if [ "$healthy" != true ]; then
  docker compose ps
  echo "Airflow health check failed" >&2
  exit 1
fi
echo "Airflow is healthy"

# Staging and analysis views are (re)created by a DAG: trigger it when their SQL changed
if [ "$before" != "$after" ] && ! git diff --quiet "$before" "$after" -- dags/sql/; then
  echo "dags/sql changed, triggering odm_schema_setup"
  docker compose exec -T airflow-scheduler airflow dags trigger odm_schema_setup \
    || echo "Could not trigger odm_schema_setup, run it by hand" >&2
fi

docker compose ps --format 'table {{.Service}}\t{{.Status}}'
