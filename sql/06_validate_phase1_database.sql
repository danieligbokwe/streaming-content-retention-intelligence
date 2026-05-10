-- Phase 1: Database Validation Checks
-- Run this after loading sample or IMDb data.
--
-- The first result set gives row counts for the main project tables.
-- The second result set lists checks that should return PASS.

SET search_path TO streaming;

SELECT
    table_name,
    row_count
FROM (
    SELECT 'streaming.platforms' AS table_name, COUNT(*) AS row_count FROM streaming.platforms
    UNION ALL
    SELECT 'streaming.titles', COUNT(*) FROM streaming.titles
    UNION ALL
    SELECT 'streaming.title_week_index', COUNT(*) FROM streaming.title_week_index
    UNION ALL
    SELECT 'streaming.viewership_timelines', COUNT(*) FROM streaming.viewership_timelines
    UNION ALL
    SELECT 'streaming.engagement_signals', COUNT(*) FROM streaming.engagement_signals
    UNION ALL
    SELECT 'streaming.content_scores', COUNT(*) FROM streaming.content_scores
    UNION ALL
    SELECT 'streaming.retention_scores', COUNT(*) FROM streaming.retention_scores
    UNION ALL
    SELECT 'streaming.pipeline_runs', COUNT(*) FROM streaming.pipeline_runs
) counts
ORDER BY table_name;

WITH validation_checks AS (
    SELECT
        'titles_have_names' AS check_name,
        COUNT(*) AS issue_count
    FROM streaming.titles
    WHERE title_name IS NULL
        OR BTRIM(title_name) = ''

    UNION ALL

    SELECT
        'imdb_title_ids_are_unique',
        COUNT(*) AS issue_count
    FROM (
        SELECT imdb_title_id
        FROM streaming.titles
        WHERE imdb_title_id IS NOT NULL
        GROUP BY imdb_title_id
        HAVING COUNT(*) > 1
    ) duplicates

    UNION ALL

    SELECT
        'viewership_weeks_have_index_rows',
        COUNT(*) AS issue_count
    FROM streaming.viewership_timelines vt
    LEFT JOIN streaming.title_week_index tw
        ON vt.title_id = tw.title_id
        AND vt.week_number = tw.week_number
    WHERE tw.title_id IS NULL

    UNION ALL

    SELECT
        'engagement_weeks_have_index_rows',
        COUNT(*) AS issue_count
    FROM streaming.engagement_signals es
    LEFT JOIN streaming.title_week_index tw
        ON es.title_id = tw.title_id
        AND es.week_number = tw.week_number
    WHERE tw.title_id IS NULL

    UNION ALL

    SELECT
        'content_scores_have_valid_source',
        COUNT(*) AS issue_count
    FROM streaming.content_scores
    WHERE source IS NULL
        OR BTRIM(source) = ''

    UNION ALL

    SELECT
        'retention_scores_have_model_version',
        COUNT(*) AS issue_count
    FROM streaming.retention_scores
    WHERE model_version IS NULL
        OR BTRIM(model_version) = ''

    UNION ALL

    SELECT
        'pipeline_runs_have_valid_status_dates',
        COUNT(*) AS issue_count
    FROM streaming.pipeline_runs
    WHERE completed_at IS NOT NULL
        AND completed_at < started_at
)
SELECT
    check_name,
    CASE WHEN issue_count = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    issue_count
FROM validation_checks
ORDER BY check_name;
