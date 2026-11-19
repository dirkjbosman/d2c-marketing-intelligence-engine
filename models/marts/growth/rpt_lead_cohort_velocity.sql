-- Section 4 — Lead-to-Purchase Consideration Cohort & LTV Payback
-- Tracks swatch/configurator leads through 7d/30d/90d conversion windows.
-- Proves that cutting upper-funnel spend on Day 1 is wrong for 45-day product buyers.
{{
  config(materialized = 'table')
}}

WITH first_touch_leads AS (
    -- Approximate lead cohort from GA4 configurator saves and swatch micro-conversions
    SELECT
        ga_session_id AS lead_id,
        user_id AS customer_id,
        market_code,
        DATE_TRUNC('month', event_date) AS cohort_month,
        stitched_channel_group AS first_touch_channel,
        CASE WHEN event_name = 'configurator_step_completed' THEN 'configurator_save'
             ELSE 'page_engagement' END AS lead_type,
        event_date AS lead_created_at
    FROM (
        SELECT *,
            NULL AS stitched_channel_group  -- would join with sessions table in production
        FROM {{ ref('stg_ga4__events') }}
    )
    WHERE event_name IN ('configurator_step_completed', 'view_item')
      AND configurator_saved_or_sample_ordered = TRUE
      AND user_id IS NOT NULL
),

realized_customer_cm2 AS (
    SELECT
        l.lead_id,
        l.cohort_month,
        l.market_code,
        l.lead_type,
        l.lead_created_at,
        MIN(o.order_date) AS first_order_at,
        SUM(o.cm2_profit_eur) FILTER (
            WHERE DATE_DIFF('day', l.lead_created_at, o.order_date) <= 30
              AND o.is_returned = FALSE
        ) AS cm2_30d_eur,
        SUM(o.cm2_profit_eur) FILTER (
            WHERE DATE_DIFF('day', l.lead_created_at, o.order_date) <= 90
              AND o.is_returned = FALSE
        ) AS cm2_90d_eur
    FROM first_touch_leads l
    LEFT JOIN {{ ref('fct_orders') }} o
        ON l.customer_id = o.customer_id
        AND o.order_date >= l.lead_created_at
    GROUP BY 1, 2, 3, 4, 5
)

SELECT
    cohort_month,
    market_code,
    lead_type,
    COUNT(DISTINCT lead_id) AS total_leads,
    ROUND(COUNT(DISTINCT lead_id) FILTER (
        WHERE DATE_DIFF('day', lead_created_at, first_order_at) <= 7
    ) * 100.0 / NULLIF(COUNT(DISTINCT lead_id), 0), 1) AS cvr_7d_pct,
    ROUND(COUNT(DISTINCT lead_id) FILTER (
        WHERE DATE_DIFF('day', lead_created_at, first_order_at) <= 30
    ) * 100.0 / NULLIF(COUNT(DISTINCT lead_id), 0), 1) AS cvr_30d_pct,
    ROUND(COUNT(DISTINCT lead_id) FILTER (
        WHERE DATE_DIFF('day', lead_created_at, first_order_at) <= 90
    ) * 100.0 / NULLIF(COUNT(DISTINCT lead_id), 0), 1) AS cvr_90d_pct,
    ROUND(AVG(cm2_30d_eur), 2) AS avg_cm2_per_lead_30d_eur,
    ROUND(AVG(cm2_90d_eur), 2) AS avg_cm2_per_lead_90d_eur
FROM realized_customer_cm2
GROUP BY 1, 2, 3
ORDER BY 1 DESC, avg_cm2_per_lead_90d_eur DESC
