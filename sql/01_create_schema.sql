-- Phase 1: Data Infrastructure
-- Streaming Content Retention Intelligence Platform
-- Scope: title-level retention intelligence using public data.
-- Run this file in DBeaver against your PostgreSQL database.

CREATE SCHEMA IF NOT EXISTS streaming;
SET search_path TO streaming;

CREATE TABLE IF NOT EXISTS platforms (
    platform_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    platform_name VARCHAR(80) NOT NULL UNIQUE,
    platform_region VARCHAR(80),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS pipeline_runs (
    pipeline_run_id UUID PRIMARY KEY,
    run_name VARCHAR(120) NOT NULL,
    run_status VARCHAR(30) NOT NULL CHECK (
        run_status IN ('started', 'completed', 'failed')
    ),
    started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMPTZ,
    notes TEXT,
    CHECK (completed_at IS NULL OR completed_at >= started_at)
);

CREATE TABLE IF NOT EXISTS titles (
    title_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title_name VARCHAR(255) NOT NULL,
    platform_id BIGINT REFERENCES platforms(platform_id),
    genre VARCHAR(120),
    format VARCHAR(60),
    episode_count INTEGER CHECK (episode_count IS NULL OR episode_count >= 0),
    avg_runtime_minutes INTEGER CHECK (avg_runtime_minutes IS NULL OR avg_runtime_minutes > 0),
    premiere_date DATE,
    imdb_title_id VARCHAR(20) UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS title_week_index (
    title_id BIGINT NOT NULL REFERENCES titles(title_id),
    week_number INTEGER NOT NULL CHECK (week_number > 0),
    days_since_premiere INTEGER NOT NULL CHECK (days_since_premiere >= 0),
    week_start_date DATE,
    PRIMARY KEY (title_id, week_number)
);

CREATE TABLE IF NOT EXISTS viewership_timelines (
    viewership_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title_id BIGINT NOT NULL,
    week_number INTEGER NOT NULL CHECK (week_number > 0),
    hours_viewed NUMERIC(14, 2) CHECK (hours_viewed IS NULL OR hours_viewed >= 0),
    weekly_rank INTEGER CHECK (weekly_rank IS NULL OR weekly_rank > 0),
    source VARCHAR(80) NOT NULL DEFAULT 'Netflix What We Watched',
    pipeline_run_id UUID REFERENCES pipeline_runs(pipeline_run_id),
    FOREIGN KEY (title_id, week_number)
        REFERENCES title_week_index(title_id, week_number),
    UNIQUE (title_id, week_number, source)
);

CREATE TABLE IF NOT EXISTS engagement_signals (
    signal_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title_id BIGINT NOT NULL,
    week_number INTEGER NOT NULL CHECK (week_number > 0),
    google_trend_score INTEGER CHECK (google_trend_score BETWEEN 0 AND 100),
    google_trend_velocity NUMERIC(8, 2),
    reddit_comment_count INTEGER CHECK (reddit_comment_count IS NULL OR reddit_comment_count >= 0),
    reddit_comment_velocity INTEGER,
    reddit_unique_authors INTEGER CHECK (reddit_unique_authors IS NULL OR reddit_unique_authors >= 0),
    reddit_sentiment NUMERIC(5, 2) CHECK (reddit_sentiment BETWEEN -1 AND 1),
    pipeline_run_id UUID REFERENCES pipeline_runs(pipeline_run_id),
    collected_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (title_id, week_number)
        REFERENCES title_week_index(title_id, week_number),
    UNIQUE (title_id, week_number)
);

CREATE TABLE IF NOT EXISTS content_scores (
    content_score_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title_id BIGINT NOT NULL REFERENCES titles(title_id),
    critic_score NUMERIC(5, 2) CHECK (critic_score BETWEEN 0 AND 100),
    audience_score NUMERIC(5, 2) CHECK (audience_score BETWEEN 0 AND 100),
    score_gap NUMERIC(6, 2) GENERATED ALWAYS AS (critic_score - audience_score) STORED,
    vote_count INTEGER CHECK (vote_count IS NULL OR vote_count >= 0),
    source VARCHAR(80) NOT NULL,
    pipeline_run_id UUID REFERENCES pipeline_runs(pipeline_run_id),
    collected_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (title_id, source)
);

CREATE TABLE IF NOT EXISTS retention_scores (
    retention_score_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title_id BIGINT NOT NULL REFERENCES titles(title_id),
    retention_score NUMERIC(5, 2) NOT NULL CHECK (retention_score BETWEEN 0 AND 100),
    curve_type VARCHAR(40) NOT NULL CHECK (
        curve_type IN ('spike-and-drop', 'slow burn', 'appointment', 'long tail')
    ),
    confidence_band VARCHAR(40),
    model_version VARCHAR(40) NOT NULL,
    pipeline_run_id UUID REFERENCES pipeline_runs(pipeline_run_id),
    computed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (title_id, model_version)
);

CREATE INDEX IF NOT EXISTS idx_titles_platform
    ON titles(platform_id);

CREATE INDEX IF NOT EXISTS idx_titles_genre
    ON titles(genre);

CREATE INDEX IF NOT EXISTS idx_title_week_index_title_week
    ON title_week_index(title_id, week_number);

CREATE INDEX IF NOT EXISTS idx_viewership_timelines_title_week
    ON viewership_timelines(title_id, week_number);

CREATE INDEX IF NOT EXISTS idx_engagement_signals_title_week
    ON engagement_signals(title_id, week_number);

CREATE INDEX IF NOT EXISTS idx_retention_scores_title
    ON retention_scores(title_id);
