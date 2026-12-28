-- Bronze → Silver (Person 2)
-- Input:  bronze.raw_api
-- Output: silver.air_weather_hourly, silver.rejects
--
-- Rules:
--   1. Open the hourly JSON arrays into one row per hour for each source.
--   2. Keep the newest fetch (fetched_at, then id as tie-breaker) per city/hour.
--   3. Drop hours later than the fetch time (those are forecasts).
--   4. Join air quality and weather on (city_id, observed_at).
--   5. Reject bad rows into silver.rejects (missing/negative readings, ...).
--   6. Upsert good rows so running this file twice gives the same result.

BEGIN;

CREATE TABLE IF NOT EXISTS silver.rejects (
  source_id   BIGINT NOT NULL REFERENCES bronze.raw_api,
  city_id     INT NOT NULL,
  observed_at TIMESTAMP NOT NULL,
  reason      TEXT NOT NULL,
  PRIMARY KEY (source_id, observed_at, reason)
);

-- 1. Expand both sources, keep the newest fetch per city/hour, join them,
--    drop forecast hours and flag bad rows.
CREATE TEMP TABLE silver_stage ON COMMIT DROP AS
WITH air_rows AS (
  SELECT r.id AS source_id,
         r.city_id,
         r.fetched_at,
         (t.ts)::timestamp AS observed_at,
         NULLIF((r.payload -> 'hourly' -> 'pm2_5') ->> ((t.ord - 1)::int), '')::numeric AS pm2_5,
         NULLIF((r.payload -> 'hourly' -> 'pm10')  ->> ((t.ord - 1)::int), '')::numeric AS pm10
  FROM bronze.raw_api r
  CROSS JOIN LATERAL jsonb_array_elements_text(r.payload -> 'hourly' -> 'time')
       WITH ORDINALITY AS t(ts, ord)
  WHERE r.source = 'air_quality'
),
air_latest AS (
  SELECT DISTINCT ON (city_id, observed_at)
         source_id, city_id, fetched_at, observed_at, pm2_5, pm10
  FROM air_rows
  ORDER BY city_id, observed_at, fetched_at DESC, source_id DESC
),
weather_rows AS (
  SELECT r.id AS source_id,
         r.city_id,
         r.fetched_at,
         (t.ts)::timestamp AS observed_at,
         NULLIF((r.payload -> 'hourly' -> 'temperature_2m')       ->> ((t.ord - 1)::int), '')::numeric AS temperature,
         NULLIF((r.payload -> 'hourly' -> 'relative_humidity_2m') ->> ((t.ord - 1)::int), '')::numeric AS humidity,
         NULLIF((r.payload -> 'hourly' -> 'wind_speed_10m')       ->> ((t.ord - 1)::int), '')::numeric AS wind_speed,
         NULLIF((r.payload -> 'hourly' -> 'precipitation')        ->> ((t.ord - 1)::int), '')::numeric AS precipitation
  FROM bronze.raw_api r
  CROSS JOIN LATERAL jsonb_array_elements_text(r.payload -> 'hourly' -> 'time')
       WITH ORDINALITY AS t(ts, ord)
  WHERE r.source = 'weather'
),
weather_latest AS (
  SELECT DISTINCT ON (city_id, observed_at)
         source_id, city_id, fetched_at, observed_at,
         temperature, humidity, wind_speed, precipitation
  FROM weather_rows
  ORDER BY city_id, observed_at, fetched_at DESC, source_id DESC
),
joined AS (
  SELECT COALESCE(a.city_id, w.city_id)         AS city_id,
         COALESCE(a.observed_at, w.observed_at) AS observed_at,
         a.source_id                            AS air_source_id,
         w.source_id                            AS weather_source_id,
         a.pm2_5,
         a.pm10,
         w.temperature,
         w.humidity,
         w.wind_speed,
         w.precipitation
  FROM air_latest a
  FULL OUTER JOIN weather_latest w
    ON w.city_id = a.city_id
   AND w.observed_at = a.observed_at
  WHERE (a.observed_at IS NULL OR a.observed_at <= (a.fetched_at AT TIME ZONE 'Asia/Phnom_Penh'))
    AND (w.observed_at IS NULL OR w.observed_at <= (w.fetched_at AT TIME ZONE 'Asia/Phnom_Penh'))
)
SELECT j.*,
       ARRAY_REMOVE(ARRAY[
         CASE WHEN j.air_source_id IS NULL THEN 'missing_air_quality' END,
         CASE WHEN j.air_source_id IS NOT NULL AND j.pm2_5 IS NULL THEN 'missing_pm2_5' END,
         CASE WHEN j.pm2_5 < 0 THEN 'negative_pm2_5' END,
         CASE WHEN j.pm10 < 0 THEN 'negative_pm10' END,
         CASE WHEN j.humidity < 0 OR j.humidity > 100 THEN 'invalid_humidity' END,
         CASE WHEN j.wind_speed < 0 THEN 'negative_wind_speed' END,
         CASE WHEN j.precipitation < 0 THEN 'negative_precipitation' END
       ], NULL) AS reasons
FROM joined j;

-- 2. Rebuild rejects from the current Bronze state.
DELETE FROM silver.rejects;

INSERT INTO silver.rejects (source_id, city_id, observed_at, reason)
SELECT COALESCE(f.air_source_id, f.weather_source_id),
       f.city_id,
       f.observed_at,
       reason
FROM silver_stage f
CROSS JOIN LATERAL unnest(f.reasons) AS reason
WHERE cardinality(f.reasons) > 0
ON CONFLICT (source_id, observed_at, reason) DO NOTHING;

-- 3. A rejected hour must not linger in Silver from an earlier run.
DELETE FROM silver.air_weather_hourly s
USING silver_stage f
WHERE cardinality(f.reasons) > 0
  AND s.city_id = f.city_id
  AND s.observed_at = f.observed_at;

-- 4. Upsert good rows (idempotent).
INSERT INTO silver.air_weather_hourly
  (city_id, observed_at, pm2_5, pm10, temperature, humidity, wind_speed, precipitation)
SELECT f.city_id,
       f.observed_at,
       ROUND(f.pm2_5, 2),
       ROUND(f.pm10, 2),
       ROUND(f.temperature, 2),
       ROUND(f.humidity, 2),
       ROUND(f.wind_speed, 2),
       ROUND(f.precipitation, 2)
FROM silver_stage f
WHERE cardinality(f.reasons) = 0
ON CONFLICT (city_id, observed_at) DO UPDATE
SET pm2_5         = EXCLUDED.pm2_5,
    pm10          = EXCLUDED.pm10,
    temperature   = EXCLUDED.temperature,
    humidity      = EXCLUDED.humidity,
    wind_speed    = EXCLUDED.wind_speed,
    precipitation = EXCLUDED.precipitation;

COMMIT;
