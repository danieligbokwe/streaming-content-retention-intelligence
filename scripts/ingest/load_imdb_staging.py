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
import uuid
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


def sql_literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def start_pipeline_run(psql: Path, args: argparse.Namespace) -> uuid.UUID:
    pipeline_run_id = uuid.uuid4()
    run_name = sql_literal(args.run_name)
    notes = sql_literal("Loading IMDb raw TSV files into staging tables.")

    run_sql(
        psql,
        args,
        f"""
        INSERT INTO streaming.pipeline_runs (
            pipeline_run_id,
            run_name,
            run_status,
            notes
        )
        VALUES (
            '{pipeline_run_id}',
            {run_name},
            'started',
            {notes}
        );
        """,
    )
    print(f"Started pipeline run: {pipeline_run_id}")
    return pipeline_run_id


def finish_pipeline_run(
    psql: Path,
    args: argparse.Namespace,
    pipeline_run_id: uuid.UUID,
    status: str,
    notes: str,
) -> None:
    run_sql(
        psql,
        args,
        f"""
        UPDATE streaming.pipeline_runs
        SET
            run_status = '{status}',
            completed_at = CURRENT_TIMESTAMP,
            notes = {sql_literal(notes)}
        WHERE pipeline_run_id = '{pipeline_run_id}';
        """,
    )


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
    parser.add_argument(
        "--run-name",
        default="load_imdb_staging",
        help="Pipeline run name recorded in streaming.pipeline_runs.",
    )
    args = parser.parse_args()

    psql: Path | None = None
    pipeline_run_id: uuid.UUID | None = None

    try:
        psql = find_psql()
        print(f"Using psql: {psql}")
        pipeline_run_id = start_pipeline_run(psql, args)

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

        finish_pipeline_run(
            psql,
            args,
            pipeline_run_id,
            "completed",
            "IMDb staging load completed successfully.",
        )
    except subprocess.CalledProcessError as error:
        if psql is not None and pipeline_run_id is not None:
            try:
                finish_pipeline_run(
                    psql,
                    args,
                    pipeline_run_id,
                    "failed",
                    f"IMDb staging load failed with exit code {error.returncode}.",
                )
            except Exception:
                pass
        print(f"Command failed with exit code {error.returncode}.", file=sys.stderr)
        print("Check your database name, username, password, and staging tables.", file=sys.stderr)
        raise SystemExit(error.returncode) from error
    except Exception as error:
        if psql is not None and pipeline_run_id is not None:
            try:
                finish_pipeline_run(
                    psql,
                    args,
                    pipeline_run_id,
                    "failed",
                    f"IMDb staging load failed: {error}",
                )
            except Exception:
                pass
        print(f"Load failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
