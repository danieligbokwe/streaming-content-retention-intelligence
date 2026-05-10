-- Phase 1: Transform Netflix Global Lists Import
--
-- Run after importing data/processed/netflix_global_lists.csv into
-- staging.netflix_global_lists_import.
--
-- Excel saved the week as DD/MM/YYYY on this machine, so this script parses it
-- explicitly instead of relying on PostgreSQL's local date setting.

INSERT INTO staging.netflix_weekly_top10_raw (
    week_start_date,
    category,
    weekly_rank_text,
    title_name,
    hours_viewed_text,
    runtime_text,
    views_text,
    weeks_in_top10_text,
    source_file
)
SELECT
    TO_DATE(BTRIM(week), 'DD/MM/YYYY') AS week_start_date,
    category,
    weekly_rank,
    CASE
        WHEN NULLIF(BTRIM(season_title), '') IS NOT NULL
            AND UPPER(BTRIM(season_title)) <> 'N/A'
            THEN BTRIM(season_title)
        ELSE BTRIM(show_title)
    END AS title_name,
    weekly_hours_viewed,
    runtime,
    weekly_views,
    cumulative_weeks_in_top_10,
    'netflix_global_lists.csv'
FROM staging.netflix_global_lists_import
WHERE NULLIF(BTRIM(week), '') IS NOT NULL
    AND NULLIF(BTRIM(show_title), '') IS NOT NULL;

SELECT
    MIN(week_start_date) AS first_week,
    MAX(week_start_date) AS latest_week,
    COUNT(*) AS loaded_rows
FROM staging.netflix_weekly_top10_raw
WHERE source_file = 'netflix_global_lists.csv';
