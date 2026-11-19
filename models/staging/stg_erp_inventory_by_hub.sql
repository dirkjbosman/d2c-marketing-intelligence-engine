-- Staging: ERP inventory and lead time by SKU/market
SELECT
    market_code,
    sku_id,
    product_name,
    product_category,
    CAST(available_stock_units AS INTEGER) AS available_stock_units,
    CAST(estimated_delivery_lead_days AS INTEGER) AS estimated_delivery_lead_days,
    CAST(daily_avg_spend_7d_eur AS DOUBLE) AS daily_avg_spend_7d_eur
FROM {{ ref('raw_erp_inventory') }}
