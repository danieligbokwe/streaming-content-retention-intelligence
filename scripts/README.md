# Scripts Folder

This folder will hold the Python code for Phase 1.

## `ingest/`

Scripts that load external data into the project.

Example:

- download Netflix data
- read IMDb data dumps
- pull Google Trends data
- pull Reddit data

Current script:

- `ingest/load_imdb_staging.py` loads `data/raw/title.basics.tsv.gz` and `data/raw/title.ratings.tsv.gz` into PostgreSQL staging tables. It also records a run in `streaming.pipeline_runs`.
- `ingest/load_netflix_staging.py` loads Netflix `What We Watched` or Weekly Top 10 CSV/TSV files into PostgreSQL staging tables.

## `transform/`

Scripts that clean, reshape, match, or enrich data.

Example:

- standardize title names
- match Netflix titles to IMDb titles
- calculate week numbers

Current SQL transform steps:

- `sql/08_prepare_netflix_global_lists_import.sql` creates the text holding table for the Excel-exported Netflix Global Lists CSV.
- `sql/09_transform_netflix_global_lists_import.sql` converts the imported Netflix CSV rows into weekly Netflix staging.
- `sql/10_match_netflix_titles_to_imdb.sql` matches Netflix staging rows to IMDb-backed `streaming.titles`.
- `sql/11_load_netflix_weekly_viewership.sql` loads matched Netflix Weekly Top 10 rows into the weekly retention tables.
- `sql/13_netflix_retention_diagnostics.sql` produces early Netflix retention leaderboards and genre diagnostics.

## `validation/`

Scripts that check whether the database load worked correctly.

Example:

- row counts
- missing values
- duplicate checks
- known-title spot checks

Current script:

- `validation/validate_phase1_database.py` checks row counts and core referential/data-quality rules for the Phase 1 schema.
