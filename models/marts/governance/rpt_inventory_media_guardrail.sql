-- Section 6 — Supply-Chain / Inventory Media Spend Guardrail
-- Prevents scaling paid media on SKUs with stockouts or lead times >4 weeks.
-- Physical product reality: scaling Meta/Google on an 8-week lead-time premium product
-- causes checkout abandonment spikes and high cancellation rates.
{{
  config(materialized = 'table')
}}

SELECT
    i.market_code,
    i.sku_id,
    i.product_name,
    i.product_category,
    i.available_stock_units,
    i.estimated_delivery_lead_days,
    ROUND(i.daily_avg_spend_7d_eur, 0) AS daily_ad_spend_eur,

    CASE
        WHEN i.estimated_delivery_lead_days > 28 AND i.daily_avg_spend_7d_eur > 500
            THEN 'PAUSE_OR_SHIFT_SPEND: Lead time >' || i.estimated_delivery_lead_days ||
                 ' days — high cancellation & CVR drop risk'
        WHEN i.available_stock_units < 15
            THEN 'LOW_STOCK_ALERT: Shift dynamic feed & prospecting budget to in-stock variants'
        ELSE 'HEALTHY_TO_SCALE'
    END AS supply_chain_media_action

FROM {{ ref('stg_erp_inventory_by_hub') }} i
WHERE i.product_category IN ('Premium Products', 'Home Wellness')
ORDER BY i.daily_avg_spend_7d_eur DESC
