-- Phase 1: Match Netflix Titles To IMDb Titles
--
-- This script makes conservative platform assignments.
-- It only assigns Netflix when a platform-specific Netflix source has a
-- unique exact normalized match to one IMDb title.

INSERT INTO streaming.platforms (platform_name, platform_region)
VALUES ('Netflix', 'Global')
ON CONFLICT (platform_name) DO NOTHING;

WITH netflix_source_titles AS (
    SELECT DISTINCT
        title_name AS raw_title_name,
        report_period AS source_period,
        'Netflix What We Watched' AS source,
        LOWER(
            REGEXP_REPLACE(
                REGEXP_REPLACE(
                    title_name,
                    '(:| -)?[[:space:]]*(Season|Series)[[:space:]]+[0-9IVXLCDM]+$',
                    '',
                    'i'
                ),
                '[^a-zA-Z0-9]+',
                '',
                'g'
            )
        ) AS normalized_title
    FROM staging.netflix_engagement_report_raw
    WHERE title_name IS NOT NULL
        AND BTRIM(title_name) <> ''

    UNION

    SELECT DISTINCT
        title_name AS raw_title_name,
        TO_CHAR(week_start_date, 'YYYY-MM-DD') AS source_period,
        'Netflix Weekly Top 10' AS source,
        LOWER(
            REGEXP_REPLACE(
                REGEXP_REPLACE(
                    title_name,
                    '(:| -)?[[:space:]]*(Season|Series)[[:space:]]+[0-9IVXLCDM]+$',
                    '',
                    'i'
                ),
                '[^a-zA-Z0-9]+',
                '',
                'g'
            )
        ) AS normalized_title
    FROM staging.netflix_weekly_top10_raw
    WHERE title_name IS NOT NULL
        AND BTRIM(title_name) <> ''
),
imdb_candidates AS (
    SELECT
        t.title_id,
        t.title_name,
        LOWER(REGEXP_REPLACE(t.title_name, '[^a-zA-Z0-9]+', '', 'g')) AS normalized_title
    FROM streaming.titles t
),
candidate_matches AS (
    SELECT
        n.raw_title_name,
        n.source_period,
        n.source,
        i.title_id,
        COUNT(*) OVER (
            PARTITION BY n.raw_title_name, n.source_period, n.source
        ) AS candidate_count
    FROM netflix_source_titles n
    JOIN imdb_candidates i
        ON n.normalized_title = i.normalized_title
),
unique_matches AS (
    SELECT
        raw_title_name,
        source_period,
        source,
        title_id
    FROM candidate_matches
    WHERE candidate_count = 1
)
INSERT INTO streaming.title_platform_observations (
    title_id,
    platform_id,
    raw_title_name,
    source,
    source_period,
    match_method,
    match_confidence
)
SELECT
    u.title_id,
    p.platform_id,
    u.raw_title_name,
    u.source,
    u.source_period,
    'exact_normalized_title_unique',
    0.90
FROM unique_matches u
CROSS JOIN streaming.platforms p
WHERE p.platform_name = 'Netflix'
ON CONFLICT (title_id, platform_id, source, source_period) DO NOTHING;

UPDATE streaming.titles t
SET platform_id = p.platform_id
FROM streaming.platforms p
WHERE p.platform_name = 'Netflix'
    AND t.platform_id IS NULL
    AND EXISTS (
        SELECT 1
        FROM streaming.title_platform_observations o
        WHERE o.title_id = t.title_id
            AND o.platform_id = p.platform_id
    );

SELECT
    source,
    COUNT(*) AS matched_title_observations
FROM streaming.title_platform_observations
WHERE source IN ('Netflix What We Watched', 'Netflix Weekly Top 10')
GROUP BY source
ORDER BY source;
