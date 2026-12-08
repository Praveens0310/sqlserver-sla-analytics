/* ============================================================================
   02_load_data.sql — SQL Server SLA Analytics
   Loads the CSVs into the star schema:
     1. Dimensions load straight from CSV with BULK INSERT.
     2. Fact loads into staging (all text), then a cleaned INSERT...SELECT
        into FactTickets — TRY_CAST / NULLIF turn blanks into NULLs instead
        of failing the load, and rows that fail validation are reported,
        not silently dropped (see the row-count checks at the end).
   CSVs live in ../data/ relative to the repo root. Set @DataDir to the
   absolute path of that folder before running, e.g.:
     sqlcmd -S localhost -U sa -v DataDir="/home/praveen/sqlserver-sla-analytics/data/" \
            -i sql/02_load_data.sql
   (Trailing slash required.)
   ============================================================================ */

USE SLAAnalytics;
GO

SET NOCOUNT ON;
GO

/* ---------- Dimensions: direct BULK INSERT (clean, typed CSVs) -------------- */
/*  NOTE: dim_date.csv lists (date, date_key, ...) while the table stores    */
/*  (date_key, date, ...) and BULK INSERT takes no column list — so the     */
/*  date dimension is staged as text (StgDimDate) and re-ordered below.     */
/*  NOTE 2: BULK INSERT runs as the SQL Server service account (mssql), so  */
/*  the CSV folder must be readable by that account — on a locked-down home */
/*  directory, copy data/ somewhere the service account can read (e.g.      */
/*  /var/opt/mssql/load/) and pass that path as $(DataDir).                  */
TRUNCATE TABLE dbo.StgDimDate;

BULK INSERT dbo.StgDimDate
FROM '$(DataDir)dim_date.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n');

INSERT INTO dbo.DimDate (date_key, date, year, month, month_name, quarter, day, day_of_week, day_name, is_weekend)
SELECT TRY_CAST(date_key AS INT),
       TRY_CAST(date AS DATE),
       TRY_CAST(year AS SMALLINT),
       TRY_CAST(month AS TINYINT),
       month_name,
       TRY_CAST(quarter AS TINYINT),
       TRY_CAST(day AS TINYINT),
       TRY_CAST(day_of_week AS TINYINT),
       day_name,
       TRY_CAST(is_weekend AS BIT)
FROM dbo.StgDimDate
WHERE TRY_CAST(date_key AS INT) IS NOT NULL
  AND TRY_CAST(date AS DATE) IS NOT NULL;

BULK INSERT dbo.DimAgent
FROM '$(DataDir)dim_agent.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n');

BULK INSERT dbo.DimCategory
FROM '$(DataDir)dim_category.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n');

BULK INSERT dbo.DimPriority
FROM '$(DataDir)dim_priority.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n');
GO

/* ---------- Fact: stage as text first --------------------------------------- */
TRUNCATE TABLE dbo.StgFactTickets;

BULK INSERT dbo.StgFactTickets
FROM '$(DataDir)fact_tickets.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', KEEPNULLS);
GO

/* ---------- Clean load: staging -> FactTickets ------------------------------ */
/*  Rejected rows (bad keys, bad dates, unknown status) are counted and    */
/*  listed instead of failing the batch. On the shipped dataset the       */
/*  rejected count is 0 — every row loads.                                */
INSERT INTO dbo.FactTickets (
    ticket_id, date_key, agent_id, priority_id, category_id, channel,
    created_at, resolved_at, resolution_hours, first_response_hours,
    sla_target_hours, sla_status, escalated, csat
)
SELECT
    ticket_id,
    TRY_CAST(date_key AS INT),
    TRY_CAST(agent_id AS INT),
    TRY_CAST(priority_id AS INT),
    TRY_CAST(category_id AS INT),
    channel,
    TRY_CAST(created_at AS DATETIME2(0)),
    NULLIF(TRY_CAST(resolved_at AS DATETIME2(0)), ''),
    TRY_CAST(NULLIF(resolution_hours, '') AS DECIMAL(6, 2)),
    TRY_CAST(NULLIF(first_response_hours, '') AS DECIMAL(6, 2)),
    TRY_CAST(sla_target_hours AS INT),
    sla_status,
    escalated,
    TRY_CAST(NULLIF(csat, '') AS TINYINT)
FROM dbo.StgFactTickets
WHERE TRY_CAST(date_key AS INT) IS NOT NULL
  AND TRY_CAST(agent_id AS INT) IS NOT NULL
  AND TRY_CAST(priority_id AS INT) IS NOT NULL
  AND TRY_CAST(category_id AS INT) IS NOT NULL
  AND TRY_CAST(created_at AS DATETIME2(0)) IS NOT NULL
  AND sla_status IN (N'Met', N'Breached');
GO

/* ---------- Load report ------------------------------------------------------ */
SELECT N'DimDate'      AS [table], COUNT(*) AS rows_loaded FROM dbo.DimDate
UNION ALL SELECT N'DimAgent',     COUNT(*) FROM dbo.DimAgent
UNION ALL SELECT N'DimCategory',  COUNT(*) FROM dbo.DimCategory
UNION ALL SELECT N'DimPriority',  COUNT(*) FROM dbo.DimPriority
UNION ALL SELECT N'FactTickets',  COUNT(*) FROM dbo.FactTickets
UNION ALL SELECT N'StgFactTickets (staged)', COUNT(*) FROM dbo.StgFactTickets;
GO

SELECT N'Rejected fact rows (in staging, not in fact)' AS check_name,
       (SELECT COUNT(*) FROM dbo.StgFactTickets)
       - (SELECT COUNT(*) FROM dbo.FactTickets) AS rejected_rows;
GO
