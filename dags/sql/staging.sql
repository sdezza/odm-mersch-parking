-- Staging layer on top of raw.pr_occupancy.
-- Idempotent: safe to run on every deploy (CREATE OR REPLACE, IF NOT EXISTS).
-- Raw stays append-only and untouched; everything here is derived from it.
--
-- API units (checked against the live CFL API on 2026-11-29):
--   current*Occupancy  = ratio 0..1 (e.g. 23 used / 405 = 0.0568)
--   current*FreeSpaces = count of free spaces
--   total*Capacity     = count of spaces

CREATE SCHEMA IF NOT EXISTS staging;

-- One clean, typed row per P+R per collection run.
CREATE OR REPLACE VIEW staging.pr_occupancy AS
SELECT
    r.collected_at,
    r.collected_at AT TIME ZONE 'Europe/Luxembourg'                 AS collected_at_local,
    r.pr_id,
    r.payload ->> 'name'                                            AS pr_name,
    r.payload -> 'address' ->> 'city'                               AS city,
    (r.payload -> 'wgS84Coordinate' ->> 'latitude')::numeric        AS latitude,
    (r.payload -> 'wgS84Coordinate' ->> 'longitude')::numeric       AS longitude,
    (r.payload ->> 'totalCapacity')::int                            AS total_capacity,
    (r.payload ->> 'currentTotalFreeSpaces')::int                   AS free_spaces,
    (r.payload ->> 'totalCapacity')::int
      - (r.payload ->> 'currentTotalFreeSpaces')::int               AS occupied_spaces,
    round((r.payload ->> 'currentTotalOccupancy')::numeric, 4)      AS occupancy_rate,
    (r.payload ->> 'totalPMRCapacity')::int                         AS pmr_capacity,
    (r.payload ->> 'currentPMRFreeSpaces')::int                     AS pmr_free_spaces,
    (r.payload ->> 'totalECarCapacity')::int                        AS ecar_capacity,
    (r.payload ->> 'currentECarFreeSpaces')::int                    AS ecar_free_spaces,
    -- Flag readings that cannot be right instead of dropping them
    (
        (r.payload ->> 'totalCapacity')::int > 0
        AND (r.payload ->> 'currentTotalFreeSpaces')::int
            BETWEEN 0 AND (r.payload ->> 'totalCapacity')::int
        AND (r.payload ->> 'currentTotalOccupancy')::numeric BETWEEN 0 AND 1
    )                                                               AS is_valid
FROM raw.pr_occupancy AS r;

-- Mersch only (CFL id FQMPE, "30, Rue de la gare", 405 spaces).
-- Filtered on the city so a second Mersch P+R would show up automatically.
CREATE OR REPLACE VIEW staging.pr_occupancy_mersch AS
SELECT *
FROM staging.pr_occupancy
WHERE city = 'Mersch';
