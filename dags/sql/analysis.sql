-- Analysis layer on top of staging.pr_occupancy.
-- Idempotent: safe to run on every deploy (views only, no data is copied).
--
-- Definitions used everywhere below (explain them in the report):
--   full       = no free space left (free_spaces = 0)
--   saturated  = occupancy_rate >= 0.95. A car park with less than 5 % free
--                spaces is effectively full for a driver: the last spaces are
--                hard to find. The 95 % threshold is a common convention, not
--                a CFL definition.
--   time spent in a state = time until the next reading, capped at 10 min so a
--                collection gap is never counted as saturated time.
--   day_type   = weekday (Mon-Fri), saturday, sunday. Public holidays are not
--                handled: none fall in the collection week (30/11-6/12/2026).

CREATE SCHEMA IF NOT EXISTS analysis;

-- Valid readings, with local calendar fields and the duration each one covers.
CREATE OR REPLACE VIEW analysis.pr_readings AS
WITH r AS (
    SELECT
        s.*,
        LEAD(s.collected_at) OVER (PARTITION BY s.pr_id ORDER BY s.collected_at)
            AS next_collected_at
    FROM staging.pr_occupancy AS s
    WHERE s.is_valid
)
SELECT
    r.collected_at,
    r.collected_at_local,
    r.collected_at_local::date                                  AS local_date,
    EXTRACT(ISODOW FROM r.collected_at_local)::int              AS iso_dow,  -- 1 = Monday
    to_char(r.collected_at_local, 'Dy')                       AS dow_label,
    CASE
        WHEN EXTRACT(ISODOW FROM r.collected_at_local) <= 5 THEN 'weekday'
        WHEN EXTRACT(ISODOW FROM r.collected_at_local) = 6 THEN 'saturday'
        ELSE 'sunday'
    END                                                         AS day_type,
    EXTRACT(HOUR FROM r.collected_at_local)::int                AS local_hour,
    -- 15-minute slot start, for smooth daily curves
    date_trunc('hour', r.collected_at_local)
      + floor(EXTRACT(MINUTE FROM r.collected_at_local) / 15) * interval '15 min'
                                                                AS slot_15min,
    r.pr_id,
    r.pr_name,
    r.city,
    r.total_capacity,
    r.free_spaces,
    r.occupied_spaces,
    r.occupancy_rate,
    r.free_spaces = 0                                           AS is_full,
    r.occupancy_rate >= 0.95                                    AS is_saturated,
    LEAST(
        COALESCE(r.next_collected_at - r.collected_at, interval '5 min'),
        interval '10 min'
    )                                                           AS covered
FROM r;

-- Average day: occupancy by P+R, day type and hour.
CREATE OR REPLACE VIEW analysis.pr_hourly_profile AS
SELECT
    pr_id,
    pr_name,
    total_capacity,
    day_type,
    local_hour,
    count(*)                                                    AS n_readings,
    count(DISTINCT local_date)                                  AS n_days,
    round(avg(occupancy_rate), 3)                               AS avg_occupancy,
    round((percentile_cont(0.5) WITHIN GROUP (ORDER BY occupancy_rate))::numeric, 3)
                                                                AS median_occupancy,
    round(max(occupancy_rate), 3)                               AS max_occupancy,
    min(free_spaces)                                            AS min_free_spaces,
    round(avg(is_saturated::int), 3)                            AS share_saturated,
    round(avg(is_full::int), 3)                                 AS share_full
FROM analysis.pr_readings
GROUP BY pr_id, pr_name, total_capacity, day_type, local_hour;

-- One row per P+R per day: peak, when it filled up, how long it stayed full.
CREATE OR REPLACE VIEW analysis.pr_daily_summary AS
SELECT
    pr_id,
    pr_name,
    total_capacity,
    local_date,
    iso_dow,
    min(dow_label)                                              AS dow_label,
    min(day_type)                                               AS day_type,
    count(*)                                                    AS n_readings,
    -- 288 readings per day at one every 5 minutes
    round(count(*) / 288.0, 3)                                  AS coverage,
    round(max(occupancy_rate), 3)                               AS peak_occupancy,
    min(free_spaces)                                            AS min_free_spaces,
    -- Earliest time of day each threshold was reached (from 04:00, after the night)
    min(collected_at_local::time) FILTER (
        WHERE occupancy_rate >= 0.80 AND local_hour >= 4)      AS first_80pct_at,
    min(collected_at_local::time) FILTER (
        WHERE is_saturated AND local_hour >= 4)                AS first_saturated_at,
    min(collected_at_local::time) FILTER (
        WHERE is_full AND local_hour >= 4)                     AS first_full_at,
    max(collected_at_local::time) FILTER (
        WHERE is_saturated)                                    AS last_saturated_at,
    round(EXTRACT(EPOCH FROM COALESCE(sum(covered) FILTER (WHERE is_saturated),
                                      interval '0')) / 60)::int AS minutes_saturated,
    round(EXTRACT(EPOCH FROM COALESCE(sum(covered) FILTER (WHERE is_full),
                                      interval '0')) / 60)::int AS minutes_full
FROM analysis.pr_readings
GROUP BY pr_id, pr_name, total_capacity, local_date, iso_dow;

-- One row per P+R: the comparison table for the report (weekdays only,
-- days with at least 80 % of the expected readings).
CREATE OR REPLACE VIEW analysis.pr_weekday_comparison AS
SELECT
    pr_id,
    pr_name,
    total_capacity,
    count(*)                                                    AS n_weekdays,
    round(avg(peak_occupancy), 3)                               AS avg_peak_occupancy,
    count(*) FILTER (WHERE first_saturated_at IS NOT NULL)      AS weekdays_saturated,
    count(*) FILTER (WHERE first_full_at IS NOT NULL)           AS weekdays_full,
    -- Typical hour it becomes saturated, on the days it does
    (percentile_cont(0.5) WITHIN GROUP (
        ORDER BY EXTRACT(EPOCH FROM first_saturated_at))
        * interval '1 second')::time                            AS median_first_saturated_at,
    round(avg(minutes_saturated))::int                          AS avg_minutes_saturated,
    round(avg(minutes_full))::int                               AS avg_minutes_full,
    round(avg(min_free_spaces))::int                            AS avg_min_free_spaces
FROM analysis.pr_daily_summary
WHERE day_type = 'weekday' AND coverage >= 0.8
GROUP BY pr_id, pr_name, total_capacity;

-- Data quality: gaps longer than 15 minutes in the collection, per P+R.
CREATE OR REPLACE VIEW analysis.collection_gaps AS
SELECT *
FROM (
    SELECT
        pr_id,
        collected_at AT TIME ZONE 'Europe/Luxembourg'           AS gap_start_local,
        next_collected_at AT TIME ZONE 'Europe/Luxembourg'      AS gap_end_local,
        next_collected_at - collected_at                        AS gap
    FROM (
        SELECT
            pr_id,
            collected_at,
            LEAD(collected_at) OVER (PARTITION BY pr_id ORDER BY collected_at)
                AS next_collected_at
        FROM raw.pr_occupancy
    ) AS t
) AS g
WHERE gap > interval '15 min';
