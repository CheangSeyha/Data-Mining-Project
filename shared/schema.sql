-- Tables agreed by the whole team. Do not change without telling everyone.
-- Runs automatically the first time the database starts.

CREATE SCHEMA ref;
CREATE SCHEMA bronze;
CREATE SCHEMA silver;
CREATE SCHEMA gold;
CREATE SCHEMA mart;

-- City list used by every layer
CREATE TABLE ref.cities (
  city_id   INT PRIMARY KEY,
  city_name TEXT NOT NULL UNIQUE,
  country   TEXT NOT NULL,
  latitude  NUMERIC(8,4) NOT NULL,
  longitude NUMERIC(8,4) NOT NULL
);

INSERT INTO ref.cities VALUES
  (1, 'Phnom Penh',       'Cambodia', 11.5564, 104.9282),
  (2, 'Siem Reap',        'Cambodia', 13.3633, 103.8564),
  (3, 'Battambang',       'Cambodia', 13.0957, 103.2022),
  (4, 'Sihanoukville',    'Cambodia', 10.6253, 103.5234),
  (5, 'Kampong Cham',     'Cambodia', 11.9934, 105.4635),
  (7, 'Ho Chi Minh City', 'Vietnam',  10.8231, 106.6297),
  (8, 'Vientiane',        'Laos',     17.9757, 102.6331),
  (9, 'Beijing',          'China',    39.9042, 116.4074),
  (10, 'Shanghai',        'China',    31.2304, 121.4737),
  (11, 'Guangzhou',       'China',    23.1291, 113.2644);

-- Person 1 fills this: one row = one API reply for one city
CREATE TABLE bronze.raw_api (
  id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  city_id    INT NOT NULL REFERENCES ref.cities,
  source     TEXT NOT NULL CHECK (source IN ('air_quality', 'weather')),
  payload    JSONB NOT NULL,
  fetched_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Person 2 fills this: one row = one city, one hour (local time, UTC+7)
CREATE TABLE silver.air_weather_hourly (
  city_id       INT NOT NULL REFERENCES ref.cities,
  observed_at   TIMESTAMP NOT NULL,
  pm2_5         NUMERIC(8,2) NOT NULL,  -- µg/m³
  pm10          NUMERIC(8,2),           -- µg/m³
  temperature   NUMERIC(5,2),           -- °C
  humidity      NUMERIC(5,2),           -- %
  wind_speed    NUMERIC(6,2),           -- km/h
  precipitation NUMERIC(7,2),           -- mm
  PRIMARY KEY (city_id, observed_at)
);

-- Person 3 creates these two views in 3-gold/gold.sql. Person 4 reads them.
--
-- mart.v_hourly_city
--   city_name TEXT, full_date DATE, hour INT,
--   pm2_5, pm10, temperature, humidity, wind_speed, precipitation  NUMERIC
--
-- mart.v_daily_city
--   city_name TEXT, full_date DATE,
--   avg_pm2_5, max_pm2_5 NUMERIC, unhealthy_hours INT,
--   avg_temperature, avg_humidity, avg_wind_speed, total_rain  NUMERIC
--
-- Unhealthy hour = pm2_5 > 35
