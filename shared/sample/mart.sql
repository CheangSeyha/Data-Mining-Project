-- Sample for Person 4: FAKE data, 10 cities, 14 days.
-- Creates the two mart views, so the dashboard needs no change later.
-- WARNING: replaces the real mart views. Use it only in your own local database.

BEGIN;
DROP VIEW IF EXISTS mart.v_hourly_city, mart.v_daily_city;
DROP SCHEMA IF EXISTS sample CASCADE;
CREATE SCHEMA sample;

CREATE TABLE sample.hourly_city (
  city_name TEXT, full_date DATE, hour INT,
  pm2_5 NUMERIC, pm10 NUMERIC, temperature NUMERIC,
  humidity NUMERIC, wind_speed NUMERIC, precipitation NUMERIC
);
CREATE TABLE sample.daily_city (
  city_name TEXT, full_date DATE,
  avg_pm2_5 NUMERIC, max_pm2_5 NUMERIC, unhealthy_hours INT,
  avg_temperature NUMERIC, avg_humidity NUMERIC,
  avg_wind_speed NUMERIC, total_rain NUMERIC
);

\copy sample.hourly_city FROM '/project/shared/sample/mart_hourly.csv' CSV HEADER
\copy sample.daily_city FROM '/project/shared/sample/mart_daily.csv' CSV HEADER

CREATE VIEW mart.v_hourly_city AS SELECT * FROM sample.hourly_city;
CREATE VIEW mart.v_daily_city AS SELECT * FROM sample.daily_city;
COMMIT;
