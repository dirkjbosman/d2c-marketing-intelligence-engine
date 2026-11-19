-- Staging: Shopify orders normalized from raw seed
-- In production this reads from raw BigQuery tables via Airbyte/Fivetran.
SELECT
    order_id,
    CAST(created_at AS TIMESTAMP) AS created_at,
    market_code,
    financial_status,
    order_channel,
    payment_method,
    CAST(is_new_customer AS BOOLEAN) AS is_new_customer,
    CAST(is_returned AS BOOLEAN) AS is_returned,
    customer_segment,
    primary_product_category,
    stitched_channel_group,
    stitched_ad_id,
    utm_content,
    CAST(net_revenue_ex_vat_eur AS DOUBLE) AS net_revenue_ex_vat_eur,
    CAST(gross_value_incl_vat_eur AS DOUBLE) AS gross_value_incl_vat_eur,
    CAST(cogs_eur AS DOUBLE) AS cogs_eur,
    CAST(outbound_shipping_eur AS DOUBLE) AS outbound_shipping_eur,
    CAST(return_shipping_eur AS DOUBLE) AS return_shipping_eur,
    CAST(payment_gateway_fee_eur AS DOUBLE) AS payment_gateway_fee_eur,
    CAST(restocking_loss_eur AS DOUBLE) AS restocking_loss_eur,
    CAST(cm2_profit_eur AS DOUBLE) AS cm2_profit_eur,
    customer_id,
    shipping_postal_code,
    checkout_dedup_event_id,
    checkout_last_non_direct_medium
FROM {{ ref('raw_shopify_orders') }}
