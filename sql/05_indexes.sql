/* ============================================================================
   05_indexes.sql — SQL Server SLA Analytics
   Indexes for the queries the dashboard actually runs: date-range KPI
   cards, agent drill-through, breach drill-through, and the leaderboard.
   The covering index on FactTickets(date_key, sla_status) serves the
   summary-page aggregations without touching the clustered key.
   ============================================================================ */

USE SLAAnalytics;
GO

/* Summary-page aggregations: date range + SLA status */
CREATE NONCLUSTERED INDEX IX_FactTickets_Date_SLAStatus
    ON dbo.FactTickets (date_key, sla_status)
    INCLUDE (resolution_hours, first_response_hours, csat, escalated);
GO

/* Agent drill-through: one agent's tickets, newest first */
CREATE NONCLUSTERED INDEX IX_FactTickets_Agent_Date
    ON dbo.FactTickets (agent_id, date_key)
    INCLUDE (ticket_id, priority_id, category_id, sla_status, resolution_hours);
GO

/* Breach drill-through: breached tickets by priority, worst excess first */
CREATE NONCLUSTERED INDEX IX_FactTickets_Priority_SLAStatus
    ON dbo.FactTickets (priority_id, sla_status)
    INCLUDE (ticket_id, date_key, agent_id, resolution_hours, sla_target_hours);
GO

/* Channel / category breakdowns on the summary page */
CREATE NONCLUSTERED INDEX IX_FactTickets_Channel_Category
    ON dbo.FactTickets (channel, category_id)
    INCLUDE (sla_status, resolution_hours);
GO

PRINT N'Indexes created: IX_FactTickets_Date_SLAStatus, IX_FactTickets_Agent_Date, IX_FactTickets_Priority_SLAStatus, IX_FactTickets_Channel_Category.';
GO
