# 2. Silver (Person 2)

- [ ] Turn the JSON in `bronze.raw_api` into one row per city per hour
- [ ] Join air quality and weather
- [ ] Keep the newest fetch when an hour appears twice
- [ ] Remove hours later than `fetched_at` (they are forecasts)
- [ ] Put bad rows in `silver.rejects` with a reason
- [ ] Running it twice gives the same result

**Start:** load `shared/sample/bronze.sql`

**Hand over:** `silver.sql`, which fills `silver.air_weather_hourly`
