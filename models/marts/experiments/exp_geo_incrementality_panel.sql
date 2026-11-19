-- Section 3 — Geo-Lift Experiment Daily Panel
-- Unified input for both sub-national PLZ cluster DiD (DE) and cross-country
-- Synthetic Control (NO vs Nordics). Joins Section 1's tracking health gate.
{{
  config(materialized = 'table')
}}

WITH tracking_guard AS (
    SELECT
        order_date AS date_day,
        market_code,
        ROUND(
            COUNT(*) FILTER (WHERE tracking_health_status IN (
                '1_healthy_hybrid_deduped', '3_webhook_recovered_no_client_hit'
            )) * 100.0 / NULLIF(COUNT(*), 0),
        1) AS capture_rate_pct
    FROM {{ ref('audit_tracking_integrity') }}
    GROUP BY 1, 2
),

geo_orders AS (
    SELECT
        CAST(o.created_at AS DATE) AS date_day,
        o.market_code,
        g.experiment_id,
        g.geo_unit_id,
        g.unit_role,

        COUNT(DISTINCT o.order_id) AS b2c_orders,
        COUNT(DISTINCT o.order_id) FILTER (WHERE o.is_new_customer = TRUE) AS new_b2c_orders,

        SUM(o.net_revenue_ex_vat_eur)  FILTER (WHERE o.is_returned = FALSE) AS net_revenue_ex_vat_eur,

        SUM(
            CASE
                WHEN o.is_returned = FALSE
                    THEN o.net_revenue_ex_vat_eur - o.cogs_eur - o.outbound_shipping_eur - o.payment_gateway_fee_eur
                ELSE -(o.outbound_shipping_eur + o.return_shipping_eur + o.restocking_loss_eur)
            END
        ) AS cm2_profit_eur

    FROM {{ ref('fct_orders') }} o
    JOIN {{ ref('dim_geo_experiment_units') }} g
        ON o.market_code = g.market_code
        AND (
            g.postal_prefix_2d IS NULL
            OR LEFT(CAST(o.shipping_postal_code AS VARCHAR), 2) = g.postal_prefix_2d
        )
    WHERE o.customer_segment = 'B2C'
    GROUP BY 1, 2, 3, 4, 5
)

SELECT
    o.date_day,
    o.experiment_id,
    o.market_code,
    o.geo_unit_id,
    o.unit_role,
    o.b2c_orders,
    o.new_b2c_orders,
    ROUND(COALESCE(o.net_revenue_ex_vat_eur, 0), 2) AS net_revenue_ex_vat_eur,
    ROUND(COALESCE(o.cm2_profit_eur, 0), 2) AS cm2_profit_eur,
    w.max_temp_celsius,
    COALESCE(t.capture_rate_pct, 100.0) AS tracking_capture_rate_pct
FROM geo_orders o
LEFT JOIN {{ ref('dim_weather_daily') }} w
    ON o.date_day = w.date_day AND o.geo_unit_id = w.geo_unit_id
LEFT JOIN tracking_guard t
    ON o.date_day = t.date_day AND o.market_code = t.market_code
