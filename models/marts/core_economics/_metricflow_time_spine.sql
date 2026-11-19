-- MetricFlow Time Spine — required by dbt Semantic Layer for time-based aggregations.
-- Covers 2024-01-01 → 2027-12-31: spans all historical data + 1-year planning horizon.
-- DuckDB: generate_series returns a list; unnest converts to rows.

{{ config(materialized='table') }}

SELECT
    CAST(date_day AS DATE) AS date_day
FROM (
    SELECT unnest(
        generate_series(DATE '2024-01-01', DATE '2027-12-31', INTERVAL '1 day')
    ) AS date_day
)
