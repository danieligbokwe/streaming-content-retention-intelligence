"""
Load IMDb raw TSV files into PostgreSQL staging tables.

This script reads the .tsv.gz files from data/raw/ and streams them into
PostgreSQL through psql COPY. It does not unzip the large IMDb files to disk.
"""

from __future__ import annotations

import argparse
import gzip
import shutil
import subprocess
import sys
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[2]
RAW_DIR = PROJECT_ROOT / "data" / "raw"

PSQL_CANDIDATES = [
    Path(r"C:\Program Files\PostgreSQL\18\bin\psql.exe"),
    Path(r"C:\Program Files\PostgreSQL\18\pgAdmin 4\runtime\psql.exe"),
]


LOAD_TARGETS = [
    {
        "file": "title.basics.tsv.gz",
        "table": "staging.imdb_title_basics_raw",
        "columns": [
            "tconst",
            "title_type",
            "primary_title",
            "original_title",
            "is_adult",
            "start_year",
            "end_year",
            "runtime_minutes",
            "genres",
        ],
    },
    {
        "file": "title.ratings.tsv.gz",
        "table": "staging.imdb_title_ratings_raw",
        "columns": [
            "tconst",
            "average_rating",
            "num_votes",
        ],
    },
]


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


def run_sql(psql: Path, args: argparse.Namespace, sql: str) -> None:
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
        sql,
    ]

    subprocess.run(command, check=True)


def copy_gzip_tsv(psql: Path, args: argparse.Namespace, target: dict[str, object]) -> None:
    raw_path = RAW_DIR / str(target["file"])
    if not raw_path.exists():
        raise FileNotFoundError(f"Missing raw file: {raw_path}")

    table = str(target["table"])
    columns = ", ".join(str(column) for column in target["columns"])
    copy_sql = (
        f"COPY {table} ({columns}) "
        "FROM STDIN WITH (FORMAT csv, HEADER true, DELIMITER E'\\t', NULL '\\N', QUOTE E'\\b')"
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

    print(f"Loading {raw_path.name} into {table}...")
    with gzip.open(raw_path, "rt", encoding="utf-8", newline="") as file:
        process = subprocess.Popen(
            command,
            stdin=subprocess.PIPE,
            text=True,
            encoding="utf-8",
        )

        assert process.stdin is not None
        try:
            for chunk in iter(lambda: file.read(1024 * 1024), ""):
                process.stdin.write(chunk)
        except BrokenPipeError:
            pass
        finally:
            process.stdin.close()

        return_code = process.wait()
        if return_code != 0:
            raise subprocess.CalledProcessError(return_code, command)
    print(f"Loaded {raw_path.name}.")


def main() -> None:
    parser = argparse.ArgumentParser(description="Load IMDb raw files into staging tables.")
    parser.add_argument("--database", default="streaming_retention")
    parser.add_argument("--host", default="localhost")
    parser.add_argument("--port", default=5432, type=int)
    parser.add_argument("--user", default="postgres")
    parser.add_argument(
        "--truncate",
        action="store_true",
        help="Delete existing IMDb staging rows before loading.",
    )
    args = parser.parse_args()

    try:
        psql = find_psql()
        print(f"Using psql: {psql}")

        if args.truncate:
            run_sql(
                psql,
                args,
                """
                TRUNCATE TABLE
                    staging.imdb_title_ratings_raw,
                    staging.imdb_title_basics_raw;
                """,
            )

        for target in LOAD_TARGETS:
            copy_gzip_tsv(psql, args, target)

        run_sql(
            psql,
            args,
            """
            SELECT
                'imdb_title_basics_raw' AS table_name,
                COUNT(*) AS row_count
            FROM staging.imdb_title_basics_raw
            UNION ALL
            SELECT
                'imdb_title_ratings_raw' AS table_name,
                COUNT(*) AS row_count
            FROM staging.imdb_title_ratings_raw;
            """,
        )
    except subprocess.CalledProcessError as error:
        print(f"Command failed with exit code {error.returncode}.", file=sys.stderr)
        print("Check your database name, username, password, and staging tables.", file=sys.stderr)
        raise SystemExit(error.returncode) from error
    except Exception as error:
        print(f"Load failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
