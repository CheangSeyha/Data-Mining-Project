-- Run once on a database created before this change.
-- Removes Bangkok (city_id 6) from every layer and adds three Chinese cities.
-- A new database does not need this: schema.sql already has the new list.
-- Safe to run again.

BEGIN;

DO $$
BEGIN
  -- These tables exist only if gold.sql, silver.sql or news.sql has been run
  IF to_regclass('gold.fact_air_weather') IS NOT NULL THEN
    DELETE FROM gold.fact_air_weather
    WHERE city_key IN (SELECT city_key FROM gold.dim_city WHERE city_id = 6);
  END IF;
  IF to_regclass('gold.dim_city') IS NOT NULL THEN
    DELETE FROM gold.dim_city WHERE city_id = 6;
  END IF;
  IF to_regclass('silver.news_events') IS NOT NULL THEN
    DELETE FROM silver.news_events WHERE city_id = 6;
  END IF;
  IF to_regclass('silver.rejects') IS NOT NULL THEN
    DELETE FROM silver.rejects WHERE city_id = 6;
  END IF;
END $$;

DELETE FROM silver.air_weather_hourly WHERE city_id = 6;
DELETE FROM bronze.raw_api WHERE city_id = 6;
DELETE FROM ref.cities WHERE city_id = 6;

INSERT INTO ref.cities VALUES
  (9,  'Beijing',   'China', 39.9042, 116.4074),
  (10, 'Shanghai',  'China', 31.2304, 121.4737),
  (11, 'Guangzhou', 'China', 23.1291, 113.2644)
ON CONFLICT (city_id) DO NOTHING;

COMMIT;
