-- Phase 1: Staging Tables
-- These tables hold raw source-shaped data before transformation.

CREATE SCHEMA IF NOT EXISTS staging;
SET search_path TO staging;

CREATE TABLE IF NOT EXISTS imdb_title_basics_raw (
    tconst TEXT PRIMARY KEY,
    title_type TEXT,
    primary_title TEXT,
    original_title TEXT,
    is_adult TEXT,
    start_year TEXT,
    end_year TEXT,
    runtime_minutes TEXT,
    genres TEXT,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS imdb_title_ratings_raw (
    tconst TEXT PRIMARY KEY,
    average_rating TEXT,
    num_votes TEXT,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_imdb_title_basics_raw_title_type
    ON imdb_title_basics_raw(title_type);

CREATE INDEX IF NOT EXISTS idx_imdb_title_basics_raw_primary_title
    ON imdb_title_basics_raw(primary_title);
