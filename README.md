# Streaming Content Retention Intelligence Platform

## What This Project Is About

This project is not about individual customers or subscription accounts.

It is about streaming titles: shows and movies.

The core business question is:

> Which titles create sustained engagement, and what should a streaming executive greenlight next?

Because we do not have private subscriber data from Netflix, HBO, Disney+, or Apple TV+, we use public signals as proxies for retention. In plain English: we look at whether attention around a title lasts over time or disappears quickly after launch.

## Phase 1 Goal

Phase 1 is the data infrastructure phase.

Our goal is to create a PostgreSQL database that can store the public data we will later analyze with Python.

The project scope calls for five main analytical tables:

- `titles`
- `viewership_timelines`
- `engagement_signals`
- `content_scores`
- `retention_scores`

We also add three support tables so the database is easier to trust later:

- `platforms`
- `title_week_index`
- `pipeline_runs`

## What Each Table Means

`platforms`

This is the clean list of streaming platforms.

Instead of typing platform names directly into every title row, we store each platform once here. That helps prevent messy duplicates like `Netflix`, `netflix`, and `Netflix US`.

`titles`

This is the main list of shows and movies. One row equals one title, such as a series, film, or special.

Example information:

- title name
- platform
- genre
- format
- episode count
- average runtime
- premiere date

`title_week_index`

This is the time backbone of the project.

Retention is measured across a title's lifecycle: week 1 after launch, week 2 after launch, week 3 after launch, and so on.

This table keeps those weeks consistent so our viewership and engagement data line up correctly.

`viewership_timelines`

This stores weekly viewing behavior for each title.

This matters because the project is about the shape of engagement over time. A title that gets huge attention in week 1 but collapses by week 3 is very different from a title that stays steady for 8 weeks.

Example information:

- title
- week number
- hours viewed
- weekly rank

`engagement_signals`

This stores public attention signals outside the streaming platform.

Since we do not have private subscriber behavior, we use signals like Google Trends and Reddit activity to estimate audience momentum.

Example information:

- Google Trends score
- Google Trends velocity
- Reddit comment count
- Reddit comment velocity
- Reddit unique authors
- Reddit sentiment

`content_scores`

This stores reception and quality signals.

These can come from IMDb, Rotten Tomatoes, Metacritic, or similar sources.

Example information:

- critic score
- audience score
- vote count
- score gap

`retention_scores`

This table stores the result of our later analysis.

It is where we save the computed retention score and curve type for each title.

It also stores `model_version`, so later we can tell which scoring logic or model produced each result.

Example curve types:

- spike-and-drop
- slow burn
- appointment
- long tail

`pipeline_runs`

This table tracks data loads and scoring runs.

Later, when Python scripts update the database, each run can get an ID. That makes it easier to answer questions like: "Which script run loaded this data?" or "Which run produced this score?"

## How To Run The Schema In DBeaver

1. Open DBeaver.
2. Connect to your PostgreSQL database.
3. Create a new database if you have not already, for example `streaming_retention`.
4. Open [sql/01_create_schema.sql](sql/01_create_schema.sql).
5. Run the full script.
6. Refresh the database navigator.
7. Look for a schema named `streaming`.

After the schema exists, you can run [sql/02_insert_sample_data.sql](sql/02_insert_sample_data.sql) to add a tiny practice dataset.

The sample data is only for learning the relationships. It is not the real project dataset.

Then run [sql/03_practice_queries.sql](sql/03_practice_queries.sql) one section at a time to see the relationships in action.

For real data ingestion, run [sql/04_create_staging_tables.sql](sql/04_create_staging_tables.sql) before loading IMDb files.

Then load the IMDb files with:

```powershell
$env:PGPASSWORD="your_postgres_password"
python scripts/ingest/load_imdb_staging.py --database streaming_retention --user postgres --truncate
```

Change `--database` or `--user` if your local PostgreSQL setup uses different names.

After IMDb staging is loaded, run [sql/05_transform_imdb_to_streaming.sql](sql/05_transform_imdb_to_streaming.sql).

That script filters IMDb down to `movie`, `tvSeries`, and `tvMiniSeries`, then loads clean records into `streaming.titles` and IMDb ratings into `streaming.content_scores`.

## Netflix Viewership Data Plan

Netflix gives us two useful but different public data sources.

`What We Watched`

This is the broad engagement report. It covers thousands of Netflix titles over a six-month reporting period. Use it to identify titles that were watched on Netflix, assign Netflix as an observed platform, and compare half-year demand.

It should not be treated as weekly retention data because the report is already aggregated across six months.

`Netflix Weekly Top 10`

This is the weekly viewership source. Use it for `viewership_timelines` because each row belongs to a specific Monday-Sunday viewing week.

To prepare the database for Netflix data, run:

```sql
sql/07_create_netflix_staging_tables.sql
```

Then load Netflix CSV or TSV files from PowerShell.

For `What We Watched`:

```powershell
$env:PGPASSWORD="your_postgres_password"
python scripts/ingest/load_netflix_staging.py engagement data/processed/netflix_what_we_watched.csv --report-period 2024-H2 --database streaming_retention --user postgres
```

For Weekly Top 10:

```powershell
$env:PGPASSWORD="your_postgres_password"
python scripts/ingest/load_netflix_staging.py weekly data/processed/netflix_weekly_top10.csv --database streaming_retention --user postgres
```

Change the file paths and `--report-period` value to match the files you downloaded.

If you downloaded Netflix `Global Lists` and saved an Excel-exported CSV as `data/processed/netflix_global_lists.csv`, prepare the import table in DBeaver:

```sql
sql/08_prepare_netflix_global_lists_import.sql
```

Then use DBeaver's import wizard to import the CSV into `staging.netflix_global_lists_import`.

After the CSV is imported, transform the text holding table into Netflix weekly staging:

```sql
sql/09_transform_netflix_global_lists_import.sql
```

After loading Netflix raw rows into the staging tables, run:

```sql
sql/10_match_netflix_titles_to_imdb.sql
```

That script conservatively assigns Netflix to titles only when a Netflix source title has a unique exact normalized match to one IMDb title.

After loading weekly Top 10 data and matching titles, run:

```sql
sql/11_load_netflix_weekly_viewership.sql
```

That script turns matched weekly Top 10 rows into `title_week_index` and `viewership_timelines` records. Because IMDb often provides only a release year, the lifecycle `week_number` is a first-pass estimate until we add better premiere dates from Netflix or another source.

Then run:

```sql
sql/12_validate_netflix_pipeline.sql
```

That script checks Netflix staging rows, matched platform observations, and weekly viewership rows.

Once validation passes, run:

```sql
sql/13_netflix_retention_diagnostics.sql
```

That script produces early executive-facing diagnostics: coverage, quality retention leaders, commercial retention leaders, long-tail titles, early curve types, and genre opportunity signals.

To check the Phase 1 database after loading or transforming data, run [sql/06_validate_phase1_database.sql](sql/06_validate_phase1_database.sql) in DBeaver.

You can also run the validation checks from PowerShell:

```powershell
$env:PGPASSWORD="your_postgres_password"
python scripts/validation/validate_phase1_database.py --database streaming_retention --user postgres
```

The validation script reports table row counts and fails if it finds broken title names, duplicate IMDb IDs, missing week-index rows, missing content score sources, missing model versions, or invalid pipeline run dates.

## Project Folders

`data/raw/`

Original downloaded datasets go here.

`data/processed/`

Cleaned or transformed outputs go here.

`scripts/ingest/`

Scripts that bring external data into the project.

`scripts/transform/`

Scripts that clean and reshape data.

`scripts/validation/`

Scripts that check whether the database load worked.

## Learning Check

After running the SQL, open DBeaver's ER diagram for the `streaming` schema.

You should see `titles` near the center. The weekly tables connect through `title_week_index`, because this project depends on comparing title behavior week by week after premiere.
