"""
Load Netflix public viewership files into PostgreSQL staging tables.

Supported source types:
- engagement: Netflix What We Watched half-year engagement reports.
- weekly: Netflix Weekly Top 10 global weekly files.

The script accepts CSV or TSV files and maps common Netflix/export column names
into the project staging schema.
"""

from __future__ import annotations

import argparse
import csv
import io
import re
import shutil
import subprocess
import sys
from pathlib import Path


PSQL_CANDIDATES = [
    Path(r"C:\Program Files\PostgreSQL\18\bin\psql.exe"),
    Path(r"C:\Program Files\PostgreSQL\18\pgAdmin 4\runtime\psql.exe"),
]


ENGAGEMENT_COLUMNS = [
    "report_period",
    "title_name",
    "title_type",
    "hours_viewed_text",
    "runtime_text",
    "views_text",
    "global_availability_text",
    "release_date_text",
    "source_file",
]


WEEKLY_COLUMNS = [
    "week_start_date",
    "week_end_date",
    "category",
    "weekly_rank_text",
    "title_name",
    "hours_viewed_text",
    "runtime_text",
    "views_text",
    "weeks_in_top10_text",
    "source_file",
]


HEADER_ALIASES = {
    "title_name": [
        "title",
        "title_name",
        "show_title",
        "season_title",
        "name",
    ],
    "title_type": [
        "title_type",
        "type",
        "content_type",
        "program_type",
    ],
    "hours_viewed_text": [
        "hours_viewed",
        "weekly_hours_viewed",
        "hours_viewed_text",
        "hours",
    ],
    "runtime_text": [
        "runtime",
        "runtime_text",
        "duration",
    ],
    "views_text": [
        "views",
        "weekly_views",
        "views_text",
    ],
    "global_availability_text": [
        "available_globally",
        "global_availability",
        "global_availability_text",
        "availability",
    ],
    "release_date_text": [
        "release_date",
        "release_date_text",
        "premiere_date",
    ],
    "week_start_date": [
        "week",
        "week_start",
        "week_start_date",
        "start_date",
    ],
    "week_end_date": [
        "week_end",
        "week_end_date",
        "end_date",
    ],
    "category": [
        "category",
        "list",
    ],
    "weekly_rank_text": [
        "weekly_rank",
        "rank",
        "weekly_rank_text",
    ],
    "weeks_in_top10_text": [
        "cumulative_weeks_in_top_10",
        "weeks_in_top_10",
        "weeks_in_top10",
        "weeks_in_top10_text",
    ],
}


def normalize_header(value: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", value.strip().lower()).strip("_")


def find_psql() -> Path:
    path_from_env = shutil.which("psql")
    if path_from_env:
        return Path(path_from_env)

    for candidate in PSQL_CANDIDATES:
        if candidate.exists():
            return candidate

    raise FileNotFoundError(
        "Could not find psql.exe. Install PostgreSQL command line tools or add psql to PATH."
    )


def sniff_dialect(path: Path) -> csv.Dialect:
    sample = path.read_text(encoding="utf-8-sig", errors="replace")[:4096]
    try:
        return csv.Sniffer().sniff(sample, delimiters=",\t")
    except csv.Error:
        return csv.excel_tab if path.suffix.lower() == ".tsv" else csv.excel


def build_header_map(fieldnames: list[str]) -> dict[str, str]:
    normalized_to_original = {normalize_header(header): header for header in fieldnames}
    header_map: dict[str, str] = {}

    for target_column, aliases in HEADER_ALIASES.items():
        for alias in aliases:
            if alias in normalized_to_original:
                header_map[target_column] = normalized_to_original[alias]
                break

    return header_map


def get_value(row: dict[str, str], header_map: dict[str, str], target_column: str) -> str:
    source_column = header_map.get(target_column)
    if not source_column:
        return ""
    return row.get(source_column, "").strip()


def clean_week_date(value: str) -> str:
    value = value.strip()
    if not value:
        return ""

    # Netflix historical Top 10 exports often use strings like "2021-07-04".
    # Keep ISO dates as-is and let PostgreSQL validate anything unexpected.
    return value[:10]


def clean_title_name(value: str) -> str:
    value = value.strip()
    value = re.sub(r"\s+", " ", value)
    return value


def choose_weekly_title_name(row: dict[str, str], header_map: dict[str, str]) -> str:
    show_title = clean_title_name(get_value(row, header_map, "title_name"))
    season_title = clean_title_name(row.get("season_title", "").strip())

    if season_title and season_title.upper() != "N/A":
        return season_title

    return show_title


def rows_for_engagement(
    path: Path,
    report_period: str,
) -> tuple[list[str], list[list[str]]]:
    dialect = sniff_dialect(path)
    rows: list[list[str]] = []

    with path.open("r", encoding="utf-8-sig", errors="replace", newline="") as file:
        reader = csv.DictReader(file, dialect=dialect)
        if not reader.fieldnames:
            raise ValueError(f"No header row found in {path}.")

        header_map = build_header_map(reader.fieldnames)
        if "title_name" not in header_map:
            raise ValueError("Could not find a title column in the engagement file.")

        for row in reader:
            title_name = clean_title_name(get_value(row, header_map, "title_name"))
            if not title_name:
                continue

            rows.append(
                [
                    report_period,
                    title_name,
                    get_value(row, header_map, "title_type"),
                    get_value(row, header_map, "hours_viewed_text"),
                    get_value(row, header_map, "runtime_text"),
                    get_value(row, header_map, "views_text"),
                    get_value(row, header_map, "global_availability_text"),
                    get_value(row, header_map, "release_date_text"),
                    path.name,
                ]
            )

    return ENGAGEMENT_COLUMNS, rows


def rows_for_weekly(path: Path) -> tuple[list[str], list[list[str]]]:
    dialect = sniff_dialect(path)
    rows: list[list[str]] = []

    with path.open("r", encoding="utf-8-sig", errors="replace", newline="") as file:
        reader = csv.DictReader(file, dialect=dialect)
        if not reader.fieldnames:
            raise ValueError(f"No header row found in {path}.")

        header_map = build_header_map(reader.fieldnames)
        required_columns = ["week_start_date", "title_name"]
        missing = [column for column in required_columns if column not in header_map]
        if missing:
            raise ValueError(f"Missing required weekly column(s): {', '.join(missing)}")

        for row in reader:
            title_name = choose_weekly_title_name(row, header_map)
            week_start_date = clean_week_date(get_value(row, header_map, "week_start_date"))
            if not title_name or not week_start_date:
                continue

            rows.append(
                [
                    week_start_date,
                    clean_week_date(get_value(row, header_map, "week_end_date")),
                    get_value(row, header_map, "category"),
                    get_value(row, header_map, "weekly_rank_text"),
                    title_name,
                    get_value(row, header_map, "hours_viewed_text"),
                    get_value(row, header_map, "runtime_text"),
                    get_value(row, header_map, "views_text"),
                    get_value(row, header_map, "weeks_in_top10_text"),
                    path.name,
                ]
            )

    return WEEKLY_COLUMNS, rows


def copy_rows(
    psql: Path,
    args: argparse.Namespace,
    table: str,
    columns: list[str],
    rows: list[list[str]],
) -> None:
    if not rows:
        print("No rows to load.")
        return

    copy_sql = (
        f"COPY {table} ({', '.join(columns)}) "
        "FROM STDIN WITH (FORMAT csv, HEADER false, NULL '')"
    )
    command = [
        str(psql),
        "--host",
        args.host,
        "--port",
        str(args.port),
        "--username",
        args.user,
        "--dbname",
        args.database,
        "--set",
        "ON_ERROR_STOP=1",
        "--command",
        copy_sql,
    ]

    buffer = io.StringIO()
    writer = csv.writer(buffer, lineterminator="\n")
    writer.writerows(rows)
    buffer.seek(0)

    subprocess.run(command, check=True, input=buffer.read(), text=True)
    print(f"Loaded {len(rows)} row(s) into {table}.")


def truncate_table(psql: Path, args: argparse.Namespace, table: str) -> None:
    command = [
        str(psql),
        "--host",
        args.host,
        "--port",
        str(args.port),
        "--username",
        args.user,
        "--dbname",
        args.database,
        "--set",
        "ON_ERROR_STOP=1",
        "--command",
        f"TRUNCATE TABLE {table};",
    ]
    subprocess.run(command, check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Load Netflix public files into staging tables.")
    parser.add_argument("source_type", choices=["engagement", "weekly"])
    parser.add_argument("file", type=Path)
    parser.add_argument("--database", default="streaming_retention")
    parser.add_argument("--host", default="localhost")
    parser.add_argument("--port", default=5432, type=int)
    parser.add_argument("--user", default="postgres")
    parser.add_argument(
        "--report-period",
        help="Required for engagement files, for example 2024-H2.",
    )
    parser.add_argument(
        "--truncate",
        action="store_true",
        help="Delete existing rows from the target Netflix staging table before loading.",
    )
    args = parser.parse_args()

    try:
        if not args.file.exists():
            raise FileNotFoundError(f"File not found: {args.file}")

        if args.source_type == "engagement":
            if not args.report_period:
                raise ValueError("--report-period is required for engagement files.")
            table = "staging.netflix_engagement_report_raw"
            columns, rows = rows_for_engagement(args.file, args.report_period)
        else:
            table = "staging.netflix_weekly_top10_raw"
            columns, rows = rows_for_weekly(args.file)

        psql = find_psql()
        print(f"Using psql: {psql}")

        if args.truncate:
            truncate_table(psql, args, table)

        copy_rows(psql, args, table, columns, rows)
    except subprocess.CalledProcessError as error:
        print(f"Load failed with exit code {error.returncode}.", file=sys.stderr)
        raise SystemExit(error.returncode) from error
    except Exception as error:
        print(f"Load failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
