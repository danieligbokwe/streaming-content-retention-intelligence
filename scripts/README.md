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

- `ingest/load_imdb_staging.py` loads `data/raw/title.basics.tsv.gz` and `data/raw/title.ratings.tsv.gz` into PostgreSQL staging tables.

## `transform/`

Scripts that clean, reshape, match, or enrich data.

Example:

- standardize title names
- match Netflix titles to IMDb titles
- calculate week numbers

## `validation/`

Scripts that check whether the database load worked correctly.

Example:

- row counts
- missing values
- duplicate checks
- known-title spot checks
