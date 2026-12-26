# 1. Ingestion (Person 1)

- [ ] n8n workflow: every hour → fetch both APIs for each city in `ref.cities` → insert into `bronze.raw_api`
- [ ] Load the past 3 months once (`past_days=92`)
- [ ] When joining: run `silver.sql`, then `gold.sql` after Bronze

**Hand over:** `workflow.json` (exported from n8n, no passwords inside)

Hourly URLs (replace `LAT` and `LON`):

```text
https://air-quality-api.open-meteo.com/v1/air-quality?latitude=LAT&longitude=LON&hourly=pm2_5,pm10&past_days=1&forecast_days=1&timezone=Asia/Phnom_Penh
https://api.open-meteo.com/v1/forecast?latitude=LAT&longitude=LON&hourly=temperature_2m,relative_humidity_2m,wind_speed_10m,precipitation&past_days=1&forecast_days=1&timezone=Asia/Phnom_Penh
```

Save each reply unchanged in `payload`, with `source` = `air_quality` or `weather`.
