-- Silver → Gold (Person 3)
-- Input:  silver.air_weather_hourly, ref.cities
-- Output: gold star schema + mart.v_hourly_city, mart.v_daily_city

BEGIN;

-- TODO 1: create and fill gold.dim_city, gold.dim_date, gold.dim_time
-- TODO 2: create and fill gold.fact_air_weather (one row per city per hour)
-- TODO 3: create the two mart views (columns are in shared/schema.sql)
-- TODO 4: check that the fact and Silver row counts match

COMMIT;
