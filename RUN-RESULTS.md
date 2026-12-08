# Run Results — SQL Server SLA Analytics

Verified 8 December 2026, on the build sandbox (Ubuntu 24.04.5 LTS, 4 vCPU,
8 GB RAM). Every number below is output from a real run, not a target.

## Environment

| Item | Observed |
|---|---|
| OS | Ubuntu 24.04.5 LTS (noble) |
| SQL Server | Microsoft SQL Server 2022 (RTM-CU27-GDR) — **16.0.4315.2** (X64) |
| Edition | **Developer Edition (64-bit)** — `MSSQL_PID=Express` was requested at setup, but the running instance reports Developer Edition; the verification ran against Developer Edition |
| Tools | `mssql-tools18` 18.7.1.1 (`sqlcmd`), `msodbcsql18` |
| Package source | `packages.microsoft.com/ubuntu/22.04/mssql-server-2022` (SQL Server 2022 is not officially supported on Ubuntu 24.04, so the 22.04 packages were used) |
| Package hash | `mssql-server_16.0.4315.2-1_amd64.deb`, SHA256 `5d95505a9c0ee50980ae6acc87d98e593c6084ac0af20559785537081810b29e`, verified against the signed `Packages` index (InRelease signature verified with `gpgv`) |

## Install notes (what it took on Ubuntu 24.04)

1. `apt` initially refused the `mssql-server-2022` repo with `NO_PUBKEY
   EB3E94ADBE1229CF` even though the key was present — the repo was installed
   by downloading the `.deb` directly and verifying its SHA256 against the
   signed Packages index instead.
2. `sqlservr` failed to start: `liblber-2.5.so.0: cannot open shared object
   file`. Fixed by installing `libldap-2.5-0` 2.5.11+dfsg-1~exp1ubuntu3 from
   Ubuntu 22.04 (SHA256 `f28638149498d6fbac35ee3f9f11ad399953b2a9ba1a47ca457dce39f091ba0b`,
   verified against the jammy Packages index).
3. The SA password set at `mssql-conf setup` did not take (logins failed with
   error 18456 state 7, "error occurred while evaluating the password").
   Reset with `sqlservr --setup --reset-sa-password` run under `systemd-run`
   (a plain shell run fails on a cgroup `memory.max` permission error in this
   sandbox); login then succeeded.
4. `BULK INSERT` runs as the `mssql` service account, which cannot read
   `/home/hatch` (mode 770). The CSVs were copied to `/var/opt/mssql/load/`
   for the verification run (`DATA_DIR=/var/opt/mssql/load/`).
5. Two genuine script bugs found and fixed during verification: `dim_date.csv`
   lists `(date, date_key, …)` while the table stores `(date_key, date, …)`
   — fixed with a `StgDimDate` staging table, since `BULK INSERT` takes no
   column list (confirmed: `Msg 102, Incorrect syntax near '('`).

## Load report (`02_load_data.sql`)

| Table | Rows loaded |
|---|---|
| DimDate | 699 |
| DimAgent | 12 |
| DimCategory | 6 |
| DimPriority | 4 |
| FactTickets | 8,200 |
| StgFactTickets (staged) | 8,200 |
| Rejected fact rows | **0** |

## Verification (`06_verification.sql`) — 13 PASS, 0 FAIL

| Check | Expected | Observed | Result |
|---|---|---|---|
| DimDate rows | 699 | 699 | PASS |
| DimAgent rows | 12 | 12 | PASS |
| DimCategory rows | 6 | 6 | PASS |
| DimPriority rows | 4 | 4 | PASS |
| FactTickets rows | 8,200 | 8,200 | PASS |
| vw_TicketDetail rows | 8,200 | 8,200 | PASS |
| Orphan date_key / agent_id / priority_id / category_id | 0 each | 0 each | PASS |
| KPI cross-check (all tickets) | 8,200 / 1,236 breached / 15.07% / 14.28 h / 2.15 h / 4.15 | 8,200 / 6,964 met / 1,236 breached / 15.07% / 14.28 h / 2.15 h / 4.15 | PASS |
| Urgent priority | 1,046 tickets / 410 breached / 39.20% | 1,046 / 410 / 39.20% | PASS |

Reference values computed independently from the source CSVs with Python
before the load (same numbers: breach 15.07%, avg resolution 14.28 h, avg
first response 2.15 h, avg CSAT 4.15, urgent 1,046 / 410).

## Stored-procedure smoke tests (from the verification run)

- `usp_SLA_Summary @FromDate='2025-01-01', @ToDate='2025-12-31'` →
  3,394 tickets, 2,894 met, 500 breached, 14.73% breach rate, 85.27%
  compliance, 14.33 h avg resolution, 2.14 h avg first response, 4.15 avg
  CSAT, 255 escalations (7.51%).
- `usp_TicketDetail @TicketId='TKT-10139'` → Priya Nair, Alpha, Medium,
  Shipping, Email, created 2025-01-01 10:12, resolved 13:55, 3.72 h, SLA Met,
  CSAT 4 — matches the first row of `fact_tickets.csv` exactly.
- `usp_BreachedTickets @PriorityId=4` → urgent breached tickets ordered by
  excess hours descending; worst is TKT-10201 (Neha Kapoor, 21.19 h vs a 4 h
  target, 17.19 h excess, Severe breach).
- `usp_AgentLeaderboard` → top compliance: Arjun Mehta 91.82% (672 tickets),
  Rahul Jain 90.04% (693), Karan Malhotra 87.35% (656).
- `usp_TicketsByAgent @AgentId=7` (Vikram Singh) → 705 tickets.

## Objects created

- Views: `vw_TicketDetail`, `vw_DailySLA`, `vw_AgentSLA`
- Procedures: `usp_SLA_Summary`, `usp_TicketsByAgent`, `usp_BreachedTickets`,
  `usp_TicketDetail`, `usp_AgentLeaderboard`
- Indexes on `FactTickets`: `IX_FactTickets_Date_SLAStatus`,
  `IX_FactTickets_Agent_Date`, `IX_FactTickets_Priority_SLAStatus`,
  `IX_FactTickets_Channel_Category`

## What was NOT verified

- The Power BI drill-through report in `DRILLTHROUGH.md` was specified, not
  executed — Power BI Desktop does not run on Linux, so no `.pbix` was built
  and the five filter-behaviour checks in that document are still to run on
  Windows.
- No scheduled refresh or row-level security was tested (needs a Power BI Pro
  licence, not held).
