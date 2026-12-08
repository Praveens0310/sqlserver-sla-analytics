# Drill-Through Dashboard Design — SLA Analytics (Power BI)

> **Honest status: this is a design document, not a published report.**
> Power BI Desktop does not run on Linux, so no `.pbix` was built here.
> Everything below is specified against real, verified artefacts:
> the SQL Server model in `sql/` (same 8,200-row dataset, same star schema),
> the 27 DAX measures in
> [`customer-support-sla-analytics-powerbi/dax/measures.dax`](https://github.com/Praveens0310/customer-support-sla-analytics-powerbi/blob/main/dax/measures.dax),
> and the 7 calculated columns in `dax/calculated_columns.dax` of the same repo.
> The steps in "Build order" are the exact clicks to reproduce this in
> Power BI Desktop on Windows; nothing here claims a report that does not exist.

## Goal

Turn the existing single-page SLA summary into a two-page report where every
summary visual can be drilled through to the tickets behind it — the
"dashboards with filters + drill-through" the Aana Solutions BI Analyst
posting asks for.

## Data source

- **Import mode** (recommended for this 8,200-row model): `dbo.vw_TicketDetail`
  from the `SLAAnalytics` SQL Server database in this repo — one flat row per
  ticket, dimensions already joined, so the report needs no extra joins.
  Refresh the import on the same schedule as the source data (see Limits).
- **DirectQuery alternative:** point the same view at SQL Server and call
  `usp_SLA_Summary`, `usp_TicketsByAgent`, `usp_BreachedTickets` for the
  KPI cards and drill targets. DirectQuery is slower per interaction on this
  model and is documented here only as an option, not the default.
- **Model:** reuse the star schema from the Power BI project unchanged —
  `Dim Date` (marked as date table), `Dim Agent`, `Dim Priority`,
  `Dim Category` → `Fact Tickets`. `vw_TicketDetail` is the flattened
  presentation of exactly that model; do not rebuild the relationships
  around the view.

## Page 1 — Summary (the page that already exists, extended)

| Visual | Measure / field | Filter behaviour |
|---|---|---|
| KPI cards | `[Total Tickets]`, `[SLA Breach Rate]`, `[Avg Resolution Hours]`, `[Avg CSAT]`, `[Escalation Rate]` | Respond to all slicers on the page |
| Breach rate by priority (bar) | `[SLA Breach Rate]` by `Dim Priority[Priority]` | **Drill-through → Detail page** (see below) |
| Tickets by channel (donut) | `[Total Tickets]` by `Fact Tickets[Channel]` | Cross-filters the page; right-click → drill through |
| Breach trend by month (line) | `[SLA Breach Rate]` by `Dim Date[Month Name]` | Cross-filters the page |
| Agent leaderboard (table) | `[Total Tickets]`, `[SLA Compliance %]`, `[Avg Resolution Hours]`, `[Avg CSAT]`, `[Agent Rank by SLA Compliance]` | **Drill-through → Detail page**, one agent at a time |
| Urgent-ticket callout | `[Urgent Tickets]`, `[Urgent SLA Breach Rate]` | **Drill-through → Detail page**, pre-filtered to Urgent + Breached |

Slicers on Page 1 (sync across both pages): `Dim Date[Month Name]`,
`Dim Priority[Priority]`, `Fact Tickets[Channel]`, `Dim Agent[Team]`.
All slicers use single-select-off, "Select all" on, so a drill-through
never silently inherits a stale selection.

## Page 2 — Ticket Detail (the drill-through target)

Page type: **drill-through page**. "Allow drill-through" is on, and the
page is hidden from the page navigator (right-click → Hide page) so users
reach it only by drilling, not by tabbing to an unfiltered ticket list.

### Drill-through filters (fields dropped in the Drill-through well)

| Field | Source visual | Effect |
|---|---|---|
| `Dim Priority[Priority]` | Breach-by-priority bar, Urgent callout | Detail shows only that priority's tickets |
| `Dim Agent[Agent Name]` | Agent leaderboard table | Detail shows only that agent's tickets |
| `Fact Tickets[SLA Status]` | Any visual, or the breach-rate card | Detail shows only Met / only Breached |
| `Dim Date[Month Name]` | Trend line | Detail shows only that month's tickets |

Rule: **at most one of Priority / Agent is set per drill action.**
If a user drills from the agent table, the priority filter stays empty so
the agent's full ticket list is visible; the reverse holds for the priority bar.
This is enforced by placing the two fields in the well but never setting
both from a single visual — the "Keep all filters" toggle is OFF on the
detail page so slicer selections from Page 1 do not stack unexpectedly.

### Visuals on the detail page

1. **Back button** (top-left, Power BI built-in back button) — returns to Page 1.
2. **Context header** — a card showing the active drill filters, e.g.
   "Agent: Vikram Singh · Priority: All · SLA Status: Breached · Month: All",
   built from `SELECTEDVALUE` measures so the user always sees what filtered
   the list.
3. **Ticket table** (the core of the page), columns in order:
   `Ticket ID`, `Created`, `Agent`, `Team`, `Priority`, `Category`, `Channel`,
   `Resolution Hours`, `SLA Target Hours`, `Excess Hours` (from
   `vw_TicketDetail.excess_hours`, the T-SQL twin of the DAX
   `[Breached Hours Over Target]`), `Breach Severity` (calculated column,
   values On time / Mild / Moderate / Severe breach), `CSAT`.
   Sorted by `Excess Hours` descending when drilled from a breach visual,
   by `Created` descending otherwise. Row count capped by the visual; the
   full set is available via Export data.
4. **KPI strip** — `[Total Tickets]`, `[SLA Breach Rate]`,
   `[Avg Excess Hours per Breached Ticket]` — recomputed under the drill
   filters, so the numbers always describe exactly the rows in the table.
5. **Breach-severity breakdown** (bar) — `[Total Tickets]` by
   `Breach Severity`, for the drilled subset only.

### DAX measures reused (no new measures needed)

From `dax/measures.dax` (27 measures; the ones this design uses):

- `[Total Tickets]`, `[SLA Met Tickets]`, `[SLA Breached Tickets]`,
  `[SLA Compliance %]`, `[SLA Breach Rate]`, `[SLA Target]` (= 0.95),
  `[Gap to SLA Target]`
- `[Avg Resolution Hours]`, `[Median Resolution Hours]`,
  `[Avg First Response Hours]`, `[Avg CSAT]`, `[Escalation Rate]`
- `[Urgent Tickets]`, `[Urgent SLA Compliance %]`, `[Low SLA Compliance %]`,
  `[Urgent SLA Breach Rate]`
- `[Tickets MTD]`, `[Tickets YTD]`, `[Tickets Same Period Last Year]`,
  `[Tickets MoM Change %]`, `[Tickets YoY Change %]`,
  `[SLA Compliance YoY Change (pp)]`, `[Running Total Tickets]`
- `[Agent Rank by Tickets]`, `[Agent Rank by SLA Compliance]`
- `[Breached Hours Over Target]`, `[Avg Excess Hours per Breached Ticket]`

From `dax/calculated_columns.dax` (7 columns):

- `Breach Severity`, `Resolution Time Bucket`, `Priority Weight`,
  `CSAT Band`, `Channel Group`, `First Response Speed`,
  `SLA Utilisation %`

One new measure is needed for the context header only:

```dax
Drill Context =
"Agent: " & SELECTEDVALUE ( 'Dim Agent'[Agent Name], "All" )
  & " · Priority: " & SELECTEDVALUE ( 'Dim Priority'[Priority], "All" )
  & " · SLA Status: " & SELECTEDVALUE ( 'Fact Tickets'[SLA Status], "All" )
  & " · Month: " & SELECTEDVALUE ( 'Dim Date'[Month Name], "All" )
```

### Filter behaviour to verify before publishing

1. Drill from the Urgent callout → detail shows only Urgent + Breached
   tickets (expected: 410 rows) and `[Urgent SLA Breach Rate]` on the KPI
   strip reads 39.20%.
2. Drill from the agent table on the lowest-compliance agent → detail shows
   only that agent's tickets; the KPI strip's `[SLA Breach Rate]` equals the
   agent's row in `vw_AgentSLA` (cross-check with
   `EXEC dbo.usp_TicketsByAgent @AgentId = <id>`).
3. Drill from the breach-by-priority bar on "High" → detail shows only High
   breached tickets; back button returns to Page 1 with the original slicers
   intact.
4. With no drill (Page 1 only), all slicers at "Select all", the KPI cards
   read: 8,200 tickets, 15.07% breach rate, 14.28 h avg resolution,
   4.15 avg CSAT — the same numbers `sql/06_verification.sql` checks in SQL.
5. Export-data from the detail table matches
   `SELECT * FROM dbo.vw_TicketDetail WHERE <same filters>` row for row.

## Build order (Power BI Desktop, Windows)

1. Open the existing SLA Analytics `.pbix` (or rebuild the model from
   `customer-support-sla-analytics-powerbi`).
2. Get Data → SQL Server → `localhost`, database `SLAAnalytics` →
   import `vw_TicketDetail` (or connect the star-schema tables as before
   and add the view as the detail source).
3. Add Page 2, set it as a drill-through page, drop the four fields above
   into the Drill-through well, hide the page.
4. Add the Back button, context-header measure, ticket table, KPI strip,
   severity bar.
5. On Page 1, right-click each source visual → Drill through → Ticket Detail;
   confirm the menu lists the detail page for the bar, table and callout.
6. Run the five checks above; publish to Power BI Service only if a Pro
   licence is available (see Limits — it currently is not).

## Limits (what this document does NOT claim)

- **No `.pbix` exists.** Power BI Desktop is Windows/macOS-only and was not
  available in the Linux build environment. Nothing here was clicked through
  in the product; the design is specified, not executed.
- **No scheduled refresh, no row-level security.** Both need Power BI Service
  with a Pro licence, which Praveen does not hold. The import refreshes
  manually in Desktop; the Service refresh/RLS gap for the Aana role stays
  open and is stated as such in the README.
- **The SQL layer is real and verified** (`sql/06_verification.sql`, see
  `RUN-RESULTS.md`): every number the design quotes — 8,200 tickets,
  15.07% breach rate, 410 urgent breaches — was produced by running T-SQL
  against SQL Server 2022, not copied from the Power BI project.
