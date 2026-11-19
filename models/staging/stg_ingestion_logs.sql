-- Staging: Data connector ingestion logs (used by Section 5 freshness SLA monitor)
SELECT
    source_name,
    CAST(loaded_at_utc AS TIMESTAMP) AS loaded_at_utc,
    CAST(rows_loaded_last_24h AS BIGINT) AS rows_loaded_last_24h,
    market_code,
    CAST(active_markets_reported AS BIGINT) AS active_markets_reported
FROM {{ ref('raw_ingestion_logs') }}
