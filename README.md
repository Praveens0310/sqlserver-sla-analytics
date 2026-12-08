# SQL Server SLA Analytics

T-SQL analytics over Praveen Saxena's 8,200-row customer-support SLA ticket
dataset — the same data behind the
[Power BI SLA Analytics project](https://github.com/Praveens0310/customer-support-sla-analytics-powerbi)
(27 DAX measures) and the
[Spark + Kafka ticket pipeline](https://github.com/Praveens0310/spark-kafka-ticket-pipeline).
Built as the hands-on SQL Server evidence for the Aana Solutions Business
Intelligence Analyst application (job log #203): the posting asks for SQL
Server plus dashboards with filters and drill-through, and this repo is the
SQL Server half — schema, T-SQL, views, stored procedures and indexes, all
run and verified against a real SQL Server 2022 instance. The drill-through
half is a documented design in [`DRILLTHROUGH.md`](DRILLTHROUGH.md).

## What it proves (verified, see [`RUN-RESULTS.md`](RUN-RESULTS.md))

- **SQL Server, real instance** — Microsoft SQL Server 2022 (16.0.4315.2),
  Developer Edition (64-bit), installed and run on Ubuntu 24.04; every
  script below was executed against it with `sqlcmd`.
- **Star schema** (`sql/01_create_database_schema.sql`) — `DimDate` (699 days),
  `DimAgent` (12 agents, 3 teams), `DimCategory` (6), `DimPriority` (4 levels
  with SLA targets), `FactTickets` (8,200 tickets), with foreign keys and
  check constraints.
- **BULK INSERT + staging/cleaning** (`sql/02_load_data.sql`) — CSVs load
  through staging tables (`StgDimDate`, `StgFactTickets`) with `TRY_CAST` /
  `NULLIF` cleaning; rows that fail validation are counted, not silently
  dropped. Loaded: 8,200 / 8,200 fact rows, **0 rejected**.
- **Views** (`sql/03_views.sql`) — `vw_TicketDetail` (flat, drill-through-ready,
  incl. `breach_severity` and `excess_hours`), `vw_DailySLA`, `vw_AgentSLA`.
- **Stored procedures** (`sql/04_stored_procedures.sql`) — `usp_SLA_Summary`
  (KPI cards, date-filtered), `usp_TicketsByAgent`, `usp_BreachedTickets`,
  `usp_TicketDetail`, `usp_AgentLeaderboard` (with `RANK()`).
- **Indexes** (`sql/05_indexes.sql`) — 4 nonclustered indexes matched to the
  queries the dashboard runs (date+SLA, agent+date, priority+SLA, channel+category).
- **Verification** (`sql/06_verification.sql`) — 13 checks, **13 PASS, 0 FAIL**:
  exact row counts, zero orphan FKs, KPIs cross-checked against the source
  CSVs (8,200 tickets, 1,236 breached, 15.07% breach rate, 14.28 h avg
  resolution, 2.15 h avg first response, 4.15 avg CSAT; Urgent 1,046 tickets,
  410 breached, 39.20%).

## Repo layout

```
sql/
  01_create_database_schema.sql   database + star schema + staging tables
  02_load_data.sql                BULK INSERT + cleaned load (needs $(DataDir))
  03_views.sql                    vw_TicketDetail, vw_DailySLA, vw_AgentSLA
  04_stored_procedures.sql        5 procedures (KPI + drill-through paths)
  05_indexes.sql                  4 nonclustered indexes
  06_verification.sql             13 PASS/FAIL checks + procedure smoke tests
scripts/
  run_all.sh                      runs 01–06 in order with sqlcmd
data/
  fact_tickets.csv                8,200 tickets (synthetic, seed 42)
  dim_date.csv  dim_agent.csv  dim_category.csv  dim_priority.csv
DRILLTHROUGH.md                   drill-through dashboard design (Power BI)
RUN-RESULTS.md                    install notes + full verification output
```

## Run it

```bash
# 1. SQL Server 2022 (Express or Developer) + sqlcmd (mssql-tools18)
# 2. Set the SA password and run:
SA_PASSWORD='YourStrong!Passw0rd' ./scripts/run_all.sh
#    All checks at the end should read PASS.
```

`run_all.sh` takes `MSSQL_SERVER` (default `localhost`), `MSSQL_USER`
(default `sa`) and `DATA_DIR` (default `data/`). `DATA_DIR` matters:
**BULK INSERT runs as the SQL Server service account** (`mssql` on Linux),
so if the repo sits under a home directory that account cannot read, copy
`data/` somewhere it can read and pass that path, e.g.
`DATA_DIR=/var/opt/mssql/load/ ./scripts/run_all.sh`.

## Data

Synthetic, generated with `numpy` seed 42 (`generate_data.py` in the Power BI
repo): 8,200 tickets, Jan 2025 – Nov 2026, channels Email / Chat / Phone,
priorities Low 72 h / Medium 24 h / High 8 h / Urgent 4 h SLA targets.
The story the data tells: SLA compliance collapses for Urgent tickets
(39.20% breach rate vs 15.07% overall).

## Honest limits

- **Local SQL Server only.** This repo proves T-SQL against a local instance.
  It is not a hosted database, and no connection string or credential is
  included — the SA password is yours to set at install time.
- **The drill-through dashboard is a design, not a built report.**
  [`DRILLTHROUGH.md`](DRILLTHROUGH.md) specifies the two-page Power BI report
  (summary → ticket-detail drill-through, filters, the 27 DAX measures reused)
  because Power BI Desktop does not run on Linux. No `.pbix` exists.
- **No scheduled refresh, no row-level security.** Both need Power BI Service
  with a Pro licence, which is not held. The import refreshes manually in
  Desktop. That gap stays open — it is not claimed here.
- **Ubuntu 24.04 install notes.** SQL Server 2022 is not officially supported
  on Ubuntu 24.04; the verified install used the Ubuntu 22.04 Microsoft
  packages plus the `libldap-2.5-0` package from Ubuntu 22.04 (for the missing
  `liblber-2.5.so.0`). `MSSQL_PID=Express` was requested at setup but the
  running instance reports Developer Edition — that is what was observed and
  what the verification ran against. See `RUN-RESULTS.md` for the exact steps.
