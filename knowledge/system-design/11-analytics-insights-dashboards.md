# Analytics: metric definitions, plain-English insights, drill-through, dashboards

## Metrics
- One written definition per metric: formula, grain, filters, time zone and owner, used by
  every report. Two tiles must never compute the same metric differently.
- Every displayed number reconciles to the source within a stated tolerance.

## Insights in plain English
- Lead with the answer, then the evidence: what changed, by how much, compared with what
  (target, last period, peers).
- State the caveats: sample size, missing data, seasonality. Correlation is not cause.

## Drill-through
- Every summary number opens the rows behind it, with the same filters and the same access
  rules (row-level security), so detail never leaks past what the source allows.

## Dashboards
- Start from the decision the viewer makes; cut tiles with no decision behind them.
- Few tiles, most important first; chart type fits the question (trend: line; comparison:
  bar; distribution: histogram); accessible colours, labelled axes and units.
- Show the data's last refresh time on every dashboard.

## Further reading
- freeCodeCamp data analysis articles: https://www.freecodecamp.org/news/
- W3Schools SQL (aggregation and joins for metrics): https://www.w3schools.com/sql/
