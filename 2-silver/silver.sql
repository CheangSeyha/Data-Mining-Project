-- Bronze → Silver (Person 2)
-- Input:  bronze.raw_api
-- Output: silver.air_weather_hourly, silver.rejects

BEGIN;

CREATE TABLE IF NOT EXISTS silver.rejects (
  source_id   BIGINT NOT NULL REFERENCES bronze.raw_api,
  city_id     INT NOT NULL,
  observed_at TIMESTAMP NOT NULL,
  reason      TEXT NOT NULL,
  PRIMARY KEY (source_id, observed_at, reason)
);

-- TODO 1: open the JSON arrays (payload -> 'hourly') into rows
-- TODO 2: remove future hours, keep the newest fetch per city and hour
-- TODO 3: insert bad rows into silver.rejects (missing or negative pm2_5, ...)
-- TODO 4: insert good rows into silver.air_weather_hourly
--         with ON CONFLICT (city_id, observed_at) DO UPDATE

COMMIT;
