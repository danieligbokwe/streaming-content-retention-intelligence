-- Phase 1: Prepare Netflix Global Lists Import
--
-- Run this before using DBeaver's import wizard.
-- It creates a text-only holding table that matches the CSV exported from Excel.

CREATE SCHEMA IF NOT EXISTS staging;

DROP TABLE IF EXISTS staging.netflix_global_lists_import;

CREATE TABLE staging.netflix_global_lists_import (
    week TEXT,
    category TEXT,
    weekly_rank TEXT,
    show_title TEXT,
    season_title TEXT,
    weekly_hours_viewed TEXT,
    runtime TEXT,
    weekly_views TEXT,
    cumulative_weeks_in_top_10 TEXT
);
