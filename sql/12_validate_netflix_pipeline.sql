-- Phase 1: Netflix Pipeline Validation Checks
-- Run after sql/07_create_netflix_staging_tables.sql.

SELECT
    table_name,
    row_count
FROM (
    SELECT
        'staging.netflix_engagement_report_raw' AS table_name,
        COUNT(*) AS row_count
    FROM staging.netflix_engagement_report_raw

    UNION ALL

    SELECT
        'staging.netflix_weekly_top10_raw',
        COUNT(*)
    FROM staging.netflix_weekly_top10_raw

    UNION ALL

    SELECT
        'streaming.title_platform_observations',
        COUNT(*)
    FROM streaming.title_platform_observations

    UNION ALL

    SELECT
        'streaming.viewership_timelines.netflix_weekly_top10',
        COUNT(*)
    FROM streaming.viewership_timelines
    WHERE source = 'Netflix Weekly Top 10'
) counts
ORDER BY table_name;

WITH validation_checks AS (
    SELECT
        'netflix_observations_have_valid_confidence' AS check_name,
        COUNT(*) AS issue_count
    FROM streaming.title_platform_observations
    WHERE match_confidence < 0
        OR match_confidence > 1

    UNION ALL

    SELECT
        'netflix_observations_have_netflix_platform',
        COUNT(*) AS issue_count
    FROM streaming.title_platform_observations o
    LEFT JOIN streaming.platforms p
        ON o.platform_id = p.platform_id
    WHERE p.platform_name IS DISTINCT FROM 'Netflix'
        AND o.source IN ('Netflix What We Watched', 'Netflix Weekly Top 10')

    UNION ALL

    SELECT
        'netflix_weekly_rows_have_positive_hours',
        COUNT(*) AS issue_count
    FROM streaming.viewership_timelines
    WHERE source = 'Netflix Weekly Top 10'
        AND (hours_viewed IS NULL OR hours_viewed < 0)
)
SELECT
    check_name,
    CASE WHEN issue_count = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    issue_count
FROM validation_checks
ORDER BY check_name;
