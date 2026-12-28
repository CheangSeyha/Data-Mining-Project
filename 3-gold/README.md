# 3. Gold (Person 3)

- [x] `gold.dim_city`, `gold.dim_date`, `gold.dim_time`
- [x] `gold.fact_air_weather`: one row per city per hour
- [x] `mart.v_hourly_city` and `mart.v_daily_city`, columns as listed in `shared/schema.sql`
- [x] Check: the fact table has the same row count as Silver
- [x] Running it twice gives the same result

**Start:** load `shared/sample/silver.sql`

**Hand over:** `gold.sql`
