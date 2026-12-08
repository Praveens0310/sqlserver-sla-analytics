/* ============================================================================
   04_stored_procedures.sql — SQL Server SLA Analytics
   Parameterised procedures behind the dashboard:
     usp_SLA_Summary      — KPI cards on the summary page (date-filtered)
     usp_TicketsByAgent   — agent drill-through: one agent's tickets
     usp_BreachedTickets  — breach drill-through: breached tickets, optional
                            priority + date filters
     usp_TicketDetail     — single-ticket drill-through target
     usp_AgentLeaderboard — agent ranking for the summary page
   All procedures take date ranges so the Power BI date slicer can pass
   its selection through (DirectQuery) or the same logic can be re-used
   by a report that imports vw_TicketDetail and filters in DAX.
   ============================================================================ */

USE SLAAnalytics;
GO

/* ---------- KPI summary for a date range (summary-page cards) -------------- */
CREATE OR ALTER PROCEDURE dbo.usp_SLA_Summary
    @FromDate DATE = NULL,
    @ToDate   DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        COUNT(*) AS total_tickets,
        SUM(CASE WHEN sla_status = N'Met' THEN 1 ELSE 0 END)      AS sla_met,
        SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END)  AS sla_breached,
        CAST(100.0 * SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END)
             / NULLIF(COUNT(*), 0) AS DECIMAL(5, 2))               AS breach_rate_pct,
        CAST(100.0 * SUM(CASE WHEN sla_status = N'Met' THEN 1 ELSE 0 END)
             / NULLIF(COUNT(*), 0) AS DECIMAL(5, 2))               AS sla_compliance_pct,
        CAST(AVG(resolution_hours)     AS DECIMAL(6, 2)) AS avg_resolution_hours,
        CAST(AVG(first_response_hours) AS DECIMAL(6, 2)) AS avg_first_response_hours,
        CAST(AVG(CAST(csat AS DECIMAL(4, 2))) AS DECIMAL(4, 2))    AS avg_csat,
        SUM(CASE WHEN escalated = N'Yes' THEN 1 ELSE 0 END)        AS escalations,
        CAST(100.0 * SUM(CASE WHEN escalated = N'Yes' THEN 1 ELSE 0 END)
             / NULLIF(COUNT(*), 0) AS DECIMAL(5, 2))               AS escalation_rate_pct
    FROM dbo.vw_TicketDetail
    WHERE (@FromDate IS NULL OR ticket_date >= @FromDate)
      AND (@ToDate   IS NULL OR ticket_date <= @ToDate);
END;
GO

/* ---------- One agent's tickets (drill through from the agent visual) ------ */
CREATE OR ALTER PROCEDURE dbo.usp_TicketsByAgent
    @AgentId  INT,
    @FromDate DATE = NULL,
    @ToDate   DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT *
    FROM dbo.vw_TicketDetail
    WHERE agent_id = @AgentId
      AND (@FromDate IS NULL OR ticket_date >= @FromDate)
      AND (@ToDate   IS NULL OR ticket_date <= @ToDate)
    ORDER BY ticket_date DESC, created_at DESC;
END;
GO

/* ---------- Breached tickets (drill through from the breach-rate visual) --- */
CREATE OR ALTER PROCEDURE dbo.usp_BreachedTickets
    @PriorityId INT  = NULL,   -- 1 Low, 2 Medium, 3 High, 4 Urgent; NULL = all
    @FromDate   DATE = NULL,
    @ToDate     DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT *
    FROM dbo.vw_TicketDetail
    WHERE sla_status = N'Breached'
      AND (@PriorityId IS NULL OR priority_id = @PriorityId)
      AND (@FromDate IS NULL OR ticket_date >= @FromDate)
      AND (@ToDate   IS NULL OR ticket_date <= @ToDate)
    ORDER BY excess_hours DESC, created_at DESC;
END;
GO

/* ---------- Single ticket (drill through from any ticket row) -------------- */
CREATE OR ALTER PROCEDURE dbo.usp_TicketDetail
    @TicketId NVARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT *
    FROM dbo.vw_TicketDetail
    WHERE ticket_id = @TicketId;
END;
GO

/* ---------- Agent leaderboard, ranked by SLA compliance -------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_AgentLeaderboard
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        agent_name,
        team,
        total_tickets,
        sla_met,
        sla_breached,
        sla_compliance_pct,
        avg_resolution_hours,
        avg_csat,
        RANK() OVER (ORDER BY sla_compliance_pct DESC, total_tickets DESC) AS compliance_rank
    FROM dbo.vw_AgentSLA
    ORDER BY compliance_rank;
END;
GO

PRINT N'Stored procedures created: usp_SLA_Summary, usp_TicketsByAgent, usp_BreachedTickets, usp_TicketDetail, usp_AgentLeaderboard.';
GO
