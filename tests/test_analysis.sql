-- Run against a scratch database with initdb, staging.sql and analysis.sql
-- applied. Fails (ON_ERROR_STOP) if a check is wrong.
--
-- Synthetic Monday 30/11/2026 at Mersch (405 spaces), one reading every 5 min:
--   00:00-05:55  380 free
--   06:00-07:55  fills up by 4 spaces a minute, floored at 0
--                -> saturated (>= 95 %, i.e. <= 20 free) from 07:30, full from 07:35
--   08:00-15:55  0 free
--   16:00-23:55  300 free
-- with a collection gap: no readings 12:00-12:25 (6 readings missing).
TRUNCATE raw.pr_occupancy;

INSERT INTO raw.pr_occupancy
  (collected_at, pr_id, pr_name, total_capacity, free_spaces, occupancy_rate, payload)
SELECT
  t AT TIME ZONE 'Europe/Luxembourg',
  'FQMPE', 'Mersch', 405, f.free, (405 - f.free) / 405.0,
  jsonb_build_object(
    'id', 'FQMPE', 'name', 'Mersch',
    'address', jsonb_build_object('city', 'Mersch'),
    'totalCapacity', 405,
    'currentTotalFreeSpaces', f.free,
    'currentTotalOccupancy', (405 - f.free) / 405.0
  )
FROM generate_series('2026-11-30 00:00'::timestamp, '2026-11-30 23:55', interval '5 min') AS t
CROSS JOIN LATERAL (
  SELECT CASE
    WHEN t::time < '06:00' THEN 380
    WHEN t::time < '08:00' THEN
      greatest(0, 380 - 4 * (EXTRACT(EPOCH FROM t::time - '06:00'::time) / 60)::int)
    WHEN t::time < '16:00' THEN 0
    ELSE 300
  END AS free
) AS f
WHERE NOT (t::time >= '12:00' AND t::time < '12:30');

DO $$
DECLARE d record; c record; h record; n int;
BEGIN
  SELECT * INTO STRICT d FROM analysis.pr_daily_summary WHERE pr_id = 'FQMPE';
  IF d.dow_label <> 'Mon' OR d.day_type <> 'weekday' THEN
    RAISE EXCEPTION 'day=% %', d.dow_label, d.day_type; END IF;
  IF d.n_readings <> 282 THEN RAISE EXCEPTION 'n_readings=%', d.n_readings; END IF;
  IF d.peak_occupancy <> 1 THEN RAISE EXCEPTION 'peak=%', d.peak_occupancy; END IF;
  IF d.first_saturated_at <> '07:30' THEN RAISE EXCEPTION 'first_saturated_at=%', d.first_saturated_at; END IF;
  IF d.first_full_at <> '07:35' THEN RAISE EXCEPTION 'first_full_at=%', d.first_full_at; END IF;
  IF d.last_saturated_at <> '15:55' THEN RAISE EXCEPTION 'last_saturated_at=%', d.last_saturated_at; END IF;
  -- 07:35 -> 16:00 is 505 min; the 11:55 reading covers 10 min, not 35 (gap cap)
  IF d.minutes_full <> 480 THEN RAISE EXCEPTION 'minutes_full=%', d.minutes_full; END IF;
  IF d.minutes_saturated <> 485 THEN RAISE EXCEPTION 'minutes_saturated=%', d.minutes_saturated; END IF;

  SELECT * INTO STRICT c FROM analysis.pr_weekday_comparison WHERE pr_id = 'FQMPE';
  IF c.n_weekdays <> 1 OR c.weekdays_full <> 1 OR c.weekdays_saturated <> 1 THEN
    RAISE EXCEPTION 'comparison=%', c; END IF;
  IF c.median_first_saturated_at <> '07:30' THEN
    RAISE EXCEPTION 'median_first_saturated_at=%', c.median_first_saturated_at; END IF;

  SELECT * INTO STRICT h FROM analysis.pr_hourly_profile
  WHERE pr_id = 'FQMPE' AND day_type = 'weekday' AND local_hour = 10;
  IF h.avg_occupancy <> 1 OR h.share_full <> 1 OR h.n_readings <> 12 THEN
    RAISE EXCEPTION 'hour 10=%', h; END IF;

  SELECT count(*) INTO n FROM analysis.collection_gaps
  WHERE pr_id = 'FQMPE' AND gap = interval '35 min';
  IF n <> 1 THEN RAISE EXCEPTION 'gaps=%', n; END IF;
END $$;
