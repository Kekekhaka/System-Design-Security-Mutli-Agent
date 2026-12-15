# Data pipelines: incremental loads, snapshots, idempotency, quality, FX, freshness, scheduling

## Loading
- Incremental load: read only rows changed since the last watermark (an updated-at column or
  change data capture), plus a lookback window for rows that arrive late.
- Keep a full reload path for when the watermark cannot be trusted.
- Idempotent writes: MERGE / upsert on a stable business key, so rerunning a window gives
  the same result. Backfills run the same code with a date range.

## History
- Slowly changing dimension type 2 (valid_from, valid_to, is_current) when the past state
  of a record matters; dated snapshot tables for point-in-time reporting.

## Data quality
- Schema, not-null, unique, foreign-key, accepted-range and row-count checks against the
  source. Decide per check: blocking (stop the load) or warning (load and alert).
- Rows that fail a warning check go to a quarantine table with the reason; nothing is
  silently dropped. A data contract (schema and rules) is agreed with each source owner.
- Re-fetched late data is deduplicated on the business key before it is merged.

## Money and currency (FX)
- Store the original amount and currency, the rate used, its source, type (spot or
  average) and date. DECIMAL types only.

## Freshness and scheduling
- A freshness target per dataset, an alert when it is missed, the last load time shown.
- Explicit job dependencies, retries with exponential backoff, no overlapping runs of the
  same job, schedules in UTC, and a documented backfill command.

## Further reading
- GeeksforGeeks SQL: https://www.geeksforgeeks.org/sql/sql-tutorial/
- freeCodeCamp ETL pipeline handbook (incremental loads, deduplication):
  https://www.freecodecamp.org/news/the-etl-pipeline-handbook-how-to-build-a-production-grade-pipeline-in-python/
- freeCodeCamp data quality handbook:
  https://www.freecodecamp.org/news/data-quality-handbook-data-errors-the-developer-s-role-validation-layers/
