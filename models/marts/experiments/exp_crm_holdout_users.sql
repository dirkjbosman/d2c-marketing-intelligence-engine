-- Section 3 — CRM / Accessory Post-Purchase Holdout Experiment
-- 90/10 randomized holdout on product buyers to measure true incremental CM2
-- from automated accessory cross-sell email flows (Klaviyo).
-- Used as input for the CausalML X-Learner in python_models/03_causalml_crm_uplift.py.
{{
  config(materialized = 'table')
}}

WITH premium product_buyers AS (
    SELECT
        customer_id,
        market_code,
        -- Simulate holdout assignment (10% holdout based on customer_id hash)
        CASE WHEN ABS(hash(customer_id)) % 10 = 0 THEN 'holdout_10pct'
             ELSE 'treatment_90pct' END AS crm_experiment_cohort,
        MIN(net_revenue_ex_vat_eur) AS first_product_net_value_eur,
        MIN(created_at) AS first_premium product_delivered_at,
        SUM(CASE WHEN stitched_channel_group LIKE '%Configurator%'
                 OR checkout_last_non_direct_medium = 'configurator' THEN 1 ELSE 0 END) AS configurator_revisit_count_30d
    FROM {{ ref('fct_orders') }}
    WHERE primary_product_category = 'Premium Products'
      AND customer_segment = 'B2C'
      AND order_date BETWEEN '2026-03-01' AND '2026-08-31'
    GROUP BY 1, 2
),

accessory_orders_90d AS (
    SELECT
        o.customer_id,
        COUNT(DISTINCT o.order_id) AS addon_orders,
        SUM(
            CASE
                WHEN o.is_returned = FALSE
                    THEN o.net_revenue_ex_vat_eur - o.cogs_eur - o.outbound_shipping_eur - o.payment_gateway_fee_eur
                ELSE -(o.outbound_shipping_eur + o.return_shipping_eur)
            END
        ) AS addon_cm2_eur
    FROM {{ ref('fct_orders') }} o
    JOIN premium product_buyers p ON o.customer_id = p.customer_id
    WHERE o.primary_product_category = 'Accessories'
      AND CAST(o.created_at AS DATE) - CAST(p.first_premium product_delivered_at AS DATE) BETWEEN 1 AND 90
    GROUP BY 1
),

weather_at_delivery AS (
    SELECT
        w.geo_unit_id,
        AVG(w.max_temp_celsius) AS local_avg_temp_celsius
    FROM {{ ref('dim_weather_daily') }} w
    WHERE w.date_day BETWEEN '2026-04-01' AND '2026-08-31'
    GROUP BY 1
)

SELECT
    p.customer_id,
    p.market_code,
    p.crm_experiment_cohort,
    p.first_product_net_value_eur,
    COALESCE(DATE_DIFF('day', CAST(p.first_premium product_delivered_at AS DATE), CURRENT_DATE), 60) AS days_since_delivery,
    COALESCE(p.configurator_revisit_count_30d, 0) AS configurator_revisit_count_30d,
    COALESCE(w.local_avg_temp_celsius, 18.0) AS local_avg_temp_celsius,
    COALESCE(a.addon_orders, 0) AS addon_orders,
    COALESCE(a.addon_cm2_eur, 0.0) AS realized_addon_cm2_eur

FROM premium product_buyers p
LEFT JOIN accessory_orders_90d a ON p.customer_id = a.customer_id
LEFT JOIN weather_at_delivery w ON p.market_code = w.geo_unit_id
