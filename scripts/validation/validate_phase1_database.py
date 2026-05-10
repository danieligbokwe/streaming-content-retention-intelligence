"""
Run Phase 1 database validation checks.

This script uses psql so it works with the same local PostgreSQL setup as the
IMDb ingestion script. It exits with a non-zero code if any validation check
finds issues.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path


PSQL_CANDIDATES = [
    Path(r"C:\Program Files\PostgreSQL\18\bin\psql.exe"),
    Path(r"C:\Program Files\PostgreSQL\18\pgAdmin 4\runtime\psql.exe"),
]


VALIDATION_SQL = """
WITH validation_checks AS (
    SELECT
        'titles_have_names' AS check_name,
        COUNT(*) AS issue_count
    FROM streaming.titles
    WHERE title_name IS NULL
        OR BTRIM(title_name) = ''

    UNION ALL

    SELECT
        'imdb_title_ids_are_unique',
        COUNT(*) AS issue_count
    FROM (
        SELECT imdb_title_id
        FROM streaming.titles
        WHERE imdb_title_id IS NOT NULL
        GROUP BY imdb_title_id
        HAVING COUNT(*) > 1
    ) duplicates

    UNION ALL

    SELECT
        'viewership_weeks_have_index_rows',
        COUNT(*) AS issue_count
    FROM streaming.viewership_timelines vt
    LEFT JOIN streaming.title_week_index tw
        ON vt.title_id = tw.title_id
        AND vt.week_number = tw.week_number
    WHERE tw.title_id IS NULL

    UNION ALL

    SELECT
        'engagement_weeks_have_index_rows',
        COUNT(*) AS issue_count
    FROM streaming.engagement_signals es
    LEFT JOIN streaming.title_week_index tw
        ON es.title_id = tw.title_id
        AND es.week_number = tw.week_number
    WHERE tw.title_id IS NULL

    UNION ALL

    SELECT
        'content_scores_have_valid_source',
        COUNT(*) AS issue_count
    FROM streaming.content_scores
    WHERE source IS NULL
        OR BTRIM(source) = ''

    UNION ALL

    SELECT
        'retention_scores_have_model_version',
        COUNT(*) AS issue_count
    FROM streaming.retention_scores
    WHERE model_version IS NULL
        OR BTRIM(model_version) = ''

    UNION ALL

    SELECT
        'pipeline_runs_have_valid_status_dates',
        COUNT(*) AS issue_count
    FROM streaming.pipeline_runs
    WHERE completed_at IS NOT NULL
        AND completed_at < started_at
)
SELECT
    check_name,
    issue_count
FROM validation_checks
ORDER BY check_name;
"""


ROW_COUNT_SQL = """
SELECT 'streaming.platforms' AS table_name, COUNT(*) AS row_count FROM streaming.platforms
UNION ALL
SELECT 'streaming.titles', COUNT(*) FROM streaming.titles
UNION ALL
SELECT 'streaming.title_week_index', COUNT(*) FROM streaming.title_week_index
UNION ALL
SELECT 'streaming.viewership_timelines', COUNT(*) FROM streaming.viewership_timelines
UNION ALL
SELECT 'streaming.engagement_signals', COUNT(*) FROM streaming.engagement_signals
UNION ALL
SELECT 'streaming.content_scores', COUNT(*) FROM streaming.content_scores
UNION ALL
SELECT 'streaming.retention_scores', COUNT(*) FROM streaming.retention_scores
UNION ALL
SELECT 'streaming.pipeline_runs', COUNT(*) FROM streaming.pipeline_runs
ORDER BY table_name;
"""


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


def run_psql(psql: Path, args: argparse.Namespace, sql: str) -> str:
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
        "--tuples-only",
        "--no-align",
        "--field-separator",
        "|",
        "--command",
        sql,
    ]

    result = subprocess.run(command, check=True, capture_output=True, text=True)
    return result.stdout.strip()


def print_table(title: str, rows: list[list[str]]) -> None:
    print(f"\n{title}")
    print("-" * len(title))
    for row in rows:
        print(" | ".join(row))


def parse_rows(output: str) -> list[list[str]]:
    if not output:
        return []
    return [line.split("|") for line in output.splitlines()]


def main() -> None:
    parser = argparse.ArgumentParser(description="Validate the Phase 1 PostgreSQL database.")
    parser.add_argument("--database", default="streaming_retention")
    parser.add_argument("--host", default="localhost")
    parser.add_argument("--port", default=5432, type=int)
    parser.add_argument("--user", default="postgres")
    args = parser.parse_args()

    try:
        psql = find_psql()
        print(f"Using psql: {psql}")

        row_counts = parse_rows(run_psql(psql, args, ROW_COUNT_SQL))
        checks = parse_rows(run_psql(psql, args, VALIDATION_SQL))

        print_table("Row counts", row_counts)
        print_table("Validation checks", [[name, "PASS" if int(count) == 0 else "FAIL", count] for name, count in checks])

        failed_checks = [(name, int(count)) for name, count in checks if int(count) > 0]
        if failed_checks:
            print("\nValidation failed:", file=sys.stderr)
            for name, count in failed_checks:
                print(f"- {name}: {count} issue(s)", file=sys.stderr)
            raise SystemExit(1)

        print("\nValidation passed.")
    except subprocess.CalledProcessError as error:
        print(f"Validation command failed with exit code {error.returncode}.", file=sys.stderr)
        if error.stderr:
            print(error.stderr, file=sys.stderr)
        raise SystemExit(error.returncode) from error
    except Exception as error:
        print(f"Validation failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
