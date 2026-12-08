/* ============================================================================
   01_create_database_schema.sql — SQL Server SLA Analytics
   Creates the SLAAnalytics database and the star schema:
     DimDate, DimAgent, DimCategory, DimPriority, FactTickets
   Same grain as Praveen Saxena's Power BI SLA Analytics project
   (github.com/Praveens0310/customer-support-sla-analytics-powerbi):
   one row per support ticket, 8,200 tickets, Jan 2025 – Nov 2026.

   Run with: sqlcmd -S localhost -U sa -i sql/01_create_database_schema.sql
   Tested on: Microsoft SQL Server 2022 (16.0.4315.2) on Ubuntu 24.04
   ============================================================================ */

USE master;
GO

IF DB_ID(N'SLAAnalytics') IS NOT NULL
BEGIN
    ALTER DATABASE SLAAnalytics SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE SLAAnalytics;
END
GO

CREATE DATABASE SLAAnalytics;
GO

USE SLAAnalytics;
GO

/* ---------------- Dimension: Date (699 days, 2025-01-01 – 2026-11-30) ------- */
CREATE TABLE dbo.DimDate (
    date_key    INT          NOT NULL PRIMARY KEY,   -- yyyymmdd, e.g. 20250101
    date        DATE         NOT NULL,
    year        SMALLINT     NOT NULL,
    month       TINYINT      NOT NULL,
    month_name  NVARCHAR(20) NOT NULL,
    quarter     TINYINT      NOT NULL,
    day         TINYINT      NOT NULL,
    day_of_week TINYINT      NOT NULL,              -- 1 = Sunday .. 7 = Saturday
    day_name    NVARCHAR(20) NOT NULL,
    is_weekend  BIT          NOT NULL
);
GO

/* ---------------- Dimension: Agent (12 agents, 3 teams) -------------------- */
CREATE TABLE dbo.DimAgent (
    agent_id   INT          NOT NULL PRIMARY KEY,
    agent_name NVARCHAR(100) NOT NULL,
    team       NVARCHAR(50) NOT NULL
);
GO

/* ---------------- Dimension: Category (6 categories) ------------------------ */
CREATE TABLE dbo.DimCategory (
    category_id INT          NOT NULL PRIMARY KEY,
    category    NVARCHAR(50) NOT NULL
);
GO

/* ---------------- Dimension: Priority (4 levels + SLA target) --------------- */
CREATE TABLE dbo.DimPriority (
    priority_id      INT          NOT NULL PRIMARY KEY,
    priority         NVARCHAR(20) NOT NULL,
    sla_target_hours INT          NOT NULL
);
GO

/* ---------------- Fact: Tickets (8,200 rows, one row per ticket) ------------- */
CREATE TABLE dbo.FactTickets (
    ticket_id          NVARCHAR(20)   NOT NULL PRIMARY KEY,
    date_key           INT            NOT NULL,
    agent_id           INT            NOT NULL,
    priority_id        INT            NOT NULL,
    category_id        INT            NOT NULL,
    channel            NVARCHAR(20)   NOT NULL,    -- Email / Chat / Phone
    created_at         DATETIME2(0)   NOT NULL,
    resolved_at        DATETIME2(0)   NULL,
    resolution_hours   DECIMAL(6, 2)  NULL,
    first_response_hours DECIMAL(6, 2) NULL,
    sla_target_hours   INT            NOT NULL,
    sla_status         NVARCHAR(20)   NOT NULL,    -- Met / Breached
    escalated          NVARCHAR(3)    NOT NULL,    -- Yes / No
    csat               TINYINT        NULL,        -- 1 .. 5

    CONSTRAINT FK_FactTickets_Date     FOREIGN KEY (date_key)    REFERENCES dbo.DimDate (date_key),
    CONSTRAINT FK_FactTickets_Agent    FOREIGN KEY (agent_id)    REFERENCES dbo.DimAgent (agent_id),
    CONSTRAINT FK_FactTickets_Priority FOREIGN KEY (priority_id) REFERENCES dbo.DimPriority (priority_id),
    CONSTRAINT FK_FactTickets_Category FOREIGN KEY (category_id) REFERENCES dbo.DimCategory (category_id),
    CONSTRAINT CK_FactTickets_SLAStatus CHECK (sla_status IN (N'Met', N'Breached')),
    CONSTRAINT CK_FactTickets_Channel   CHECK (channel IN (N'Email', N'Chat', N'Phone')),
    CONSTRAINT CK_FactTickets_CSAT      CHECK (csat IS NULL OR (csat BETWEEN 1 AND 5))
);
GO

/* ---------------- Staging: raw CSV text, cleaned before loading ------------- */
/*  StgDimDate exists because dim_date.csv lists (date, date_key, ...) while */
/*  DimDate stores (date_key, date, ...) and BULK INSERT takes no column    */
/*  list — so the date dimension is staged as text and re-ordered on load.  */
CREATE TABLE dbo.StgDimDate (
    date        NVARCHAR(30) NULL,
    date_key    NVARCHAR(20) NULL,
    year        NVARCHAR(10) NULL,
    month       NVARCHAR(10) NULL,
    month_name  NVARCHAR(20) NULL,
    quarter     NVARCHAR(10) NULL,
    day         NVARCHAR(10) NULL,
    day_of_week NVARCHAR(10) NULL,
    day_name    NVARCHAR(20) NULL,
    is_weekend  NVARCHAR(10) NULL
);
GO

CREATE TABLE dbo.StgFactTickets (
    ticket_id            NVARCHAR(20)  NULL,
    date_key             NVARCHAR(20)  NULL,
    agent_id             NVARCHAR(20)  NULL,
    priority_id          NVARCHAR(20)  NULL,
    category_id          NVARCHAR(20)  NULL,
    channel              NVARCHAR(20)  NULL,
    created_at           NVARCHAR(30)  NULL,
    resolved_at          NVARCHAR(30)  NULL,
    resolution_hours     NVARCHAR(20)  NULL,
    first_response_hours NVARCHAR(20)  NULL,
    sla_target_hours     NVARCHAR(20)  NULL,
    sla_status           NVARCHAR(20)  NULL,
    escalated            NVARCHAR(10)  NULL,
    csat                 NVARCHAR(10)  NULL
);
GO

PRINT N'Schema created: SLAAnalytics (DimDate, DimAgent, DimCategory, DimPriority, FactTickets, StgDimDate, StgFactTickets).';
GO
