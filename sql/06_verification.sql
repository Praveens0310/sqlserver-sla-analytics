/* ============================================================================
   06_verification.sql — SQL Server SLA Analytics
   Run after 01–05. Every check prints PASS/FAIL against the reference
   values computed from the source CSVs (see RUN-RESULTS.md):
     rows:        DimDate 699, DimAgent 12, DimCategory 6, DimPriority 4,
                  FactTickets 8,200, rejected 0
     breach rate: 15.07%  (1,236 breached / 8,200)
     avg resolution: 14.28 h | avg first response: 2.15 h | avg CSAT: 4.15
     urgent: 1,046 tickets, 410 breached (39.20%)
   The script also exercises every stored procedure and view, and lists
   the index inventory, so a clean run proves the whole pipeline end to end.
   ============================================================================ */

USE SLAAnalytics;
GO
SET NOCOUNT ON;
GO

PRINT N'=== 1. Row counts (expected: Date 699, Agent 12, Category 6, Priority 4, Fact 8200) ===';
SELECT N'DimDate' AS [table], COUNT(*) AS rows,
       CASE WHEN COUNT(*) = 699  THEN N'PASS' ELSE N'FAIL' END AS result FROM dbo.DimDate
UNION ALL SELECT N'DimAgent', COUNT(*), CASE WHEN COUNT(*) = 12 THEN N'PASS' ELSE N'FAIL' END FROM dbo.DimAgent
UNION ALL SELECT N'DimCategory', COUNT(*), CASE WHEN COUNT(*) = 6 THEN N'PASS' ELSE N'FAIL' END FROM dbo.DimCategory
UNION ALL SELECT N'DimPriority', COUNT(*), CASE WHEN COUNT(*) = 4 THEN N'PASS' ELSE N'FAIL' END FROM dbo.DimPriority
UNION ALL SELECT N'FactTickets', COUNT(*), CASE WHEN COUNT(*) = 8200 THEN N'PASS' ELSE N'FAIL' END FROM dbo.FactTickets
UNION ALL SELECT N'vw_TicketDetail', COUNT(*), CASE WHEN COUNT(*) = 8200 THEN N'PASS' ELSE N'FAIL' END FROM dbo.vw_TicketDetail;
GO

PRINT N'=== 2. No orphan fact rows (every FK resolves) ===';
SELECT N'orphan date_key' AS check_name, COUNT(*) AS bad_rows,
       CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END AS result
FROM dbo.FactTickets f LEFT JOIN dbo.DimDate d ON d.date_key = f.date_key WHERE d.date_key IS NULL
UNION ALL
SELECT N'orphan agent_id', COUNT(*), CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END
FROM dbo.FactTickets f LEFT JOIN dbo.DimAgent a ON a.agent_id = f.agent_id WHERE a.agent_id IS NULL
UNION ALL
SELECT N'orphan priority_id', COUNT(*), CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END
FROM dbo.FactTickets f LEFT JOIN dbo.DimPriority p ON p.priority_id = f.priority_id WHERE p.priority_id IS NULL
UNION ALL
SELECT N'orphan category_id', COUNT(*), CASE WHEN COUNT(*) = 0 THEN N'PASS' ELSE N'FAIL' END
FROM dbo.FactTickets f LEFT JOIN dbo.DimCategory c ON c.category_id = f.category_id WHERE c.category_id IS NULL;
GO

PRINT N'=== 3. KPI cross-check vs CSV reference (breach 15.07%, avg res 14.28h, avg FRT 2.15h, avg CSAT 4.15) ===';
SELECT total_tickets, sla_met, sla_breached, breach_rate_pct,
       avg_resolution_hours, avg_first_response_hours, avg_csat,
       CASE WHEN total_tickets = 8200 AND sla_breached = 1236
                 AND breach_rate_pct = 15.07
                 AND avg_resolution_hours = 14.28
                 AND avg_first_response_hours = 2.15
                 AND avg_csat = 4.15
            THEN N'PASS' ELSE N'FAIL' END AS result
FROM (SELECT COUNT(*) AS total_tickets,
             SUM(CASE WHEN sla_status = N'Met' THEN 1 ELSE 0 END) AS sla_met,
             SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END) AS sla_breached,
             CAST(100.0 * SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS breach_rate_pct,
             CAST(AVG(resolution_hours) AS DECIMAL(6,2)) AS avg_resolution_hours,
             CAST(AVG(first_response_hours) AS DECIMAL(6,2)) AS avg_first_response_hours,
             CAST(AVG(CAST(csat AS DECIMAL(4,2))) AS DECIMAL(4,2)) AS avg_csat
      FROM dbo.FactTickets) AS k;
GO

PRINT N'=== 4. Urgent-priority check (expected: 1046 tickets, 410 breached, 39.20%) ===';
SELECT COUNT(*) AS urgent_tickets,
       SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END) AS urgent_breached,
       CAST(100.0 * SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS urgent_breach_rate_pct,
       CASE WHEN COUNT(*) = 1046
                 AND SUM(CASE WHEN sla_status = N'Breached' THEN 1 ELSE 0 END) = 410
            THEN N'PASS' ELSE N'FAIL' END AS result
FROM dbo.FactTickets WHERE priority_id = 4;
GO

PRINT N'=== 5. Stored procedures run (summary + drill-through paths) ===';
EXEC dbo.usp_SLA_Summary @FromDate = '2025-01-01', @ToDate = '2025-12-31';
EXEC dbo.usp_TicketDetail @TicketId = N'TKT-10139';
EXEC dbo.usp_BreachedTickets @PriorityId = 4;
EXEC dbo.usp_AgentLeaderboard;
GO

PRINT N'=== 6. Agent drill-through sample: agent 7 (Vikram Singh) ===';
EXEC dbo.usp_TicketsByAgent @AgentId = 7;
GO

PRINT N'=== 7. Views + index inventory ===';
SELECT type_desc AS object_type, name FROM sys.views WHERE schema_id = SCHEMA_ID(N'dbo');
SELECT name AS procedure_name FROM sys.procedures WHERE schema_id = SCHEMA_ID(N'dbo');
SELECT i.name AS index_name, OBJECT_NAME(i.object_id) AS [table]
FROM sys.indexes i
WHERE i.object_id = OBJECT_ID(N'dbo.FactTickets') AND i.is_primary_key = 0;
GO

PRINT N'=== 8. Sample rows from vw_TicketDetail ===';
SELECT TOP 5 ticket_id, ticket_date, agent_name, team, priority, category,
       channel, resolution_hours, sla_status, breach_severity, excess_hours, csat
FROM dbo.vw_TicketDetail
ORDER BY ticket_date, created_at;
GO
