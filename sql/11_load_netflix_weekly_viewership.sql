-- Phase 1: Load Netflix Weekly Top 10 Into Viewership Timelines
--
-- Use this only after:
-- 1. Loading rows into staging.netflix_weekly_top10_raw.
-- 2. Running sql/10_match_netflix_titles_to_imdb.sql.
--
-- Note: week_number is lifecycle week since the title premiere_date currently
-- stored in streaming.titles. IMDb often gives only a start year, so this is a
-- useful first pass but not final-grade lifecycle dating.

DROP TABLE IF EXISTS staging.netflix_weekly_matched_work;

CREATE TABLE staging.netflix_weekly_matched_work AS
SELECT
    o.title_id,
    w.week_start_date,
    GREATEST(
        1,
        FLOOR((w.week_start_date - t.premiere_date) / 7)::INTEGER + 1
    ) AS week_number,
    NULLIF(REGEXP_REPLACE(w.hours_viewed_text, '[^0-9.]', '', 'g'), '')::NUMERIC(14, 2) AS hours_viewed,
    NULLIF(REGEXP_REPLACE(w.weekly_rank_text, '[^0-9]', '', 'g'), '')::INTEGER AS weekly_rank
FROM staging.netflix_weekly_top10_raw w
JOIN streaming.title_platform_observations o
    ON o.raw_title_name = w.title_name
    AND o.source = 'Netflix Weekly Top 10'
    AND o.source_period = TO_CHAR(w.week_start_date, 'YYYY-MM-DD')
JOIN streaming.platforms p
    ON o.platform_id = p.platform_id
    AND p.platform_name = 'Netflix'
JOIN streaming.titles t
    ON o.title_id = t.title_id
WHERE t.premiere_date IS NOT NULL;

INSERT INTO streaming.title_week_index (
    title_id,
    week_number,
    days_since_premiere,
    week_start_date
)
SELECT
    title_id,
    week_number,
    (week_number - 1) * 7 AS days_since_premiere,
    MAX(week_start_date) AS week_start_date
FROM staging.netflix_weekly_matched_work
GROUP BY title_id, week_number
ON CONFLICT (title_id, week_number) DO UPDATE
SET week_start_date = EXCLUDED.week_start_date;

INSERT INTO streaming.viewership_timelines (
    title_id,
    week_number,
    hours_viewed,
    weekly_rank,
    source
)
SELECT
    title_id,
    week_number,
    hours_viewed,
    weekly_rank,
    'Netflix Weekly Top 10'
FROM (
    SELECT
        title_id,
        week_number,
        hours_viewed,
        weekly_rank,
        ROW_NUMBER() OVER (
            PARTITION BY title_id, week_number
            ORDER BY week_start_date DESC, hours_viewed DESC NULLS LAST, weekly_rank ASC NULLS LAST
        ) AS row_number
    FROM staging.netflix_weekly_matched_work
    WHERE hours_viewed IS NOT NULL
) ranked_weekly
WHERE row_number = 1
ON CONFLICT (title_id, week_number, source) DO UPDATE
SET
    hours_viewed = EXCLUDED.hours_viewed,
    weekly_rank = EXCLUDED.weekly_rank;

SELECT
    'staging.netflix_weekly_matched_work' AS table_name,
    COUNT(*) AS row_count
FROM staging.netflix_weekly_matched_work
UNION ALL
SELECT
    'streaming.viewership_timelines.netflix_weekly_top10',
    COUNT(*)
FROM streaming.viewership_timelines
WHERE source = 'Netflix Weekly Top 10';
