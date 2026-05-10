# Data Folder

This folder stores project datasets.

## `raw/`

Put original downloaded files here.

Examples:

- Netflix "What We Watched" files
- IMDb `.tsv.gz` data dumps
- raw Google Trends exports
- raw Reddit API pulls

Do not edit raw files manually.

## `processed/`

Put cleaned or transformed files here.

These files are outputs from Python scripts and can be recreated from `raw/`.

## Rule Of Thumb

If a file came directly from a public source, it belongs in `raw/`.

If our code changed, filtered, cleaned, or joined it, it belongs in `processed/`.

## First Real Data Sources

Start with IMDb:

- `title.basics.tsv.gz`
- `title.ratings.tsv.gz`

Official source:

https://developer.imdb.com/non-commercial-datasets/

Download the files into `data/raw/` without renaming them yet.

Then add Netflix public viewership data:

- Netflix `What We Watched` engagement reports for broad half-year title demand.
- Netflix Weekly Top 10 data for true weekly viewership timelines.

Keep the original downloaded files in `data/raw/`. If we convert Excel/PDF files into CSVs, put those converted CSVs in `data/processed/` because they are derived from the original files.
