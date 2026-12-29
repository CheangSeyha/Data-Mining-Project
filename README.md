# Air Quality and Weather by City

A scheduled data pipeline that collects hourly air quality and weather data for 10 cities, cleans it, and shows it on a dashboard.

**Question:** When and where is the air unhealthy, and does weather matter?

```text
Open-Meteo API → n8n (hourly) → Bronze → Silver → Gold → Dashboard
```

**Data type:** Scheduled, macro-batch (hourly), synchronous

## Run

You need Docker Desktop. Run these from this folder.

1. Start the database and n8n:

   ```bash
   docker compose up -d
   ```

2. Load the sample data for your part (`bronze`, `silver` or `mart`):

   ```bash
   docker compose exec db psql -U air -d air_quality -v ON_ERROR_STOP=1 -f /project/shared/sample/bronze.sql
   ```

3. Run your SQL file:

   ```bash
   docker compose exec db psql -U air -d air_quality -v ON_ERROR_STOP=1 -f /project/2-silver/silver.sql
   ```

| Service | Address | Login |
|---|---|---|
| n8n | http://localhost:5678 | Create your own on first open |
| PostgreSQL | `localhost:5433`, database `air_quality` | `air` / `air_local` |

Inside n8n, use host `db` and port `5432`.

If your database was created before the city change (Bangkok replaced by Beijing, Shanghai and Guangzhou), run this once, then run **Load past data** in n8n:

```bash
docker compose exec db psql -U air -d air_quality -v ON_ERROR_STOP=1 -f /project/shared/replace.sql
```

Start again with an empty database (**deletes all local data, including n8n workflows**, so export yours first):

```bash
docker compose down -v
```

## Folder structure

```text
air-quality-project/
├── docker-compose.yml   # PostgreSQL + n8n
├── shared/              # agreed tables, city list, sample data
├── 1-ingestion/         # n8n workflow → Bronze
├── 2-silver/            # silver.sql
├── 3-gold/              # gold.sql
├── 4-dashboard/         # dashboard
├── 5-llm-news/          # bonus: LLM turns news into data
└── docs/                # report, slides, screenshots
```

## Task division

| Person | Folder | Task | Starts with |
|---|---|---|---|
| 1 | `1-ingestion/` | Fetch the API every hour, load past data into Bronze | The live API |
| 2 | `2-silver/` | Clean Bronze into Silver, save rejected rows | `sample/bronze.sql` |
| 3 | `3-gold/` | Star schema and `mart` views | `sample/silver.sql` |
| 4 | `4-dashboard/` | Charts and insights, optional prediction | `sample/mart.sql` |
| 1 (bonus) | `5-llm-news/` | LLM reads news headlines and saves air quality events | News feeds |

Everyone writes the report section and slides for their own part. Tell the team before changing anything in `shared/`.

Data: [Open-Meteo](https://open-meteo.com/) (CC BY 4.0). Values are model estimates, not street sensors.
