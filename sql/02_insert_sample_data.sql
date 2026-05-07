-- Phase 1: Sample Data
-- This creates a tiny dataset so you can inspect how the ER diagram works.

SET search_path TO streaming;

INSERT INTO platforms (platform_name, platform_region)
VALUES
    ('HBO', 'Global'),
    ('Netflix', 'Global')
ON CONFLICT (platform_name) DO NOTHING;

INSERT INTO titles (
    title_name,
    platform_id,
    genre,
    format,
    episode_count,
    avg_runtime_minutes,
    premiere_date,
    imdb_title_id
)
VALUES
    (
        'The Last of Us',
        (SELECT platform_id FROM platforms WHERE platform_name = 'HBO'),
        'Drama',
        'Series',
        9,
        56,
        DATE '2023-01-15',
        'tt3581920'
    ),
    (
        'Wednesday',
        (SELECT platform_id FROM platforms WHERE platform_name = 'Netflix'),
        'Fantasy',
        'Series',
        8,
        47,
        DATE '2022-11-23',
        'tt13443470'
    ),
    (
        'Glass Onion',
        (SELECT platform_id FROM platforms WHERE platform_name = 'Netflix'),
        'Mystery',
        'Film',
        NULL,
        139,
        DATE '2022-12-23',
        'tt11564570'
    )
ON CONFLICT (imdb_title_id) DO NOTHING;

INSERT INTO title_week_index (title_id, week_number, days_since_premiere, week_start_date)
SELECT
    t.title_id,
    week_number,
    (week_number - 1) * 7 AS days_since_premiere,
    t.premiere_date + ((week_number - 1) * 7) AS week_start_date
FROM titles t
CROSS JOIN generate_series(1, 8) AS week_number
WHERE t.title_name IN ('The Last of Us', 'Wednesday')
ON CONFLICT (title_id, week_number) DO NOTHING;

INSERT INTO viewership_timelines (title_id, week_number, hours_viewed, weekly_rank, source)
SELECT
    t.title_id,
    v.week_number,
    v.hours_viewed,
    v.weekly_rank,
    'Sample'
FROM titles t
JOIN (
    VALUES
        (1, 90000000.00, 1),
        (2, 78000000.00, 1),
        (3, 69000000.00, 2),
        (4, 64000000.00, 2),
        (5, 61000000.00, 3),
        (6, 58000000.00, 3),
        (7, 57000000.00, 3),
        (8, 55000000.00, 4)
) AS v(week_number, hours_viewed, weekly_rank)
    ON t.title_name = 'The Last of Us'
ON CONFLICT (title_id, week_number, source) DO NOTHING;

INSERT INTO viewership_timelines (title_id, week_number, hours_viewed, weekly_rank, source)
SELECT
    t.title_id,
    v.week_number,
    v.hours_viewed,
    v.weekly_rank,
    'Sample'
FROM titles t
JOIN (
    VALUES
        (1, 340000000.00, 1),
        (2, 270000000.00, 1),
        (3, 170000000.00, 2),
        (4, 95000000.00, 4),
        (5, 52000000.00, 7),
        (6, 30000000.00, 9),
        (7, 18000000.00, 10),
        (8, 12000000.00, 10)
) AS v(week_number, hours_viewed, weekly_rank)
    ON t.title_name = 'Wednesday'
ON CONFLICT (title_id, week_number, source) DO NOTHING;

INSERT INTO engagement_signals (
    title_id,
    week_number,
    google_trend_score,
    google_trend_velocity,
    reddit_comment_count,
    reddit_comment_velocity,
    reddit_unique_authors,
    reddit_sentiment
)
SELECT
    t.title_id,
    e.week_number,
    e.google_trend_score,
    e.google_trend_velocity,
    e.reddit_comment_count,
    e.reddit_comment_velocity,
    e.reddit_unique_authors,
    e.reddit_sentiment
FROM titles t
JOIN (
    VALUES
        (1, 86, 0.00, 12000, 0, 4200, 0.72),
        (2, 82, -4.00, 11800, -200, 4100, 0.74),
        (3, 79, -3.00, 11500, -300, 3980, 0.76),
        (4, 77, -2.00, 11200, -300, 3890, 0.75),
        (5, 74, -3.00, 10800, -400, 3700, 0.73),
        (6, 73, -1.00, 10600, -200, 3650, 0.74),
        (7, 71, -2.00, 10300, -300, 3540, 0.72),
        (8, 70, -1.00, 10100, -200, 3490, 0.71)
) AS e(
    week_number,
    google_trend_score,
    google_trend_velocity,
    reddit_comment_count,
    reddit_comment_velocity,
    reddit_unique_authors,
    reddit_sentiment
)
    ON t.title_name = 'The Last of Us'
ON CONFLICT (title_id, week_number) DO NOTHING;

INSERT INTO engagement_signals (
    title_id,
    week_number,
    google_trend_score,
    google_trend_velocity,
    reddit_comment_count,
    reddit_comment_velocity,
    reddit_unique_authors,
    reddit_sentiment
)
SELECT
    t.title_id,
    e.week_number,
    e.google_trend_score,
    e.google_trend_velocity,
    e.reddit_comment_count,
    e.reddit_comment_velocity,
    e.reddit_unique_authors,
    e.reddit_sentiment
FROM titles t
JOIN (
    VALUES
        (1, 100, 0.00, 18000, 0, 6200, 0.68),
        (2, 89, -11.00, 14500, -3500, 5100, 0.65),
        (3, 70, -19.00, 9200, -5300, 3600, 0.61),
        (4, 51, -19.00, 5100, -4100, 2200, 0.58),
        (5, 35, -16.00, 2600, -2500, 1300, 0.54),
        (6, 25, -10.00, 1400, -1200, 800, 0.52),
        (7, 18, -7.00, 900, -500, 520, 0.50),
        (8, 13, -5.00, 600, -300, 390, 0.48)
) AS e(
    week_number,
    google_trend_score,
    google_trend_velocity,
    reddit_comment_count,
    reddit_comment_velocity,
    reddit_unique_authors,
    reddit_sentiment
)
    ON t.title_name = 'Wednesday'
ON CONFLICT (title_id, week_number) DO NOTHING;

INSERT INTO content_scores (title_id, critic_score, audience_score, vote_count, source)
SELECT
    t.title_id,
    s.critic_score,
    s.audience_score,
    s.vote_count,
    s.source
FROM titles t
JOIN (
    VALUES
        ('The Last of Us', 96.00, 89.00, 580000, 'Sample'),
        ('Wednesday', 72.00, 85.00, 390000, 'Sample'),
        ('Glass Onion', 91.00, 92.00, 420000, 'Sample')
) AS s(title_name, critic_score, audience_score, vote_count, source)
    ON t.title_name = s.title_name
ON CONFLICT (title_id, source) DO NOTHING;

INSERT INTO retention_scores (
    title_id,
    retention_score,
    curve_type,
    confidence_band,
    model_version
)
SELECT
    t.title_id,
    r.retention_score,
    r.curve_type,
    r.confidence_band,
    'manual_sample_v1'
FROM titles t
JOIN (
    VALUES
        ('The Last of Us', 86.00, 'appointment', 'medium'),
        ('Wednesday', 48.00, 'spike-and-drop', 'medium')
) AS r(title_name, retention_score, curve_type, confidence_band)
    ON t.title_name = r.title_name
ON CONFLICT (title_id, model_version) DO NOTHING;
