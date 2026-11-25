-- Section 5 — Connector & API Ingestion SLA Audit
-- Monitors all 9 marketing data connectors across 20 markets.
-- Outputs are surfaced in the Streamlit Control Tower and trigger Slack alerts.
{{
  config(materialized = 'table')
}}

WITH connector_registry AS (
    SELECT 'shopify_orders_14_markets'   AS source_name, 'ecommerce'  AS domain, 2  AS max_lag_hours UNION ALL
    SELECT 'sgtm_purchase_events_bq',                    'tracking',             1                    UNION ALL
    SELECT 'google_ads_spend_14_markets',                'paid_media',           6                    UNION ALL
    SELECT 'meta_ads_spend_14_markets',                  'paid_media',           6                    UNION ALL
    SELECT 'tiktok_events_and_spend',                    'paid_media',           6                    UNION ALL
    SELECT 'awin_affiliate_postbacks',                   'affiliates',           12                   UNION ALL
    SELECT 'klaviyo_crm_events',                         'crm',                  6                    UNION ALL
    SELECT 'erp_cogs_and_returns',                       'finance',              12                   UNION ALL
    SELECT 'ecb_daily_fx_rates',                         'finance',              24
),

ingestion_watermarks AS (
    SELECT
        source_name,
        MAX(loaded_at_utc) AS last_loaded_at_utc,
        SUM(rows_loaded_last_24h) AS rows_loaded_last_24h,
        MAX(active_markets_reported) AS active_markets_reported
    FROM {{ ref('stg_ingestion_logs') }}
    WHERE loaded_at_utc >= CURRENT_TIMESTAMP - INTERVAL '48' HOUR
    GROUP BY 1
)

SELECT
    r.source_name,
    r.domain,
    w.last_loaded_at_utc,
    ROUND(EPOCH(CURRENT_TIMESTAMP) - EPOCH(w.last_loaded_at_utc)) / 3600.0 AS hours_since_last_sync,
    r.max_lag_hours AS sla_threshold_hours,
    COALESCE(w.active_markets_reported, 0) AS active_markets_reported,

    CASE
        WHEN w.last_loaded_at_utc IS NULL
            THEN 'CRITICAL_CONNECTOR_OFFLINE'
        WHEN (EPOCH(CURRENT_TIMESTAMP) - EPOCH(w.last_loaded_at_utc)) / 3600.0 > r.max_lag_hours
            THEN 'SLA_BREACH_STALE_DATA'
        WHEN r.source_name LIKE '%14_markets%' AND COALESCE(w.active_markets_reported, 0) < 14
            THEN 'WARNING_MISSING_MARKET_DATA'
        ELSE 'HEALTHY'
    END AS connector_status

FROM connector_registry r
LEFT JOIN ingestion_watermarks w ON r.source_name = w.source_name
ORDER BY
    CASE connector_status WHEN 'HEALTHY' THEN 2 ELSE 1 END,
    hours_since_last_sync DESC NULLS LAST
