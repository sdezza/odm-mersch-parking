#!/usr/bin/env bash
# Export the analysis views to CSV, for the report (analysis/report.py).
# Run on the server from the repo root:  scripts/export_analysis.sh
# Output: data/export/*.csv (small: a few hundred KB for one week).
# Override PSQL to run against another database, e.g. in tests:
#   PSQL="psql -U odm -d odm" scripts/export_analysis.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$REPO_DIR/data/export}"
PSQL="${PSQL:-docker compose exec -T postgres psql -U odm -d odm}"
cd "$REPO_DIR"
mkdir -p "$OUT_DIR"

export_query() {
  local name="$1" query="$2"
  $PSQL -v ON_ERROR_STOP=1 -q -c "\\copy ($query) TO STDOUT WITH CSV HEADER" > "$OUT_DIR/$name.csv"
  echo "$name.csv: $(($(wc -l < "$OUT_DIR/$name.csv") - 1)) rows"
}

# Readings at 5-min resolution, all P+R (needed for curves and the heatmap)
export_query readings "SELECT collected_at_local, local_date, iso_dow, day_type, local_hour, slot_15min, pr_id, pr_name, total_capacity, free_spaces, occupied_spaces, occupancy_rate, is_full, is_saturated FROM analysis.pr_readings ORDER BY pr_id, collected_at"
export_query hourly_profile "SELECT * FROM analysis.pr_hourly_profile ORDER BY pr_id, day_type, local_hour"
export_query daily_summary "SELECT * FROM analysis.pr_daily_summary ORDER BY pr_id, local_date"
export_query weekday_comparison "SELECT * FROM analysis.pr_weekday_comparison ORDER BY avg_peak_occupancy DESC"
export_query collection_gaps "SELECT * FROM analysis.collection_gaps ORDER BY pr_id, gap_start_local"
