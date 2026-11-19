-- Section 2 — Core Unit Economics Mart
-- Single source of truth for MER, POAS, CM2, CM3, nCAC, and Day-0 Payback.
-- Granularity: date_day × market_code × product_category × customer_segment × channel
-- All revenue values: EUR, ex-VAT, post-returns.
{{
  config(
    materialized = 'table',
    unique_key = ['date_day', 'market_code', 'product_category', 'customer_segment', 'channel']
  )
}}

WITH order_economics AS (
    SELECT
        order_date AS date_day,
        market_code,
        COALESCE(primary_product_category, 'Premium Products') AS product_category,
        COALESCE(customer_segment, 'B2C')             AS customer_segment,
        COALESCE(stitched_channel_group, 'Direct')    AS channel,

        COUNT(DISTINCT order_id)                        AS total_orders,
        COUNT(DISTINCT order_id) FILTER (WHERE is_new_customer = TRUE)  AS new_customer_orders,
        COUNT(DISTINCT order_id) FILTER (WHERE is_returned = TRUE)      AS returned_orders,

        SUM(net_revenue_ex_vat_eur) FILTER (WHERE is_returned = FALSE) AS realized_net_revenue_eur,
        SUM(net_revenue_ex_vat_eur) FILTER (WHERE is_returned = FALSE AND is_new_customer = TRUE) AS new_customer_net_rev_eur,

        SUM(
            CASE
                WHEN is_returned = FALSE
                    THEN net_revenue_ex_vat_eur - cogs_eur - outbound_shipping_eur - payment_gateway_fee_eur
                ELSE -(outbound_shipping_eur + return_shipping_eur + restocking_loss_eur)
            END
        ) AS cm2_pre_marketing_eur,

        SUM(
            CASE
                WHEN is_returned = FALSE AND is_new_customer = TRUE
                    THEN net_revenue_ex_vat_eur - cogs_eur - outbound_shipping_eur - payment_gateway_fee_eur
                ELSE 0
            END
        ) AS new_customer_cm2_eur

    FROM {{ ref('fct_orders') }}
    GROUP BY 1, 2, 3, 4, 5
),

ad_spend_daily AS (
    SELECT
        date_day,
        market_code,
        COALESCE(product_category, 'Premium Products') AS product_category,
        'B2C' AS customer_segment,
        channel_group AS channel,
        SUM(spend_eur) AS total_ad_spend_eur,
        SUM(clicks)    AS total_paid_clicks
    FROM {{ ref('fct_ad_spend') }}
    GROUP BY 1, 2, 3, 4, 5
),

tracking_health AS (
    SELECT
        order_date AS date_day,
        market_code,
        ROUND(
            COUNT(*) FILTER (WHERE tracking_health_status IN (
                '1_healthy_hybrid_deduped', '3_webhook_recovered_no_client_hit'
            )) * 100.0 / NULLIF(COUNT(*), 0),
        1) AS tracking_capture_rate_pct
    FROM {{ ref('audit_tracking_integrity') }}
    GROUP BY 1, 2
)

SELECT
    COALESCE(o.date_day,         s.date_day)         AS date_day,
    COALESCE(o.market_code,      s.market_code)      AS market_code,
    COALESCE(o.product_category, s.product_category) AS product_category,
    COALESCE(o.customer_segment, s.customer_segment) AS customer_segment,
    COALESCE(o.channel,          s.channel)          AS channel,

    COALESCE(o.total_orders,          0) AS total_orders,
    COALESCE(o.new_customer_orders,   0) AS new_customer_orders,
    COALESCE(o.returned_orders,       0) AS returned_orders,
    COALESCE(s.total_paid_clicks,     0) AS total_paid_clicks,

    ROUND(COALESCE(o.realized_net_revenue_eur, 0), 2) AS realized_net_revenue_eur,
    ROUND(COALESCE(o.cm2_pre_marketing_eur,    0), 2) AS cm2_pre_marketing_eur,
    ROUND(COALESCE(o.new_customer_cm2_eur,     0), 2) AS new_customer_cm2_eur,
    ROUND(COALESCE(s.total_ad_spend_eur,       0), 2) AS total_ad_spend_eur,
    ROUND(COALESCE(o.cm2_pre_marketing_eur, 0) - COALESCE(s.total_ad_spend_eur, 0), 2) AS cm3_contribution_profit_eur,

    -- Efficiency Ratios (Single Source of Truth — governed via MetricFlow)
    ROUND(COALESCE(o.realized_net_revenue_eur, 0) / NULLIF(s.total_ad_spend_eur, 0), 2) AS mer_or_roas,
    ROUND(COALESCE(o.cm2_pre_marketing_eur,    0) / NULLIF(s.total_ad_spend_eur, 0), 2) AS poas,
    ROUND(COALESCE(s.total_ad_spend_eur,       0) / NULLIF(o.new_customer_orders, 0), 2) AS ncac_eur,
    ROUND(COALESCE(o.new_customer_cm2_eur,     0) / NULLIF(o.new_customer_orders, 0), 2) AS first_order_cm2_per_new_cust_eur,
    ROUND(COALESCE(o.new_customer_cm2_eur,     0) / NULLIF(s.total_ad_spend_eur, 0), 2) AS day_0_payback_ratio,

    COALESCE(t.tracking_capture_rate_pct, 100.0) AS tracking_capture_rate_pct

FROM order_economics o
FULL OUTER JOIN ad_spend_daily s
    ON  o.date_day         = s.date_day
    AND o.market_code      = s.market_code
    AND o.product_category = s.product_category
    AND o.customer_segment = s.customer_segment
    AND o.channel          = s.channel
LEFT JOIN tracking_health t
    ON COALESCE(o.date_day,    s.date_day)    = t.date_day
    AND COALESCE(o.market_code, s.market_code) = t.market_code
