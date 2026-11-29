#!/bin/bash
# Runs once, on the first start of an empty Postgres volume.
# Creates the "odm" data database, separate from Airflow's metadata database.
set -euo pipefail

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
  CREATE USER odm WITH PASSWORD '${ODM_DB_PASSWORD}';
  CREATE DATABASE odm OWNER odm;
EOSQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname odm <<-EOSQL
  SET ROLE odm;
  CREATE SCHEMA IF NOT EXISTS raw;

  -- One row per P+R per collection run. Payload kept untouched (append-only).
  CREATE TABLE IF NOT EXISTS raw.pr_occupancy (
    id              BIGSERIAL PRIMARY KEY,
    collected_at    TIMESTAMPTZ NOT NULL,
    pr_id           TEXT        NOT NULL,
    pr_name         TEXT,
    total_capacity  INTEGER,
    free_spaces     INTEGER,
    occupancy_rate  NUMERIC,
    payload         JSONB       NOT NULL,
    UNIQUE (collected_at, pr_id)
  );
  CREATE INDEX IF NOT EXISTS pr_occupancy_pr_time_idx
    ON raw.pr_occupancy (pr_id, collected_at);
EOSQL
