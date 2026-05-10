-- Phase 2 Bridge: Netflix Retention Diagnostics
--
-- These read-only queries turn the Phase 1 Netflix pipeline into early
-- executive-facing intelligence.

-- 1. Coverage summary
SELECT
    MIN(tw.week_start_date) AS first_week,
    MAX(tw.week_start_date) AS latest_week,
    COUNT(*) AS weekly_rows,
    COUNT(DISTINCT vt.title_id) AS matched_titles
FROM streaming.viewership_timelines vt
JOIN streaming.title_week_index tw
    ON vt.title_id = tw.title_id
    AND vt.week_number = tw.week_number
WHERE vt.source = 'Netflix Weekly Top 10';

-- 2. Quality retention leaders
-- High IMDb score, credible vote base, and repeated Netflix weekly presence.
SELECT
    t.title_id,
    t.title_name,
    t.format,
    t.genre,
    ROUND(cs.audience_score / 10, 1) AS imdb_score,
    cs.vote_count,
    COUNT(vt.viewership_id) AS netflix_weeks,
    SUM(vt.hours_viewed) AS total_hours_viewed,
    ROUND(
        (
            (cs.audience_score / 10)
            * LN(cs.vote_count + 1)
            * SQRT(COUNT(vt.viewership_id))
        )::NUMERIC,
        2
    ) AS quality_retention_signal
FROM streaming.titles t
JOIN streaming.content_scores cs
    ON t.title_id = cs.title_id
JOIN streaming.viewership_timelines vt
    ON t.title_id = vt.title_id
WHERE vt.source = 'Netflix Weekly Top 10'
    AND cs.source = 'IMDb'
    AND cs.audience_score IS NOT NULL
    AND cs.vote_count >= 10000
    AND t.format IN ('Series', 'Miniseries')
GROUP BY
    t.title_id,
    t.title_name,
    t.format,
    t.genre,
    cs.audience_score,
    cs.vote_count
ORDER BY quality_retention_signal DESC
LIMIT 50;

-- 3. Commercial retention leaders
-- Titles with broad demand and repeated weekly visibility.
SELECT
    t.title_id,
    t.title_name,
    t.format,
    t.genre,
    COUNT(vt.viewership_id) AS netflix_weeks,
    SUM(vt.hours_viewed) AS total_hours_viewed,
    ROUND(AVG(vt.hours_viewed), 2) AS avg_weekly_hours,
    MAX(vt.hours_viewed) AS peak_weekly_hours,
    MIN(vt.weekly_rank) AS best_weekly_rank
FROM streaming.titles t
JOIN streaming.viewership_timelines vt
    ON t.title_id = vt.title_id
WHERE vt.source = 'Netflix Weekly Top 10'
    AND t.format IN ('Series', 'Miniseries')
GROUP BY
    t.title_id,
    t.title_name,
    t.format,
    t.genre
HAVING COUNT(vt.viewership_id) >= 4
ORDER BY total_hours_viewed DESC
LIMIT 50;

-- 4. Long-tail retention leaders
-- Titles with many Top 10 weeks, regardless of total hours.
SELECT
    t.title_id,
    t.title_name,
    t.format,
    t.genre,
    ROUND(cs.audience_score / 10, 1) AS imdb_score,
    cs.vote_count,
    COUNT(vt.viewership_id) AS netflix_weeks,
    SUM(vt.hours_viewed) AS total_hours_viewed,
    ROUND(AVG(vt.hours_viewed), 2) AS avg_weekly_hours
FROM streaming.titles t
JOIN streaming.viewership_timelines vt
    ON t.title_id = vt.title_id
LEFT JOIN streaming.content_scores cs
    ON t.title_id = cs.title_id
    AND cs.source = 'IMDb'
WHERE vt.source = 'Netflix Weekly Top 10'
    AND t.format IN ('Series', 'Miniseries')
GROUP BY
    t.title_id,
    t.title_name,
    t.format,
    t.genre,
    cs.audience_score,
    cs.vote_count
HAVING COUNT(vt.viewership_id) >= 8
ORDER BY netflix_weeks DESC, total_hours_viewed DESC
LIMIT 50;

-- 5. Early curve diagnostics
-- Compares first and last observed Netflix Top 10 week per matched title.
WITH title_week_rollup AS (
    SELECT
        t.title_id,
        t.title_name,
        t.format,
        t.genre,
        vt.week_number,
        vt.hours_viewed,
        ROW_NUMBER() OVER (
            PARTITION BY t.title_id
            ORDER BY vt.week_number ASC
        ) AS first_row_number,
        ROW_NUMBER() OVER (
            PARTITION BY t.title_id
            ORDER BY vt.week_number DESC
        ) AS last_row_number,
        COUNT(*) OVER (
            PARTITION BY t.title_id
        ) AS netflix_weeks
    FROM streaming.titles t
    JOIN streaming.viewership_timelines vt
        ON t.title_id = vt.title_id
    WHERE vt.source = 'Netflix Weekly Top 10'
        AND t.format IN ('Series', 'Miniseries')
),
first_last AS (
    SELECT
        title_id,
        MAX(title_name) AS title_name,
        MAX(format) AS format,
        MAX(genre) AS genre,
        MAX(netflix_weeks) AS netflix_weeks,
        MAX(CASE WHEN first_row_number = 1 THEN hours_viewed END) AS first_observed_hours,
        MAX(CASE WHEN last_row_number = 1 THEN hours_viewed END) AS last_observed_hours
    FROM title_week_rollup
    GROUP BY title_id
)
SELECT
    title_id,
    title_name,
    format,
    genre,
    netflix_weeks,
    first_observed_hours,
    last_observed_hours,
    ROUND(
        (100 * last_observed_hours / NULLIF(first_observed_hours, 0))::NUMERIC,
        2
    ) AS observed_retention_pct,
    CASE
        WHEN netflix_weeks >= 8
            AND last_observed_hours >= first_observed_hours * 0.50 THEN 'long tail'
        WHEN netflix_weeks >= 8 THEN 'slow burn'
        WHEN netflix_weeks <= 3 THEN 'spike-and-drop'
        ELSE 'appointment'
    END AS early_curve_type
FROM first_last
WHERE first_observed_hours IS NOT NULL
    AND last_observed_hours IS NOT NULL
ORDER BY netflix_weeks DESC, observed_retention_pct DESC
LIMIT 50;

-- 6. Genre opportunity signals
-- Splits IMDb's comma-separated genre field into individual genre signals.
WITH title_metrics AS (
    SELECT
        t.title_id,
        t.genre,
        COUNT(vt.viewership_id) AS netflix_weeks,
        SUM(vt.hours_viewed) AS total_hours_viewed,
        AVG(cs.audience_score / 10) AS imdb_score
    FROM streaming.titles t
    JOIN streaming.viewership_timelines vt
        ON t.title_id = vt.title_id
    LEFT JOIN streaming.content_scores cs
        ON t.title_id = cs.title_id
        AND cs.source = 'IMDb'
    WHERE vt.source = 'Netflix Weekly Top 10'
        AND t.format IN ('Series', 'Miniseries')
        AND t.genre IS NOT NULL
    GROUP BY t.title_id, t.genre
),
genre_split AS (
    SELECT
        title_id,
        BTRIM(genre_value) AS genre,
        netflix_weeks,
        total_hours_viewed,
        imdb_score
    FROM title_metrics
    CROSS JOIN LATERAL UNNEST(STRING_TO_ARRAY(genre, ',')) AS genre_value
)
SELECT
    genre,
    COUNT(DISTINCT title_id) AS matched_titles,
    SUM(netflix_weeks) AS total_netflix_weeks,
    SUM(total_hours_viewed) AS total_hours_viewed,
    ROUND(AVG(imdb_score)::NUMERIC, 2) AS avg_imdb_score,
    ROUND(AVG(netflix_weeks)::NUMERIC, 2) AS avg_netflix_weeks_per_title
FROM genre_split
GROUP BY genre
HAVING COUNT(DISTINCT title_id) >= 10
ORDER BY total_netflix_weeks DESC, total_hours_viewed DESC;
