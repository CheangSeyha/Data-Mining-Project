# 4. Dashboard (Person 4)

## Checklist

- [x] Connect Metabase to PostgreSQL (`db:5432` in Docker; `localhost:5433` from the host)
- [x] City ranking by average PM2.5
- [x] Complete-day PM2.5 trend by city
- [x] Average PM2.5 and unhealthy-hour share by hour
- [x] PM2.5 against wind speed
- [x] PM2.5 on rainy vs dry days
- [x] KPIs: average PM2.5, unhealthy city-hours, worst city by average PM2.5
- [x] Optional: predict tomorrow's PM2.5, compared with "same as today" (script smoke-tested; sample metrics withheld)
- [x] Verify chart results against SQL
- [ ] Capture dashboard screenshots

Check an item only after completing and verifying it. Sample numbers are fake;
do not use them as findings or model-performance claims.

## Requirements

- Docker with the Compose plugin
- Python 3.10 or newer
- The root PostgreSQL service and the `mart.v_hourly_city` and
  `mart.v_daily_city` views from Person 3

## Run the dashboard

Run all commands below from the repository root.

1. Start PostgreSQL, n8n, and Metabase:

   ```bash
   docker compose -f docker-compose.yml -f 4-dashboard/docker-compose.dashboard.yml up -d
   ```

   Metabase is available at <http://127.0.0.1:3000>. Its data is persisted in
   the named `metabase_data` volume.

2. For a local dashboard test only, load the fake mart sample. This replaces
   the two mart views in the local database:

   ```bash
   docker compose exec db psql -U air -d air_quality -v ON_ERROR_STOP=1 -f /project/shared/sample/mart.sql
   ```

   Skip this step when the real mart views have already been built and loaded.

3. Create a virtual environment and install the dashboard/prediction
   dependencies:

   ```bash
   python3 -m venv 4-dashboard/.venv
   4-dashboard/.venv/bin/python -m pip install -r 4-dashboard/requirements.txt
   ```

4. Set Metabase's administrator login in the environment (use the same values
   on subsequent runs):

   ```bash
   export MB_EMAIL='your-admin-email@example.com'
   read -s -p 'Metabase password: ' MB_PASSWORD
   printf '\n'
   export MB_PASSWORD
   ```

   The first run of the builder creates the Metabase administrator using these
   values. Later runs log in with them. Optional `MB_FIRST_NAME` and
   `MB_LAST_NAME` set the first-run account name; optional `MB_URL` changes the
   default URL `http://127.0.0.1:3000`.

5. Build or update the dashboard:

   ```bash
   4-dashboard/.venv/bin/python 4-dashboard/dashboard.py
   ```

   The script connects Metabase to PostgreSQL at `db:5432` in the Compose
   network, using database `air_quality` and user/password `air` /
   `air_local`. It creates native SQL cards that read only
   `mart.v_hourly_city` and `mart.v_daily_city`, then attaches city, start-date,
   and end-date filters to every card. Running it again updates the same cards
   and dashboard rather than creating duplicates.

   The dashboard cards are centered within a 24-column layout, using columns
   3–21 for an overall width of about three-quarters of the available area.

   Daily trend points require 24 distinct hourly rows for that city and date.
   The average-PM2.5 KPI is calculated over hourly rows; unhealthy means
   `pm2_5 > 35`, and the unhealthy-hours KPI counts city-hours.

6. To evaluate and print next-day predictions from the host:

   ```bash
   4-dashboard/.venv/bin/python 4-dashboard/predict.py
   ```

   `DATABASE_URL` can override the default host connection
   `postgresql://air:air_local@127.0.0.1:5433/air_quality`. This script reads
   only `mart.v_hourly_city`, excludes city-days without 24 distinct hours,
   uses a chronological date split, and compares a lag/rolling-mean linear
   model against the "tomorrow = today" baseline using MAE.

7. Stop services without deleting their volumes:

   ```bash
   docker compose -f docker-compose.yml -f 4-dashboard/docker-compose.dashboard.yml stop
   ```

   Do not use `docker compose down -v`; it deletes local database and
   dashboard data.

## Dashboard contents

- KPIs: average PM2.5 (µg/m³), unhealthy city-hours, and worst city by average
  PM2.5 (µg/m³)
- City ranking and daily PM2.5 trend (µg/m³)
- Average PM2.5 (µg/m³) and share of unhealthy hours (%) by hour
- Daily average PM2.5 (µg/m³) vs daily average wind speed (km/h), one point
  per city-day
- Average PM2.5 (µg/m³) by rainy vs dry days (rain measured in mm)

**Hand over:** the reproducible dashboard builder, dashboard, and screenshots
saved by the team in the agreed location. The sample mart data is fake and
must not be presented as real-world insight.
