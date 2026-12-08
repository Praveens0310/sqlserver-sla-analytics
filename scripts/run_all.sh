#!/usr/bin/env bash
# Run the full SQL Server SLA Analytics build, in order.
# Usage:
#   SA_PASSWORD='YourStrong!Passw0rd' ./scripts/run_all.sh
#   (or export MSSQL_SA_PASSWORD; defaults to the one set at install time)
# Requires: sqlcmd (mssql-tools18) on PATH, SQL Server running on localhost.
set -euo pipefail

SERVER="${MSSQL_SERVER:-localhost}"
USER="${MSSQL_USER:-sa}"
PASSWORD="${SA_PASSWORD:-${MSSQL_SA_PASSWORD:-}}"
# DataDir override: BULK INSERT runs as the mssql service account, so if the
# repo lives under a home directory that account cannot read, copy data/ to a
# readable folder and set DATA_DIR to it (trailing slash required).
DATA_DIR="${DATA_DIR:-"$(cd "$(dirname "$0")/../data" && pwd)/"}"

if [ -z "$PASSWORD" ]; then
  echo "Set SA_PASSWORD (or MSSQL_SA_PASSWORD) first." >&2
  exit 1
fi

SQL_DIR="$(cd "$(dirname "$0")/../sql" && pwd)"
run() {
  echo "--- $1"
  sqlcmd -S "$SERVER" -U "$USER" -P "$PASSWORD" -C -v DataDir="$DATA_DIR" -i "$SQL_DIR/$1"
}

run 01_create_database_schema.sql
run 02_load_data.sql
run 03_views.sql
run 04_stored_procedures.sql
run 05_indexes.sql
run 06_verification.sql

echo "Done. All checks above should read PASS."
