-- LLM news part: tables, functions and the mart view.
-- Safe to run more than once. It does not touch the weather tables.

BEGIN;

-- 1. News feeds to read
CREATE TABLE IF NOT EXISTS ref.news_feeds (
  feed_id   INT PRIMARY KEY,
  feed_name TEXT NOT NULL UNIQUE,
  url       TEXT NOT NULL
);

INSERT INTO ref.news_feeds VALUES
  (1, 'SCMP (China)',                'https://www.scmp.com/rss/4/feed'),
  (2, 'CREA (China, India)',         'https://energyandcleanair.org/feed/'),
  (3, 'Mongabay (air pollution)',    'https://news.mongabay.com/feed/?topic=air-pollution'),
  (4, 'CamboJA News',                'https://cambojanews.com/?s=air+pollution&feed=rss2'),
  (5, 'Khmer Times',                 'https://www.khmertimeskh.com/feed/'),
  (6, 'Khmer Times (national)',      'https://www.khmertimeskh.com/category/national/feed/'),
  (7, 'Laotian Times',               'https://laotiantimes.com/?s=air+quality&feed=rss2'),
  (8, 'VnExpress',                   'https://e.vnexpress.net/rss/news.rss')
ON CONFLICT (feed_id) DO UPDATE
SET feed_name = EXCLUDED.feed_name, url = EXCLUDED.url;

-- 2. Bronze: one row = one feed reply, unchanged
CREATE TABLE IF NOT EXISTS bronze.raw_news (
  id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  feed_id    INT NOT NULL REFERENCES ref.news_feeds,
  payload    TEXT NOT NULL,
  fetched_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. Silver: one row = one headline
CREATE TABLE IF NOT EXISTS silver.news_headlines (
  news_id      INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  feed_id      INT NOT NULL REFERENCES ref.news_feeds,
  title        TEXT NOT NULL,
  link         TEXT NOT NULL UNIQUE,
  published_at TIMESTAMPTZ NOT NULL
);

-- Accepted by the LLM: one row = one headline, one city
CREATE TABLE IF NOT EXISTS silver.news_events (
  news_id      INT NOT NULL REFERENCES silver.news_headlines,
  city_id      INT NOT NULL REFERENCES ref.cities,
  event_date   DATE NOT NULL,   -- day the news was published (UTC+7)
  air_status   TEXT NOT NULL CHECK (air_status IN ('bad', 'good', 'unknown')),
  cause        TEXT NOT NULL CHECK (cause IN
    ('traffic', 'burning', 'industry', 'weather', 'other', 'not_stated')),
  impact       TEXT NOT NULL CHECK (impact IN
    ('health_warning', 'closure_or_wfh', 'government_action', 'other', 'not_stated')),
  model        TEXT NOT NULL,
  processed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (news_id, city_id)
);

-- Rejected by the LLM, or a reply that failed our checks
CREATE TABLE IF NOT EXISTS silver.news_rejects (
  news_id      INT PRIMARY KEY REFERENCES silver.news_headlines,
  reason       TEXT NOT NULL,
  model        TEXT NOT NULL,
  processed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4. Open the raw feeds into headlines, then return the ones the LLM has
--    not seen yet, in groups of 20 (at most 10 groups per run).
CREATE OR REPLACE FUNCTION silver.next_news_batches()
RETURNS TABLE (batch_no INT, cities JSONB, headlines JSONB)
LANGUAGE plpgsql AS $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT DISTINCT ON (feed_id) id, feed_id, payload
    FROM bronze.raw_news
    ORDER BY feed_id, fetched_at DESC, id DESC
  LOOP
    BEGIN
      INSERT INTO silver.news_headlines (feed_id, title, link, published_at)
      SELECT r.feed_id, trim(x.title), trim(x.link), x.pub_date::timestamptz
      FROM XMLTABLE('/rss/channel/item' PASSING XMLPARSE(DOCUMENT r.payload)
        COLUMNS title TEXT PATH 'title', link TEXT PATH 'link', pub_date TEXT PATH 'pubDate') x
      WHERE trim(x.title) <> '' AND trim(x.link) <> '' AND x.pub_date IS NOT NULL
      ON CONFLICT (link) DO NOTHING;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'Feed % could not be read: %', r.feed_id, SQLERRM;
    END;
  END LOOP;

  RETURN QUERY
  WITH todo AS (
    SELECT h.news_id, h.title,
           ((row_number() OVER (ORDER BY h.published_at DESC, h.news_id) - 1) / 20 + 1)::INT AS b
    FROM silver.news_headlines h
    WHERE h.published_at BETWEEN now() - INTERVAL '92 days' AND now()
      AND NOT EXISTS (SELECT 1 FROM silver.news_events  e WHERE e.news_id = h.news_id)
      AND NOT EXISTS (SELECT 1 FROM silver.news_rejects j WHERE j.news_id = h.news_id)
  )
  SELECT t.b,
         (SELECT jsonb_agg(jsonb_build_object('city_id', c.city_id, 'city', c.city_name, 'country', c.country)
                           ORDER BY c.city_id) FROM ref.cities c),
         jsonb_agg(jsonb_build_object('id', t.news_id, 'headline', t.title) ORDER BY t.news_id)
  FROM todo t
  WHERE t.b <= 10
  GROUP BY t.b
  ORDER BY t.b;
END $$;

-- 5. Check one LLM reply and route each headline to events or rejects.
--    p_sent = the headlines we sent, so an invented id is ignored.
--    A headline the LLM skipped stays open and is sent again next run.
CREATE OR REPLACE FUNCTION silver.save_news_batch(p_reply JSONB, p_sent JSONB, p_model TEXT)
RETURNS TABLE (sent INT, accepted INT, rejected INT, invalid INT, skipped INT)
LANGUAGE plpgsql AS $$
DECLARE
  r       RECORD;
  v_ok    BOOLEAN;
  v_date  DATE;
BEGIN
  sent := jsonb_array_length(p_sent); accepted := 0; rejected := 0; invalid := 0;

  FOR r IN
    SELECT DISTINCT ON (s.id) s.id, a.item
    FROM (SELECT (e ->> 'id')::INT AS id FROM jsonb_array_elements(p_sent) e) s
    JOIN (SELECT item FROM jsonb_array_elements(p_reply -> 'results') item) a
      ON a.item ->> 'id' = s.id::TEXT
    ORDER BY s.id
  LOOP
    DELETE FROM silver.news_events  WHERE news_id = r.id;
    DELETE FROM silver.news_rejects WHERE news_id = r.id;

    IF r.item ->> 'decision' = 'reject' THEN
      INSERT INTO silver.news_rejects (news_id, reason, model)
      VALUES (r.id, COALESCE(NULLIF(left(r.item ->> 'reason', 200), ''), 'no reason given'), p_model);
      rejected := rejected + 1;
      CONTINUE;
    END IF;

    -- Accepted: every value must be on our lists
    v_ok := r.item ->> 'decision' = 'accept'
      AND COALESCE(jsonb_typeof(r.item -> 'city_ids') = 'array', FALSE);
    IF v_ok THEN
      v_ok := jsonb_array_length(r.item -> 'city_ids') > 0
        AND NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements_text(r.item -> 'city_ids') c
          WHERE c NOT IN (SELECT city_id::TEXT FROM ref.cities));
    END IF;

    IF v_ok THEN
      BEGIN
        SELECT (published_at AT TIME ZONE 'Asia/Phnom_Penh')::DATE INTO v_date
        FROM silver.news_headlines WHERE news_id = r.id;

        INSERT INTO silver.news_events (news_id, city_id, event_date, air_status, cause, impact, model)
        SELECT DISTINCT r.id, c::INT, v_date,
               r.item ->> 'air_status', r.item ->> 'cause', r.item ->> 'impact', p_model
        FROM jsonb_array_elements_text(r.item -> 'city_ids') c;
        accepted := accepted + 1;
      EXCEPTION WHEN check_violation OR not_null_violation THEN
        v_ok := FALSE;
      END;
    END IF;

    IF v_ok IS NOT TRUE THEN
      INSERT INTO silver.news_rejects (news_id, reason, model)
      VALUES (r.id, 'invalid LLM output', p_model);
      invalid := invalid + 1;
    END IF;
  END LOOP;

  skipped := sent - accepted - rejected - invalid;
  RETURN NEXT;
END $$;

-- 6. Mart view for the dashboard
CREATE OR REPLACE VIEW mart.v_news_events AS
SELECT c.city_name,
       e.event_date AS full_date,
       e.air_status,
       e.cause,
       e.impact,
       h.title      AS headline,
       f.feed_name  AS publisher,
       h.link
FROM silver.news_events e
JOIN silver.news_headlines h ON h.news_id = e.news_id
JOIN ref.news_feeds f        ON f.feed_id = h.feed_id
JOIN ref.cities c            ON c.city_id = e.city_id;

COMMIT;
