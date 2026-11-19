-- Section 4 — On-Site 3D Configurator & Payment Funnel by Market
-- Diagnoses market-specific UX and financing bottlenecks using Section 1's event taxonomy.
-- Story: DE Klarna approval 61%, UK config-to-checkout 18%, NO is the benchmark market.
{{
  config(materialized = 'table')
}}

WITH session_steps AS (
    SELECT
        market_code,
        ga_session_id,
        MAX(CASE WHEN event_name = 'view_item'                   THEN 1 ELSE 0 END) AS step_1_pdp_view,
        MAX(CASE WHEN event_name = 'configurator_step_completed'
                  AND step_number = 3                             THEN 1 ELSE 0 END) AS step_2_config_complete,
        MAX(CASE WHEN event_name = 'begin_checkout'              THEN 1 ELSE 0 END) AS step_3_checkout_start,
        MAX(CASE WHEN event_name = 'add_payment_info'            THEN 1 ELSE 0 END) AS step_4_payment_selected,
        MAX(CASE WHEN event_name = 'purchase'                    THEN 1 ELSE 0 END) AS step_5_purchased,
        MAX(payment_method) AS payment_method
    FROM {{ ref('stg_ga4__events') }}
    WHERE event_date >= CURRENT_DATE - INTERVAL '30' DAY
    GROUP BY 1, 2
)

SELECT
    market_code,
    COUNT(DISTINCT ga_session_id) AS pdp_sessions,
    ROUND(SUM(step_2_config_complete) * 100.0 / NULLIF(SUM(step_1_pdp_view), 0), 1) AS pdp_to_config_pct,
    ROUND(SUM(step_3_checkout_start)  * 100.0 / NULLIF(SUM(step_2_config_complete), 0), 1) AS config_to_checkout_pct,
    ROUND(SUM(step_4_payment_selected)* 100.0 / NULLIF(SUM(step_3_checkout_start), 0), 1) AS checkout_to_payment_pct,
    ROUND(SUM(step_5_purchased)       * 100.0 / NULLIF(SUM(step_4_payment_selected), 0), 1) AS payment_approval_rate_pct,
    ROUND(SUM(step_5_purchased)       * 100.0 / NULLIF(SUM(step_1_pdp_view), 0), 2) AS overall_site_cvr_pct
FROM session_steps
GROUP BY 1
ORDER BY pdp_sessions DESC
