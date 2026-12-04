# Analysis

Three layers, all reproducible from the raw snapshots:

1. **SQL views** (`dags/sql/analysis.sql`, schema `analysis`), applied by the
   `odm_schema_setup` DAG after `staging.sql`. Deploys re-trigger it when
   anything in `dags/sql/` changes.
2. **CSV export** (`scripts/export_analysis.sh`), run on the server.
3. **Figures and key figures** (`analysis/report.py`) and **context from
   data.public.lu** (`analysis/context.py`), run anywhere with Python.

## Definitions

| Term | Definition |
|---|---|
| saturated | occupancy >= 95 % (fewer than ~20 free spaces at Mersch). Convention, not a CFL definition. |
| full | 0 free spaces |
| time in a state | time until the next reading, capped at 10 min so collection gaps never count |
| weekday | Monday to Friday, local time (Europe/Luxembourg). No public holiday in 30/11-6/12/2026. |
| usable day | at least 80 % of the 288 expected readings |

## Views

| View | Grain | Use |
|---|---|---|
| `analysis.pr_readings` | P+R x reading | valid readings with local calendar fields |
| `analysis.pr_hourly_profile` | P+R x day type x hour | the average day |
| `analysis.pr_daily_summary` | P+R x day | peak, time it fills up, minutes saturated / full |
| `analysis.pr_weekday_comparison` | P+R | comparison table across CFL P+R |
| `analysis.collection_gaps` | gap | data quality: gaps > 15 min |

## Run

On the server, after the collection week:

```bash
cd ~/odm-mersch-parking
scripts/export_analysis.sh          # writes data/export/*.csv
```

Copy `data/export/` to your machine (`scp -r sam@srv2217233.hstgr.cloud:odm-mersch-parking/data/export data/`), then:

```bash
python -m venv .venv && . .venv/bin/activate
pip install -r analysis/requirements.txt
python analysis/report.py           # analysis/output/*.png + key_figures.md
python analysis/context.py          # analysis/output/context.md (needs internet)
```

Quick look without exporting:

```bash
docker compose exec postgres psql -U odm -d odm -c "SELECT * FROM analysis.pr_daily_summary WHERE pr_id = 'FQMPE' ORDER BY local_date;"
```
