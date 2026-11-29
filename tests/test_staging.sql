-- Run against a scratch database that has raw.pr_occupancy (initdb) and
-- staging.sql applied. Fails (ON_ERROR_STOP) if a check is wrong.
INSERT INTO raw.pr_occupancy
  (collected_at, pr_id, pr_name, total_capacity, free_spaces, occupancy_rate, payload)
VALUES (
  '2026-11-29 23:00+00', 'FQMPE', 'Mersch', 405, 382, 0.0568,
  :'detail'::jsonb
);

DO $$
DECLARE r record;
BEGIN
  SELECT * INTO STRICT r FROM staging.pr_occupancy_mersch;
  IF r.occupied_spaces <> 23 THEN RAISE EXCEPTION 'occupied_spaces=%', r.occupied_spaces; END IF;
  IF r.occupancy_rate <> 0.0568 THEN RAISE EXCEPTION 'occupancy_rate=%', r.occupancy_rate; END IF;
  IF NOT r.is_valid THEN RAISE EXCEPTION 'row flagged invalid'; END IF;
  IF r.collected_at_local <> '2026-11-30 00:00'::timestamp THEN
    RAISE EXCEPTION 'collected_at_local=%', r.collected_at_local;
  END IF;
END $$;
