-- Phase 1: Transform IMDb Staging Data
-- Run this after IMDb staging tables are loaded.
--
-- Purpose:
-- 1. Filter IMDb down to project-relevant title types.
-- 2. Convert raw text fields into cleaner analytical fields.
-- 3. Populate streaming.titles and streaming.content_scores.

SET search_path TO streaming;

INSERT INTO streaming.titles (
    title_name,
    platform_id,
    genre,
    format,
    episode_count,
    avg_runtime_minutes,
    premiere_date,
    imdb_title_id
)
SELECT
    b.primary_title AS title_name,
    NULL AS platform_id,
    NULLIF(b.genres, '\N') AS genre,
    CASE
        WHEN b.title_type = 'movie' THEN 'Film'
        WHEN b.title_type = 'tvSeries' THEN 'Series'
        WHEN b.title_type = 'tvMiniSeries' THEN 'Miniseries'
    END AS format,
    NULL AS episode_count,
    NULLIF(b.runtime_minutes, '\N')::INTEGER AS avg_runtime_minutes,
    CASE
        WHEN NULLIF(b.start_year, '\N') IS NULL THEN NULL
        ELSE MAKE_DATE(NULLIF(b.start_year, '\N')::INTEGER, 1, 1)
    END AS premiere_date,
    b.tconst AS imdb_title_id
FROM staging.imdb_title_basics_raw b
WHERE b.title_type IN ('movie', 'tvSeries', 'tvMiniSeries')
    AND b.primary_title IS NOT NULL
    AND b.primary_title <> '\N'
ON CONFLICT (imdb_title_id) DO UPDATE
SET
    title_name = EXCLUDED.title_name,
    genre = EXCLUDED.genre,
    format = EXCLUDED.format,
    avg_runtime_minutes = EXCLUDED.avg_runtime_minutes,
    premiere_date = EXCLUDED.premiere_date;

INSERT INTO streaming.content_scores (
    title_id,
    critic_score,
    audience_score,
    vote_count,
    source
)
SELECT
    t.title_id,
    NULL AS critic_score,
    (NULLIF(r.average_rating, '\N')::NUMERIC * 10) AS audience_score,
    NULLIF(r.num_votes, '\N')::INTEGER AS vote_count,
    'IMDb' AS source
FROM staging.imdb_title_ratings_raw r
JOIN streaming.titles t
    ON r.tconst = t.imdb_title_id
WHERE NULLIF(r.average_rating, '\N') IS NOT NULL
ON CONFLICT (title_id, source) DO UPDATE
SET
    audience_score = EXCLUDED.audience_score,
    vote_count = EXCLUDED.vote_count,
    collected_at = CURRENT_TIMESTAMP;

SELECT
    'streaming.titles' AS table_name,
    COUNT(*) AS row_count
FROM streaming.titles
UNION ALL
SELECT
    'streaming.content_scores' AS table_name,
    COUNT(*) AS row_count
FROM streaming.content_scores;
