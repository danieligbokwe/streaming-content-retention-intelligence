-- Phase 1: Netflix Staging Tables
--
-- These tables separate two different Netflix sources:
-- 1. What We Watched: broad half-year engagement coverage.
-- 2. Weekly Top 10: true week-by-week viewership data.

CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS streaming;

CREATE TABLE IF NOT EXISTS staging.netflix_engagement_report_raw (
    netflix_engagement_raw_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    report_period VARCHAR(40) NOT NULL,
    title_name TEXT NOT NULL,
    title_type TEXT,
    hours_viewed_text TEXT,
    runtime_text TEXT,
    views_text TEXT,
    global_availability_text TEXT,
    release_date_text TEXT,
    source_file TEXT,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_netflix_engagement_report_raw_title
    ON staging.netflix_engagement_report_raw(title_name);

CREATE INDEX IF NOT EXISTS idx_netflix_engagement_report_raw_period
    ON staging.netflix_engagement_report_raw(report_period);

CREATE TABLE IF NOT EXISTS staging.netflix_weekly_top10_raw (
    netflix_weekly_raw_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    week_start_date DATE NOT NULL,
    week_end_date DATE,
    category TEXT,
    weekly_rank_text TEXT,
    title_name TEXT NOT NULL,
    hours_viewed_text TEXT,
    runtime_text TEXT,
    views_text TEXT,
    weeks_in_top10_text TEXT,
    source_file TEXT,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_netflix_weekly_top10_raw_title
    ON staging.netflix_weekly_top10_raw(title_name);

CREATE INDEX IF NOT EXISTS idx_netflix_weekly_top10_raw_week
    ON staging.netflix_weekly_top10_raw(week_start_date);

CREATE TABLE IF NOT EXISTS streaming.title_platform_observations (
    title_platform_observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title_id BIGINT NOT NULL REFERENCES streaming.titles(title_id),
    platform_id BIGINT NOT NULL REFERENCES streaming.platforms(platform_id),
    raw_title_name TEXT NOT NULL,
    source VARCHAR(120) NOT NULL,
    source_period VARCHAR(40),
    match_method VARCHAR(80) NOT NULL,
    match_confidence NUMERIC(4, 2) NOT NULL CHECK (
        match_confidence >= 0
        AND match_confidence <= 1
    ),
    observed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (title_id, platform_id, source, source_period)
);

CREATE INDEX IF NOT EXISTS idx_title_platform_observations_title
    ON streaming.title_platform_observations(title_id);

CREATE INDEX IF NOT EXISTS idx_title_platform_observations_platform
    ON streaming.title_platform_observations(platform_id);
