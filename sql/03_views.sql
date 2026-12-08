/* ============================================================================
   03_views.sql — SQL Server SLA Analytics
   Reporting views. vw_TicketDetail is the flat, drill-through-ready view:
   one row per ticket with every dimension denormalised, so the Power BI
   drill-through detail page can read it as a single DirectQuery / import
   table without extra joins in the report.
   ============================================================================ */

USE SLAAnalytics;
GO

/* ---------- Flat ticket detail: the drill-through detail-page source -------- */
CREATE OR ALTER VIEW dbo.vw_TicketDetail AS
SELECT
    f.ticket_id,
    f.agent_id,
    f.priority_id,
    f.category_id,
    d.date                    AS ticket_date,
    d.month_name,
    d.quarter,
    d.day_name,
    d.is_weekend,
    a.agent_name,
    a.team,
    p.priority,
    p.sla_target_hours        AS priority_sla_target_hours,
    c.category,
    f.channel,
    f.created_at,
    f.resolved_at,
    f.resolution_hours,
    f.first_response_hours,
    f.sla_target_hours,
    f.sla_status,
    f.escalated,
    f.csat,
    /* Breach severity matches the Power BI calculated column of the same name */
    CASE
        WHEN f.sla_status = N'Met' THEN N'On time'
        WHEN f.resolution_hours <= f.sla_target_hours * 1.5 THEN N'Mild breach'
        WHEN f.resolution_hours <= f.sla_target_hours * 3   THEN N'Moderate breach'
        ELSE N'Severe breach'
    END AS breach_severity,
    /* Hours over the SLA target; 0 when the ticket met SLA */
    CASE WHEN f.sla_status = N'Breached'
         THEN f.resolution_hours - f.sla_target_hours ELSE 0 END AS excess_hours
FROM dbo.FactTickets f
JOIN dbo.DimDate     d ON d.date_key     = f.date_key
JOIN dbo.DimAgent    a ON a.agent_id     = f.agent_id
JOIN dbo.DimPriority p ON p.priority_id  = f.priority_id
JOIN dbo.DimCategory c ON c.category_id  = f.category_id;
GO

/* ---------- Daily SLA roll-up: the summary-page trend source ---------------- */
CREATE OR ALTER VIEW dbo.vw_DailySLA AS
SELECT
    d.date,
    d.month_name,
    d.quarter,
    COUNT(*) AS total_tickets,
    SUM(CASE WHEN f.sla_status = N'Met' THEN 1 ELSE 0 END)      AS sla_met,
    SUM(CASE WHEN f.sla_status = N'Breached' THEN 1 ELSE 0 END)  AS sla_breached,
    CAST(100.0 * SUM(CASE WHEN f.sla_status = N'Breached' THEN 1 ELSE 0 END)
         / NULLIF(COUNT(*), 0) AS DECIMAL(5, 2))                 AS breach_rate_pct,
    CAST(AVG(f.resolution_hours)     AS DECIMAL(6, 2)) AS avg_resolution_hours,
    CAST(AVG(f.first_response_hours) AS DECIMAL(6, 2)) AS avg_first_response_hours,
    CAST(AVG(CAST(f.csat AS DECIMAL(4, 2))) AS DECIMAL(4, 2))    AS avg_csat
FROM dbo.FactTickets f
JOIN dbo.DimDate d ON d.date_key = f.date_key
GROUP BY d.date, d.month_name, d.quarter;
GO

/* ---------- Agent SLA leaderboard -------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_AgentSLA AS
SELECT
    a.agent_id,
    a.agent_name,
    a.team,
    COUNT(*) AS total_tickets,
    SUM(CASE WHEN f.sla_status = N'Met' THEN 1 ELSE 0 END)     AS sla_met,
    SUM(CASE WHEN f.sla_status = N'Breached' THEN 1 ELSE 0 END) AS sla_breached,
    CAST(100.0 * SUM(CASE WHEN f.sla_status = N'Met' THEN 1 ELSE 0 END)
         / NULLIF(COUNT(*), 0) AS DECIMAL(5, 2))                AS sla_compliance_pct,
    CAST(AVG(f.resolution_hours)     AS DECIMAL(6, 2)) AS avg_resolution_hours,
    CAST(AVG(f.first_response_hours) AS DECIMAL(6, 2)) AS avg_first_response_hours,
    CAST(AVG(CAST(f.csat AS DECIMAL(4, 2))) AS DECIMAL(4, 2))   AS avg_csat,
    SUM(CASE WHEN f.escalated = N'Yes' THEN 1 ELSE 0 END)        AS escalations
FROM dbo.FactTickets f
JOIN dbo.DimAgent a ON a.agent_id = f.agent_id
GROUP BY a.agent_id, a.agent_name, a.team;
GO

PRINT N'Views created: vw_TicketDetail, vw_DailySLA, vw_AgentSLA.';
GO
