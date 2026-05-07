-- Phase 1: Practice Queries
-- The goal is to understand the ER diagram through real rows.

SET search_path TO streaming;

-- 1. See the main title records.
SELECT
    title_id,
    title_name,
    genre,
    format,
    premiere_date
FROM titles
ORDER BY title_id;

-- 2. See the platform-to-title relationship.
-- One platform can have many titles.
SELECT
    p.platform_name,
    t.title_name,
    t.genre,
    t.format
FROM platforms p
JOIN titles t
    ON p.platform_id = t.platform_id
ORDER BY p.platform_name, t.title_name;

-- 3. See the title-to-week relationship.
-- One title can have many lifecycle weeks.
SELECT
    t.title_name,
    tw.week_number,
    tw.days_since_premiere,
    tw.week_start_date
FROM titles t
JOIN title_week_index tw
    ON t.title_id = tw.title_id
ORDER BY t.title_name, tw.week_number;

-- 4. See weekly viewership for each title.
-- This is the start of the retention curve.
SELECT
    t.title_name,
    vt.week_number,
    vt.hours_viewed,
    vt.weekly_rank
FROM titles t
JOIN viewership_timelines vt
    ON t.title_id = vt.title_id
ORDER BY t.title_name, vt.week_number;

-- 5. Compare week 1 and week 8 viewing.
-- This gives a simple first look at retention decay.
SELECT
    t.title_name,
    MAX(CASE WHEN vt.week_number = 1 THEN vt.hours_viewed END) AS week_1_hours,
    MAX(CASE WHEN vt.week_number = 8 THEN vt.hours_viewed END) AS week_8_hours,
    ROUND(
        100 * MAX(CASE WHEN vt.week_number = 8 THEN vt.hours_viewed END)
        / NULLIF(MAX(CASE WHEN vt.week_number = 1 THEN vt.hours_viewed END), 0),
        2
    ) AS week_8_retention_pct
FROM titles t
JOIN viewership_timelines vt
    ON t.title_id = vt.title_id
GROUP BY t.title_name
ORDER BY week_8_retention_pct DESC;

-- 6. See engagement signals lined up with viewership.
-- This shows why title_week_index exists: week-level data should align.
SELECT
    t.title_name,
    tw.week_number,
    vt.hours_viewed,
    es.google_trend_score,
    es.reddit_comment_count,
    es.reddit_sentiment
FROM title_week_index tw
JOIN titles t
    ON tw.title_id = t.title_id
LEFT JOIN viewership_timelines vt
    ON tw.title_id = vt.title_id
    AND tw.week_number = vt.week_number
LEFT JOIN engagement_signals es
    ON tw.title_id = es.title_id
    AND tw.week_number = es.week_number
ORDER BY t.title_name, tw.week_number;

-- 7. See content scores and automatically calculated score gap.
SELECT
    t.title_name,
    cs.source,
    cs.critic_score,
    cs.audience_score,
    cs.score_gap,
    cs.vote_count
FROM titles t
JOIN content_scores cs
    ON t.title_id = cs.title_id
ORDER BY t.title_name;

-- 8. See the modeled retention output.
-- These are sample/manual scores for now.
SELECT
    t.title_name,
    rs.retention_score,
    rs.curve_type,
    rs.confidence_band,
    rs.model_version,
    rs.computed_at
FROM titles t
JOIN retention_scores rs
    ON t.title_id = rs.title_id
ORDER BY rs.retention_score DESC;
